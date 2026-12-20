-- =====================================================================
-- Vet follow-ups:
--   * vet fee (optional) recorded as an expense, linked to the visit
--   * follow-up marked done
--   * medicine doses can be linked to the vet visit that prescribed them
--   * lab samples (post-mortem, faecal, blood, water, feed) with results
--   * vet_visit_trend(): deaths, eggs and feed per day for the 14 days before and after a visit
-- Run in: Supabase dashboard -> SQL Editor, after phase3v_vet_visits.sql.
-- =====================================================================

-- 1. Vet visits: fee, expense link, follow-up done
alter table vet_visits add column if not exists fee_amount numeric(12,2) check (fee_amount >= 0);
alter table vet_visits add column if not exists fee_expense_id uuid references expenses(id);
alter table vet_visits add column if not exists follow_up_done boolean not null default false;

-- 2. Medicine doses: which vet visit prescribed them (optional)
alter table medicine_doses add column if not exists vet_visit_id uuid references vet_visits(id);

-- 3. Lab samples
create table if not exists lab_samples (
  id           uuid primary key default gen_random_uuid(),
  sent_on      date not null,
  coop_id      integer not null references coops(id),
  sample_type  text not null check (sample_type in ('Post-mortem','Faecal','Blood','Water','Feed','Other')),
  sent_to      text not null check (length(trim(sent_to)) > 0),
  vet_visit_id uuid references vet_visits(id),
  notes        text,
  result       text,
  result_on    date,
  entered_by   uuid references profiles(id) default auth.uid(),
  entered_at   timestamptz not null default now()
);

alter table lab_samples enable row level security;

drop policy if exists read_lab_samples on lab_samples;
create policy read_lab_samples on lab_samples for select
  using (current_role_name() in ('admin','manager','director'));

drop policy if exists record_lab_samples on lab_samples;
create policy record_lab_samples on lab_samples for insert
  with check (current_role_name() in ('admin','manager','director') and entered_by = auth.uid());

drop policy if exists correct_lab_samples on lab_samples;
create policy correct_lab_samples on lab_samples for update
  using (current_role_name() in ('admin','manager'))
  with check (current_role_name() in ('admin','manager'));

drop trigger if exists audit_lab_samples on lab_samples;
create trigger audit_lab_samples
  after insert or update or delete on lab_samples
  for each row execute function write_audit();

-- 4. Trend around a vet visit. Uses the caller's own permissions (security invoker).
-- Coop visited = that coop only; no coop = whole farm.
-- A period still running (its last day is not yet past) shows figures that are not complete.
create or replace function vet_visit_trend(p_visit_id uuid)
returns table (
  period          text,
  deaths_total    bigint,
  deaths_per_day  numeric,
  eggs_per_day    numeric,
  feed_kg_per_day numeric,
  complete        boolean
)
language sql
stable
security invoker
set search_path = public
as $fn$
  with v as (
    select visit_on, coop_id from vet_visits where id = p_visit_id
  ),
  win as (
    select 'Before the visit'::text as period, visit_on - 14 as from_d, visit_on - 1 as to_d, coop_id from v
    union all
    select 'After the visit'::text, visit_on + 1, visit_on + 14, coop_id from v
  ),
  calc as (
    select w.period, w.from_d, w.to_d, w.coop_id,
      (select coalesce(sum(m.deaths), 0) from mortality m
        where m.record_date between w.from_d and w.to_d
          and (w.coop_id is null or m.coop_id = w.coop_id)) as dead,
      (select coalesce(sum(e.total_eggs), 0) from egg_collections e
        where e.record_date between w.from_d and w.to_d
          and (w.coop_id is null or e.coop_id = w.coop_id)) as eggs,
      (select coalesce(sum(d.feed_kg), 0) from daily_checks d
        where d.record_date between w.from_d and w.to_d
          and (w.coop_id is null or d.coop_id = w.coop_id)) as feed
    from win w
  )
  select c.period,
    c.dead::bigint,
    round(c.dead / 14.0, 2),
    round(c.eggs / 14.0, 1),
    round(c.feed / 14.0, 1),
    (c.to_d <= current_date)
  from calc c
  order by c.period desc;
$fn$;

grant execute on function vet_visit_trend(uuid) to authenticated;
