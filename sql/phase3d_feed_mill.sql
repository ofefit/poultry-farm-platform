-- =====================================================================
-- Feed mill: ingredients and concentrate bought, recipes, and batches mixed
-- into finished feed. Finished feed bought in bags stays in feed_purchases.
--
-- Stock flow for each feed type:
--   finished feed bought (feed_purchases) + feed mixed (feed_batches) - feed used (daily checks)
-- Stock flow for each ingredient:
--   ingredient bought (ingredient_purchases) - ingredient used in batches (feed_batch_lines)
--
-- Recipes and batches are written only through the functions below, so a
-- recipe must add up to 100% and a batch cannot take more than is in stock.
-- Run in: Supabase dashboard -> SQL Editor, after phase3c_admin_users.sql.
-- =====================================================================

-- 1. Ingredients and concentrate
create table if not exists feed_ingredients (
  id          uuid primary key default gen_random_uuid(),
  name        text not null unique,
  notes       text,
  active      boolean not null default true,
  entered_by  uuid references profiles(id) default auth.uid(),
  entered_at  timestamptz not null default now()
);

create table if not exists ingredient_purchases (
  id            uuid primary key default gen_random_uuid(),
  purchased_on  date not null,
  ingredient_id uuid not null references feed_ingredients(id),
  kg            numeric(12,2) not null check (kg > 0),
  total_cost    numeric(12,2) check (total_cost >= 0),   -- optional, but needed for cost per kg
  supplier      text,
  notes         text,
  entered_by    uuid references profiles(id) default auth.uid(),
  entered_at    timestamptz not null default now()
);

-- 2. Recipes: percentages of ingredients that make one feed type
create table if not exists feed_recipes (
  id          uuid primary key default gen_random_uuid(),
  name        text not null unique,
  feed_type   text not null check (feed_type in ('Starter','Grower','Finisher','Layer mash','Pre-layer')),
  active      boolean not null default true,
  entered_by  uuid references profiles(id) default auth.uid(),
  entered_at  timestamptz not null default now()
);

create table if not exists feed_recipe_lines (
  id            uuid primary key default gen_random_uuid(),
  recipe_id     uuid not null references feed_recipes(id) on delete cascade,
  ingredient_id uuid not null references feed_ingredients(id),
  percent       numeric(6,3) not null check (percent > 0 and percent <= 100),
  unique (recipe_id, ingredient_id)
);

-- 3. Batches mixed, and the ingredients each batch used (kept as mixed,
--    so later recipe changes do not alter past batches)
create table if not exists feed_batches (
  id          uuid primary key default gen_random_uuid(),
  mixed_on    date not null,
  recipe_id   uuid not null references feed_recipes(id),
  feed_type   text not null check (feed_type in ('Starter','Grower','Finisher','Layer mash','Pre-layer')),
  kg          numeric(12,2) not null check (kg > 0),
  entered_by  uuid references profiles(id) default auth.uid(),
  entered_at  timestamptz not null default now()
);

create table if not exists feed_batch_lines (
  id            uuid primary key default gen_random_uuid(),
  batch_id      uuid not null references feed_batches(id) on delete cascade,
  ingredient_id uuid not null references feed_ingredients(id),
  kg            numeric(12,2) not null check (kg >= 0),
  unit_cost     numeric(12,4) not null default 0 check (unit_cost >= 0)
);

-- 4. Ingredient stock (bought less used in batches) and average cost per kg
create or replace view v_ingredient_stock with (security_invoker = true) as
select i.id as ingredient_id, i.name,
  coalesce(p.bought_kg, 0) as bought_kg,
  coalesce(u.used_kg, 0)   as used_kg,
  coalesce(p.bought_kg, 0) - coalesce(u.used_kg, 0) as stock_kg,
  case when coalesce(p.costed_kg, 0) > 0 then p.total_cost / p.costed_kg end as avg_cost_per_kg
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
) u on u.ingredient_id = i.id;

-- 5. Security. Reading: staff in finance and management roles. Writing ingredients and
--    purchases: admin and manager. Recipes and batches: functions only.
alter table feed_ingredients      enable row level security;
alter table ingredient_purchases  enable row level security;
alter table feed_recipes          enable row level security;
alter table feed_recipe_lines     enable row level security;
alter table feed_batches          enable row level security;
alter table feed_batch_lines      enable row level security;

create policy read_feed_ingredients on feed_ingredients for select
  using (current_role_name() in ('admin','manager','accountant','director','auditor'));
create policy manage_feed_ingredients on feed_ingredients for all
  using (current_role_name() in ('admin','manager'))
  with check (current_role_name() in ('admin','manager'));

create policy read_ingredient_purchases on ingredient_purchases for select
  using (current_role_name() in ('admin','manager','accountant','director','auditor'));
create policy manage_ingredient_purchases on ingredient_purchases for all
  using (current_role_name() in ('admin','manager'))
  with check (current_role_name() in ('admin','manager'));

create policy read_feed_recipes on feed_recipes for select
  using (current_role_name() in ('admin','manager','accountant','director','auditor'));
create policy read_feed_recipe_lines on feed_recipe_lines for select
  using (current_role_name() in ('admin','manager','accountant','director','auditor'));
create policy read_feed_batches on feed_batches for select
  using (current_role_name() in ('admin','manager','accountant','director','auditor'));
create policy read_feed_batch_lines on feed_batch_lines for select
  using (current_role_name() in ('admin','manager','accountant','director','auditor'));

-- 6. Audit history on every table
do $fn$
declare t text;
begin
  foreach t in array array['feed_ingredients','ingredient_purchases','feed_recipes',
                           'feed_recipe_lines','feed_batches','feed_batch_lines'] loop
    execute format('drop trigger if exists audit_%1$s on %1$s', t);
    execute format('create trigger audit_%1$s after insert or update or delete on %1$s
                    for each row execute function write_audit()', t);
  end loop;
end $fn$;

-- 7. Starting ingredient list (edit or add to it in the app)
insert into feed_ingredients (name) values
  ('Maize'), ('Soybean meal'), ('Wheat bran'), ('Fish meal'),
  ('Concentrate (protein and premix)'), ('Vitamin and mineral premix'),
  ('Oyster shell (limestone)'), ('Salt'), ('Lysine'), ('Methionine')
on conflict (name) do nothing;

-- 8. Save a recipe. p_lines is a JSON array of {ingredient_id, percent}.
create or replace function save_feed_recipe(p_name text, p_feed_type text, p_lines jsonb)
returns uuid
language plpgsql
security definer
set search_path = public
as $fn$
declare
  rid uuid;
  total numeric;
begin
  if current_role_name() not in ('admin','manager') then
    raise exception 'Only an admin or manager can save recipes.';
  end if;
  if trim(coalesce(p_name, '')) = '' then raise exception 'Give the recipe a name.'; end if;
  if jsonb_typeof(p_lines) <> 'array' or jsonb_array_length(p_lines) = 0 then
    raise exception 'Add at least one ingredient to the recipe.';
  end if;

  select coalesce(sum((x->>'percent')::numeric), 0) into total from jsonb_array_elements(p_lines) x;
  if total <> 100 then
    raise exception 'The recipe adds up to % percent. It must add up to 100.', total;
  end if;

  insert into feed_recipes (name, feed_type)
  values (trim(p_name), p_feed_type)
  returning id into rid;

  insert into feed_recipe_lines (recipe_id, ingredient_id, percent)
  select rid, (x->>'ingredient_id')::uuid, (x->>'percent')::numeric
  from jsonb_array_elements(p_lines) x;

  return rid;
end;
$fn$;

-- 9. Mix a batch. Takes the ingredients out of stock and adds the finished feed
--    to that recipe's feed type. Blocked if any ingredient is short.
create or replace function mix_feed_batch(p_recipe_id uuid, p_mixed_on date, p_kg numeric)
returns uuid
language plpgsql
security definer
set search_path = public
as $fn$
declare
  r feed_recipes;
  total numeric;
  bid uuid;
  short text := '';
  rec record;
begin
  if current_role_name() not in ('admin','manager') then
    raise exception 'Only an admin or manager can mix feed.';
  end if;
  if p_kg is null or p_kg <= 0 then raise exception 'The batch must be more than 0 kg.'; end if;

  select * into r from feed_recipes where id = p_recipe_id and active;
  if r.id is null then raise exception 'Choose an active recipe.'; end if;

  select coalesce(sum(percent), 0) into total from feed_recipe_lines where recipe_id = r.id;
  if total <> 100 then raise exception 'This recipe adds up to % percent, not 100.', total; end if;

  for rec in
    select i.name, round(p_kg * l.percent / 100, 2) as need, coalesce(s.stock_kg, 0) as stock
    from feed_recipe_lines l
    join feed_ingredients i on i.id = l.ingredient_id
    left join v_ingredient_stock s on s.ingredient_id = l.ingredient_id
    where l.recipe_id = r.id
  loop
    if rec.need > rec.stock then
      short := short || rec.name || ' (needs ' || rec.need || ' kg, has ' || rec.stock || ' kg); ';
    end if;
  end loop;
  if short <> '' then raise exception 'Not enough in stock: %', short; end if;

  insert into feed_batches (mixed_on, recipe_id, feed_type, kg)
  values (p_mixed_on, r.id, r.feed_type, p_kg)
  returning id into bid;

  insert into feed_batch_lines (batch_id, ingredient_id, kg, unit_cost)
  select bid, l.ingredient_id, round(p_kg * l.percent / 100, 2), coalesce(s.avg_cost_per_kg, 0)
  from feed_recipe_lines l
  left join v_ingredient_stock s on s.ingredient_id = l.ingredient_id
  where l.recipe_id = r.id;

  return bid;
end;
$fn$;

revoke execute on function save_feed_recipe(text, text, jsonb) from public;
grant execute on function save_feed_recipe(text, text, jsonb) to authenticated;
revoke execute on function mix_feed_batch(uuid, date, numeric) from public;
grant execute on function mix_feed_batch(uuid, date, numeric) to authenticated;
