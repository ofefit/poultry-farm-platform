-- =====================================================================
-- Broiler weights, feed conversion, flock removals, and automatic flock links.
--
-- 1. Day-old chick weight is kept per flock and can be edited in the app.
-- 2. Removals (birds sold, culled or transferred) are recorded against the flock,
--    so birds alive is accurate.
-- 3. Daily checks, mortality and egg records are linked to the flock by the
--    database, from the coop and the record date, so the feed and deaths always
--    belong to the right flock.
-- 4. Broiler weighings: staff weigh a sample of birds and enter the count and
--    total weight.
-- Run in: Supabase dashboard -> SQL Editor, after phase3f_waste.sql.
-- =====================================================================

-- 1. Chick weight per flock (default 0.042 kg, editable in the app)
alter table flocks add column if not exists chick_weight_kg numeric(6,4) not null default 0.042
  check (chick_weight_kg > 0);

-- 2. Removals from a flock
create table if not exists flock_removals (
  id          uuid primary key default gen_random_uuid(),
  flock_id    uuid not null references flocks(id),
  removed_on  date not null,
  birds       integer not null check (birds > 0),
  reason      text not null check (reason in ('Sold','Culled','Transferred','Other')),
  notes       text,
  entered_by  uuid references profiles(id) default auth.uid(),
  entered_at  timestamptz not null default now()
);

alter table flock_removals enable row level security;

drop policy if exists read_flock_removals on flock_removals;
create policy read_flock_removals on flock_removals for select
  using (current_role_name() is not null);

drop policy if exists manage_flock_removals on flock_removals;
create policy manage_flock_removals on flock_removals for all
  using (current_role_name() in ('admin','manager'))
  with check (current_role_name() in ('admin','manager'));

drop trigger if exists audit_flock_removals on flock_removals;
create trigger audit_flock_removals
  after insert or update or delete on flock_removals
  for each row execute function write_audit();

-- 3. Link every daily check, mortality and egg record to the flock active
--    in that coop on that date. Fills the flock only when none was given.
create or replace function link_flock_for_record()
returns trigger
language plpgsql
set search_path = public
as $fn$
declare
  fid uuid;
begin
  if new.flock_id is null then
    select f.id into fid
    from flocks f
    where f.coop_id = new.coop_id
      and f.placed_on <= new.record_date
      and (f.closed_on is null or f.closed_on >= new.record_date)
    order by f.placed_on desc
    limit 1;
    new.flock_id := fid;
  end if;
  return new;
end;
$fn$;

drop trigger if exists link_flock_daily_checks on daily_checks;
create trigger link_flock_daily_checks
  before insert on daily_checks
  for each row execute function link_flock_for_record();

drop trigger if exists link_flock_mortality on mortality;
create trigger link_flock_mortality
  before insert on mortality
  for each row execute function link_flock_for_record();

drop trigger if exists link_flock_egg_collections on egg_collections;
create trigger link_flock_egg_collections
  before insert on egg_collections
  for each row execute function link_flock_for_record();

-- Fill in any existing records that have no flock.
update daily_checks d set flock_id = (
  select f.id from flocks f
  where f.coop_id = d.coop_id and f.placed_on <= d.record_date
    and (f.closed_on is null or f.closed_on >= d.record_date)
  order by f.placed_on desc limit 1)
where d.flock_id is null;

update mortality m set flock_id = (
  select f.id from flocks f
  where f.coop_id = m.coop_id and f.placed_on <= m.record_date
    and (f.closed_on is null or f.closed_on >= m.record_date)
  order by f.placed_on desc limit 1)
where m.flock_id is null;

update egg_collections e set flock_id = (
  select f.id from flocks f
  where f.coop_id = e.coop_id and f.placed_on <= e.record_date
    and (f.closed_on is null or f.closed_on >= e.record_date)
  order by f.placed_on desc limit 1)
where e.flock_id is null;

-- 4. Broiler weighings
create table if not exists broiler_weighings (
  id             uuid primary key default gen_random_uuid(),
  flock_id       uuid not null references flocks(id),
  weighed_on     date not null,
  birds_sampled  integer not null check (birds_sampled > 0),
  sample_kg      numeric(10,3) not null check (sample_kg > 0),   -- total weight of the sampled birds
  notes          text,
  entered_by     uuid references profiles(id) default auth.uid(),
  entered_at     timestamptz not null default now()
);

alter table broiler_weighings enable row level security;

-- Any signed-in staff member can record a weighing, and only as themselves.
drop policy if exists read_broiler_weighings on broiler_weighings;
create policy read_broiler_weighings on broiler_weighings for select
  using (current_role_name() is not null);

drop policy if exists record_broiler_weighings on broiler_weighings;
create policy record_broiler_weighings on broiler_weighings for insert
  with check (current_role_name() is not null and entered_by = auth.uid());

-- Corrections by admin or manager only. Every change is in the audit history.
drop policy if exists correct_broiler_weighings on broiler_weighings;
create policy correct_broiler_weighings on broiler_weighings for update
  using (current_role_name() in ('admin','manager'))
  with check (current_role_name() in ('admin','manager'));

drop policy if exists delete_broiler_weighings on broiler_weighings;
create policy delete_broiler_weighings on broiler_weighings for delete
  using (current_role_name() in ('admin','manager'));

drop trigger if exists audit_broiler_weighings on broiler_weighings;
create trigger audit_broiler_weighings
  after insert or update or delete on broiler_weighings
  for each row execute function write_audit();
