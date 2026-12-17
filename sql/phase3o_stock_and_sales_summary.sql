-- =====================================================================
-- Stock and sales for the summary page.
-- For a period: eggs and broilers sold (quantity, and value for finance roles),
-- what is on hand now, the average sold per day, and the days of stock left.
-- Broilers can be sold by bird ("bird" or "each"); both are counted as birds.
-- Also updates v_bird_check so that lines sold "each" are counted.
-- Run in: Supabase dashboard -> SQL Editor, after phase3n_egg_stock_and_bird_check.sql.
-- =====================================================================

-- 1. Bird check: count lines sold per bird, whether the unit is "bird" or "each".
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
  where p.unit in ('bird','each') and p.kind in ('broiler','spent_hen') and i.status = 'open'
  group by 1, 2
)
select coalesce(rm.month, iv.month) as month,
  coalesce(rm.bird_type, iv.bird_type) as bird_type,
  coalesce(rm.birds, 0) as removed_as_sold,
  coalesce(iv.birds, 0) as invoiced,
  coalesce(rm.birds, 0) - coalesce(iv.birds, 0) as difference
from removed rm
full outer join invoiced iv on iv.month = rm.month and iv.bird_type = rm.bird_type;

-- 2. Stock and sales for a period. Sales values are shown to finance roles only.
create or replace function farm_stock_sales(p_from date, p_to date)
returns table(item text, sold_units numeric, unit_label text, sold_value numeric,
              on_hand numeric, per_day numeric, days_of_stock numeric, note text)
language plpgsql
security definer
set search_path = public
as $fn$
declare
  fin boolean;
  days numeric;
  have_count boolean;
  last_count record;
  eggs_sold numeric;
  eggs_value numeric;
  eggs_on_hand numeric;
  birds_sold numeric;
  birds_value numeric;
  birds_on_hand numeric;
begin
  if current_role_name() is null then
    raise exception 'Not signed in.';
  end if;
  fin := current_role_name() in ('admin','manager','accountant','director','auditor');
  days := greatest(p_to - p_from + 1, 1);

  -- Eggs sold in the period
  select coalesce(sum(il.quantity * case when p.unit = 'crate' then 30 else 1 end), 0),
         coalesce(sum(il.line_total), 0)
  into eggs_sold, eggs_value
  from invoice_lines il
  join invoices i on i.id = il.invoice_id
  join products p on p.id = il.product_id
  where p.kind = 'egg' and i.status = 'open' and i.invoice_date between p_from and p_to;

  -- Broilers sold in the period: birds counted, and value of all broiler lines (including by weight)
  select coalesce(sum(case when p.unit in ('bird','each') then il.quantity else 0 end), 0),
         coalesce(sum(il.line_total), 0)
  into birds_sold, birds_value
  from invoice_lines il
  join invoices i on i.id = il.invoice_id
  join products p on p.id = il.product_id
  where p.kind = 'broiler' and i.status = 'open' and i.invoice_date between p_from and p_to;

  -- Eggs on hand: the last count, plus eggs collected since, less eggs sold and lost since
  select * into last_count from egg_stock_counts order by counted_on desc, entered_at desc limit 1;
  have_count := found;
  if have_count then
    eggs_on_hand := last_count.crates_counted * 30 + last_count.loose_counted
      + coalesce((select sum(e.total_eggs) from egg_collections e
                  where e.record_date > last_count.counted_on), 0)
      - coalesce((select sum(il.quantity * case when p.unit = 'crate' then 30 else 1 end)
                  from invoice_lines il
                  join invoices i on i.id = il.invoice_id
                  join products p on p.id = il.product_id
                  where p.kind = 'egg' and i.status = 'open' and i.invoice_date > last_count.counted_on), 0)
      - coalesce((select sum(l.eggs) from egg_losses l
                  where l.lost_on > last_count.counted_on), 0);
  end if;

  -- Broilers on hand: placed, less deaths and removals (sold, culled or transferred), active flocks
  select coalesce(sum(f.placed_count
           - coalesce((select sum(m.deaths) from mortality m where m.flock_id = f.id), 0)
           - coalesce((select sum(r.birds) from flock_removals r where r.flock_id = f.id), 0)), 0)
  into birds_on_hand
  from flocks f
  where f.bird_type = 'broiler' and f.status = 'active';

  return query select
    'Eggs'::text,
    eggs_sold,
    'eggs'::text,
    case when fin then eggs_value else null end,
    eggs_on_hand,
    round(eggs_sold / days, 1),
    case when eggs_sold > 0 and eggs_on_hand is not null then round(eggs_on_hand / (eggs_sold / days), 1) end,
    case when have_count then 'Estimated from the last egg count plus collections, less sales and losses.'
         else 'No egg count yet. Count the eggs in the store to see what is on hand.' end;

  return query select
    'Broilers'::text,
    birds_sold,
    'birds'::text,
    case when fin then birds_value else null end,
    birds_on_hand,
    round(birds_sold / days, 1),
    case when birds_sold > 0 then round(birds_on_hand / (birds_sold / days), 1) end,
    'Estimated: placed less deaths and removals. Broilers sold by weight are valued but not counted as birds.';
end;
$fn$;
