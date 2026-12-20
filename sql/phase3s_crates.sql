-- =====================================================================
-- Crate tracking. Crates are disposable and are never returned (biosecurity).
-- Bought: supplier purchases with unit 'crate' (Suppliers tab).
-- Packed: full crates recorded on egg collections. A crate is used when eggs are packed into it.
-- Sent out: crates delivered with invoices (crate_movements, recorded with each invoice).
-- Empty crates on hand: counted with the weekly egg store count. The reconciliation checks
-- the count against: previous count + bought - packed. Any difference is breakage, loss or a counting error.
-- Run in: Supabase dashboard -> SQL Editor, after phase3r_spot_check_notes.sql.
-- =====================================================================

-- 1. Empty crates counted at the egg store count (optional, so older counts stay valid)
alter table egg_stock_counts
  add column if not exists empty_crates_counted integer check (empty_crates_counted >= 0);

-- 2. Reconciliation between consecutive counts that include empty crates.
drop view if exists v_crate_reconciliation;
create view v_crate_reconciliation with (security_invoker = true) as
with counts as (
  select id, counted_on, empty_crates_counted, entered_at,
    lag(counted_on) over w as since,
    lag(empty_crates_counted) over w as prev_empty
  from egg_stock_counts
  where empty_crates_counted is not null
  window w as (order by counted_on, entered_at)
)
select c.id as count_id, c.since, c.counted_on,
  c.empty_crates_counted as counted_empty,
  c.prev_empty,
  coalesce(b.bought, 0) as bought,
  coalesce(k.packed, 0) as packed,
  c.prev_empty + coalesce(b.bought, 0) - coalesce(k.packed, 0) as expected_empty,
  c.empty_crates_counted - (c.prev_empty + coalesce(b.bought, 0) - coalesce(k.packed, 0)) as difference
from counts c
left join lateral (
  select sum(p.quantity)::integer as bought
  from supplier_purchases p
  where lower(trim(p.unit)) in ('crate','crates')
    and p.purchased_on > c.since and p.purchased_on <= c.counted_on
) b on true
left join lateral (
  select sum(e.full_crates)::integer as packed
  from egg_collections e
  where e.record_date > c.since and e.record_date <= c.counted_on
) k on true
where c.since is not null;

-- 3. Totals for a period, shown on the Stock count tab.
drop function if exists crate_summary(date, date);
create function crate_summary(p_from date, p_to date)
returns table(purchased integer, packed integer, sent_out integer)
language plpgsql
stable
security definer
set search_path = public
as $fn$
begin
  if current_role_name() not in ('admin','manager','director','accountant','auditor') then
    raise exception 'Your account is not allowed to see crate totals.';
  end if;
  return query
  select
    (select coalesce(sum(p.quantity), 0)::integer from supplier_purchases p
      where lower(trim(p.unit)) in ('crate','crates') and p.purchased_on between p_from and p_to),
    (select coalesce(sum(e.full_crates), 0)::integer from egg_collections e
      where e.record_date between p_from and p_to),
    (select coalesce(sum(m.crates_out), 0)::integer from crate_movements m
      where m.movement_date between p_from and p_to);
end
$fn$;

grant execute on function crate_summary(date, date) to authenticated;
