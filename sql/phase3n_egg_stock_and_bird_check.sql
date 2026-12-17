-- =====================================================================
-- Egg stock and bird checks.
-- 1. egg_stock_counts: staff count the eggs in the store (crates and loose eggs), blind.
-- 2. egg_losses: eggs broken, used on the farm, spoiled or suspected stolen, with a reason.
-- 3. v_egg_reconciliation: between two counts, expected eggs = last count
--    + eggs collected - eggs sold - egg losses. The difference is what is unexplained.
-- 4. v_bird_check: each month, birds removed as sold against birds invoiced.
-- Run in: Supabase dashboard -> SQL Editor, after phase3m_checks_and_log.sql.
-- =====================================================================

-- 1. Egg store counts
create table if not exists egg_stock_counts (
  id              uuid primary key default gen_random_uuid(),
  counted_on      date not null,
  crates_counted  integer not null check (crates_counted >= 0),   -- full crates of 30
  loose_counted   integer not null default 0 check (loose_counted >= 0),
  notes           text,
  counted_by      uuid references profiles(id) default auth.uid(),
  entered_at      timestamptz not null default now()
);

-- 2. Egg losses
create table if not exists egg_losses (
  id          uuid primary key default gen_random_uuid(),
  lost_on     date not null,
  eggs        integer not null check (eggs > 0),
  reason      text not null check (reason in ('Cracked or broken','Used on the farm','Spoilage','Theft suspected','Other')),
  notes       text,
  entered_by  uuid references profiles(id) default auth.uid(),
  entered_at  timestamptz not null default now()
);

alter table egg_stock_counts enable row level security;
alter table egg_losses enable row level security;

-- Any signed-in staff member records, as themselves. Corrections are for admin and manager.
drop policy if exists read_egg_stock_counts on egg_stock_counts;
create policy read_egg_stock_counts on egg_stock_counts for select
  using (current_role_name() is not null);
drop policy if exists record_egg_stock_counts on egg_stock_counts;
create policy record_egg_stock_counts on egg_stock_counts for insert
  with check (current_role_name() is not null and counted_by = auth.uid());
drop policy if exists correct_egg_stock_counts on egg_stock_counts;
create policy correct_egg_stock_counts on egg_stock_counts for update
  using (current_role_name() in ('admin','manager'))
  with check (current_role_name() in ('admin','manager'));
drop policy if exists delete_egg_stock_counts on egg_stock_counts;
create policy delete_egg_stock_counts on egg_stock_counts for delete
  using (current_role_name() in ('admin','manager'));

drop policy if exists read_egg_losses on egg_losses;
create policy read_egg_losses on egg_losses for select
  using (current_role_name() is not null);
drop policy if exists record_egg_losses on egg_losses;
create policy record_egg_losses on egg_losses for insert
  with check (current_role_name() is not null and entered_by = auth.uid());
drop policy if exists correct_egg_losses on egg_losses;
create policy correct_egg_losses on egg_losses for update
  using (current_role_name() in ('admin','manager'))
  with check (current_role_name() in ('admin','manager'));
drop policy if exists delete_egg_losses on egg_losses;
create policy delete_egg_losses on egg_losses for delete
  using (current_role_name() in ('admin','manager'));

drop trigger if exists audit_egg_stock_counts on egg_stock_counts;
create trigger audit_egg_stock_counts
  after insert or update or delete on egg_stock_counts
  for each row execute function write_audit();

drop trigger if exists audit_egg_losses on egg_losses;
create trigger audit_egg_losses
  after insert or update or delete on egg_losses
  for each row execute function write_audit();

-- 3. Reconciliation between consecutive counts. The first count is the starting point.
create or replace view v_egg_reconciliation with (security_invoker = true) as
with ordered as (
  select id, counted_on,
    crates_counted * 30 + loose_counted as eggs_counted,
    lag(counted_on) over w as since,
    lag(crates_counted * 30 + loose_counted) over w as prev_eggs
  from egg_stock_counts
  window w as (order by counted_on, entered_at)
)
select o.id as count_id, o.since, o.counted_on, o.eggs_counted,
  coalesce(col.eggs, 0) as collected,
  coalesce(sold.eggs, 0) as sold,
  coalesce(lost.eggs, 0) as lost,
  o.prev_eggs + coalesce(col.eggs, 0) - coalesce(sold.eggs, 0) - coalesce(lost.eggs, 0) as expected_eggs,
  o.eggs_counted - (o.prev_eggs + coalesce(col.eggs, 0) - coalesce(sold.eggs, 0) - coalesce(lost.eggs, 0)) as difference
from ordered o
left join lateral (
  select sum(e.total_eggs) as eggs from egg_collections e
  where e.record_date > o.since and e.record_date <= o.counted_on
) col on true
left join lateral (
  select sum(il.quantity * case when p.unit = 'crate' then 30 else 1 end) as eggs
  from invoice_lines il
  join invoices i on i.id = il.invoice_id
  join products p on p.id = il.product_id
  where p.kind = 'egg' and i.status = 'open'
    and i.invoice_date > o.since and i.invoice_date <= o.counted_on
) sold on true
left join lateral (
  select sum(l.eggs) as eggs from egg_losses l
  where l.lost_on > o.since and l.lost_on <= o.counted_on
) lost on true
where o.since is not null;

-- 4. Birds removed as sold against birds invoiced, by month.
-- Live broilers and spent hens are counted in birds. Dressed broilers are sold by weight and are not included.
create or replace view v_bird_check with (security_invoker = true) as
with removed as (
  select date_trunc('month', r.removed_on)::date as month, f.bird_type, sum(r.birds) as birds
  from flock_removals r join flocks f on f.id = r.flock_id
  where r.reason = 'Sold'
  group by 1, 2
),
invoiced as (
  select date_trunc('month', i.invoice_date)::date as month,
    case p.kind when 'broiler' then 'broiler' when 'spent_hen' then 'layer' end as bird_type,
    sum(il.quantity) as birds
  from invoice_lines il
  join invoices i on i.id = il.invoice_id
  join products p on p.id = il.product_id
  where p.unit = 'bird' and p.kind in ('broiler','spent_hen') and i.status = 'open'
  group by 1, 2
)
select coalesce(rm.month, iv.month) as month,
  coalesce(rm.bird_type, iv.bird_type) as bird_type,
  coalesce(rm.birds, 0) as removed_as_sold,
  coalesce(iv.birds, 0) as invoiced,
  coalesce(rm.birds, 0) - coalesce(iv.birds, 0) as difference
from removed rm
full outer join invoiced iv on iv.month = rm.month and iv.bird_type = rm.bird_type;
