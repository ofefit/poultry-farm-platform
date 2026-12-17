-- =====================================================================
-- Spot checks, HR record, and the bi-weekly review.
-- 1. spot_checks: a manager or director re-checks a task another person recorded,
--    and records what they found. Nobody can check their own work.
--    Differences are kept permanently and cannot be edited or deleted.
-- 2. respond_to_spot_check: the person checked can answer a discrepancy once.
-- 3. v_hr_checks and v_checker_month: summaries for the HR file and for checking
--    that managers and the director are doing their checks.
-- 4. biweekly_review: the figures for the last 14 days against the 14 days before.
-- Run in: Supabase dashboard -> SQL Editor, after phase3p_dressed_each.sql.
-- =====================================================================

-- 1. Spot checks
create table if not exists spot_checks (
  id              uuid primary key default gen_random_uuid(),
  checked_on      date not null default current_date,
  area            text not null check (area in ('Feed stock','Ingredient stock','Egg store',
                    'Bird count','Mortality record','Daily record','Other')),
  item            text,
  original_on     date,
  responsible_id  uuid not null references profiles(id),   -- who made the entry being checked
  checker_id      uuid not null default auth.uid() references profiles(id),
  recorded_value  numeric(12,2),
  found_value     numeric(12,2),
  difference      numeric(12,2) generated always as (found_value - recorded_value) stored,
  outcome         text not null check (outcome in ('Matches','Discrepancy','Not done')),
  explanation     text,
  staff_response  text,
  response_at     timestamptz,
  entered_at      timestamptz not null default now(),
  constraint spot_check_not_self check (responsible_id <> checker_id),
  constraint spot_check_explained check (
    outcome <> 'Discrepancy' or (explanation is not null and length(trim(explanation)) > 0))
);

alter table spot_checks enable row level security;

-- Managers, directors and admins record checks, as themselves.
drop policy if exists record_spot_checks on spot_checks;
create policy record_spot_checks on spot_checks for insert
  with check (current_role_name() in ('admin','manager','director') and checker_id = auth.uid());

-- Admin and director see every check. Anyone else sees only checks about their own work.
drop policy if exists read_spot_checks on spot_checks;
create policy read_spot_checks on spot_checks for select
  using (current_role_name() in ('admin','director') or responsible_id = auth.uid());

-- No update or delete policies: a check, once recorded, stays as it was.
-- The response is added by the function below, which changes only the response fields.

drop trigger if exists audit_spot_checks on spot_checks;
create trigger audit_spot_checks
  after insert or update or delete on spot_checks
  for each row execute function write_audit();

-- 2. The person checked answers a discrepancy once.
create or replace function respond_to_spot_check(p_id uuid, p_response text)
returns void
language plpgsql
security definer
set search_path = public
as $fn$
begin
  if nullif(trim(coalesce(p_response, '')), '') is null then
    raise exception 'Please write your response.';
  end if;
  update spot_checks
    set staff_response = trim(p_response), response_at = now()
  where id = p_id
    and responsible_id = auth.uid()
    and outcome = 'Discrepancy'
    and staff_response is null;
  if not found then
    raise exception 'This check cannot be answered by you, or a response is already recorded.';
  end if;
end
$fn$;

grant execute on function respond_to_spot_check(uuid, text) to authenticated;

-- Staff names and roles, for the drop-downs. Names only, no other profile details.
create or replace function list_staff()
returns table(id uuid, full_name text, role text, active boolean)
language sql
stable
security definer
set search_path = public
as $fn$
  select p.id, p.full_name, p.role::text, p.active
  from profiles p
  where current_role_name() is not null
  order by p.full_name
$fn$;

grant execute on function list_staff() to authenticated;

-- How many checks the signed-in checker has made this month, and their target.
create or replace function my_checks_this_month()
returns table(checks integer, target integer)
language sql
stable
security definer
set search_path = public
as $fn$
  select count(s.id)::integer,
    case current_role_name() when 'manager' then 2 when 'director' then 1 else 0 end
  from spot_checks s
  where s.checker_id = auth.uid()
    and s.checked_on >= date_trunc('month', current_date)::date
$fn$;

grant execute on function my_checks_this_month() to authenticated;

-- 3. Summaries (admin and director see all rows, through the row rules above)
create or replace view v_hr_checks with (security_invoker = true) as
select s.responsible_id,
  count(*) as checks_on_them,
  count(*) filter (where s.outcome = 'Matches') as matches,
  count(*) filter (where s.outcome = 'Discrepancy') as discrepancies,
  count(*) filter (where s.outcome = 'Not done') as not_done,
  count(*) filter (where s.outcome = 'Discrepancy' and s.staff_response is null) as awaiting_response,
  max(s.checked_on) as last_checked
from spot_checks s
group by s.responsible_id;

create or replace view v_checker_month with (security_invoker = true) as
select s.checker_id, date_trunc('month', s.checked_on)::date as month, count(*) as checks
from spot_checks s
group by s.checker_id, date_trunc('month', s.checked_on)::date;

-- 4. Bi-weekly review. Figures for the 14 days ending on p_to, and the 14 days before.
-- Flags show direction only. The note says what the figure should be.
create or replace function biweekly_review(p_to date default current_date)
returns table(area text, measure text, this_period numeric, previous_period numeric, flag text, note text)
language plpgsql
stable
security definer
set search_path = public
as $fn$
#variable_conflict use_column
declare
  t_from  date := p_to - 13;
  pv_from date := p_to - 27;
  pv_to   date := p_to - 14;
begin
  if current_role_name() not in ('admin','manager','director') then
    raise exception 'Only admin, manager and director can see the review.';
  end if;

  return query
  select m.area, m.measure, m.cur, m.prev,
    case
      when m.prev = 0 and m.cur = 0 then 'Steady'
      when m.prev = 0 then 'Up'
      when m.cur >= m.prev * 1.25 then 'Up'
      when m.cur <= m.prev * 0.75 then 'Down'
      else 'Steady'
    end,
    m.note
  from (
    select 'Mortality'::text as area, 'Birds dead'::text as measure,
      (select coalesce(sum(x.deaths), 0) from mortality x where x.record_date between t_from and p_to)::numeric as cur,
      (select coalesce(sum(x.deaths), 0) from mortality x where x.record_date between pv_from and pv_to)::numeric as prev,
      'Rising deaths: look at causes and at recent vaccines or medicines.'::text as note
    union all
    select 'Medicine and vaccines', 'Doses given',
      (select count(*) from medicine_doses x where x.given_on between t_from and p_to)::numeric,
      (select count(*) from medicine_doses x where x.given_on between pv_from and pv_to)::numeric,
      'Compare with deaths and with growth. Doses up while deaths stay flat is expected for vaccines.'
    union all
    select 'Medicine and vaccines', 'Birds dead within 7 days of a dose',
      (select coalesce(sum(x.deaths), 0) from mortality x
        where x.record_date between t_from and p_to
          and exists (select 1 from medicine_doses d
                      where d.coop_id = x.coop_id and x.record_date between d.given_on and d.given_on + 7))::numeric,
      (select coalesce(sum(x.deaths), 0) from mortality x
        where x.record_date between pv_from and pv_to
          and exists (select 1 from medicine_doses d
                      where d.coop_id = x.coop_id and x.record_date between d.given_on and d.given_on + 7))::numeric,
      'Deaths soon after a dose may point to the medicine, the handling, or the timing.'
    union all
    select 'Feed', 'Feed used (kg)',
      (select coalesce(sum(x.feed_kg), 0) from daily_checks x where x.record_date between t_from and p_to)::numeric,
      (select coalesce(sum(x.feed_kg), 0) from daily_checks x where x.record_date between pv_from and pv_to)::numeric,
      'Feed up without more birds or more eggs needs an explanation. Check feed counts against the store.'
    union all
    select 'Eggs', 'Eggs collected',
      (select coalesce(sum(x.total_eggs), 0) from egg_collections x where x.record_date between t_from and p_to)::numeric,
      (select coalesce(sum(x.total_eggs), 0) from egg_collections x where x.record_date between pv_from and pv_to)::numeric,
      'Compare with the number of hens alive and with feed used.'
    union all
    select 'Eggs', 'Egg store difference between counts (eggs, all sizes)',
      (select coalesce(sum(abs(r.difference)), 0) from v_egg_reconciliation r where r.counted_on between t_from and p_to)::numeric,
      (select coalesce(sum(abs(r.difference)), 0) from v_egg_reconciliation r where r.counted_on between pv_from and pv_to)::numeric,
      'Should be near 0. Anything else is eggs not explained by sales, collections or losses.'
    union all
    select 'Losses', 'Eggs lost, theft suspected',
      (select coalesce(sum(x.eggs), 0) from egg_losses x where x.reason = 'Theft suspected' and x.lost_on between t_from and p_to)::numeric,
      (select coalesce(sum(x.eggs), 0) from egg_losses x where x.reason = 'Theft suspected' and x.lost_on between pv_from and pv_to)::numeric,
      'Any figure here needs a follow-up with the people on duty.'
    union all
    select 'Losses', 'Feed lost, theft suspected (kg)',
      (select coalesce(sum(x.kg), 0) from feed_waste x where x.reason = 'Theft suspected' and x.wasted_on between t_from and p_to)::numeric,
      (select coalesce(sum(x.kg), 0) from feed_waste x where x.reason = 'Theft suspected' and x.wasted_on between pv_from and pv_to)::numeric,
      'Any figure here needs a follow-up with the people on duty.'
    union all
    select 'Records', 'Coop-days with no daily record',
      ((select count(*) from coops c where c.active) * 14)::numeric
        - (select count(*)::numeric from daily_checks x where x.record_date between t_from and p_to),
      ((select count(*) from coops c where c.active) * 14)::numeric
        - (select count(*)::numeric from daily_checks x where x.record_date between pv_from and pv_to),
      'Should be 0. Each missing coop-day is a day someone did not enter the daily check.'
    union all
    select 'Records', 'Stock counts entered (ingredients and feed)',
      ((select count(*) from ingredient_counts x where x.counted_on between t_from and p_to)
        + (select count(*) from feed_counts x where x.counted_on between t_from and p_to))::numeric,
      ((select count(*) from ingredient_counts x where x.counted_on between pv_from and pv_to)
        + (select count(*) from feed_counts x where x.counted_on between pv_from and pv_to))::numeric,
      'Should not fall. A fall means the weekly counts are being missed.'
    union all
    select 'Checks', 'Spot check discrepancies',
      (select count(*) from spot_checks x where x.outcome = 'Discrepancy' and x.checked_on between t_from and p_to)::numeric,
      (select count(*) from spot_checks x where x.outcome = 'Discrepancy' and x.checked_on between pv_from and pv_to)::numeric,
      'Each one is recorded against the person who did the task.'
  ) m;
end
$fn$;

grant execute on function biweekly_review(date) to authenticated;
