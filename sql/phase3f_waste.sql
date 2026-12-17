-- =====================================================================
-- Waste and loss log for ingredients and finished feed. Every staff member
-- can record a loss, with a reason. Managers can correct entries; every
-- change is kept in the audit history.
-- Waste reduces stock: ingredient stock = bought - used in mixing - wasted.
--                      feed stock = bought + mixed - used - wasted.
-- Run in: Supabase dashboard -> SQL Editor, after phase3e_ingredient_counts.sql.
-- =====================================================================

create table if not exists feed_waste (
  id           uuid primary key default gen_random_uuid(),
  wasted_on    date not null,
  item_type    text not null check (item_type in ('ingredient','feed')),
  ingredient_id uuid references feed_ingredients(id),
  feed_type    text check (feed_type in ('Starter','Grower','Finisher','Layer mash','Pre-layer')),
  kg           numeric(12,2) not null check (kg > 0),
  reason       text not null check (reason in (
                 'Spoilage or mould','Spillage','Pest or rodent damage','Expired',
                 'Quality rejected','Theft suspected','Other')),
  notes        text,
  entered_by   uuid references profiles(id) default auth.uid(),
  entered_at   timestamptz not null default now(),
  check (
    (item_type = 'ingredient' and ingredient_id is not null and feed_type is null) or
    (item_type = 'feed' and feed_type is not null and ingredient_id is null)
  )
);

alter table feed_waste enable row level security;

drop policy if exists read_feed_waste on feed_waste;
create policy read_feed_waste on feed_waste for select
  using (current_role_name() is not null);
drop policy if exists record_feed_waste on feed_waste;
create policy record_feed_waste on feed_waste for insert
  with check (current_role_name() is not null and entered_by = auth.uid());
drop policy if exists correct_feed_waste on feed_waste;
create policy correct_feed_waste on feed_waste for update
  using (current_role_name() in ('admin','manager'))
  with check (current_role_name() in ('admin','manager'));
drop policy if exists delete_feed_waste on feed_waste;
create policy delete_feed_waste on feed_waste for delete
  using (current_role_name() in ('admin','manager'));

drop trigger if exists audit_feed_waste on feed_waste;
create trigger audit_feed_waste
  after insert or update or delete on feed_waste
  for each row execute function write_audit();

-- Ingredient stock now takes waste off. The new waste_kg column is added at the end,
-- so the existing columns and the mixing function keep working.
create or replace view v_ingredient_stock with (security_invoker = true) as
select i.id as ingredient_id, i.name,
  coalesce(p.bought_kg, 0) as bought_kg,
  coalesce(u.used_kg, 0)   as used_kg,
  coalesce(p.bought_kg, 0) - coalesce(u.used_kg, 0) - coalesce(w.waste_kg, 0) as stock_kg,
  case when coalesce(p.costed_kg, 0) > 0 then p.total_cost / p.costed_kg end as avg_cost_per_kg,
  coalesce(w.waste_kg, 0) as waste_kg
from feed_ingredients i
left join (
  select ingredient_id,
    sum(kg) as bought_kg,
    sum(total_cost) as total_cost,
    sum(kg) filter (where total_cost is not null) as costed_kg
  from ingredient_purchases group by ingredient_id
) p on p.ingredient_id = i.id
left join (
  select ingredient_id, sum(kg) as used_kg from feed_batch_lines group by ingredient_id
) u on u.ingredient_id = i.id
left join (
  select ingredient_id, sum(kg) as waste_kg from feed_waste
  where item_type = 'ingredient' group by ingredient_id
) w on w.ingredient_id = i.id;
