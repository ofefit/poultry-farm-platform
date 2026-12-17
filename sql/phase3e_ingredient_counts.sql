-- =====================================================================
-- Ingredient stock counts. Staff count each ingredient at least weekly and
-- record it. The count is recorded without showing the expected figure, so
-- staff count what is there. The app then compares each count with what
-- purchases and mixing say should be there.
-- Run in: Supabase dashboard -> SQL Editor, after phase3d_feed_mill.sql.
-- =====================================================================

create table if not exists ingredient_counts (
  id           uuid primary key default gen_random_uuid(),
  counted_on   date not null,
  ingredient_id uuid not null references feed_ingredients(id),
  kg_counted   numeric(12,2) not null check (kg_counted >= 0),
  notes        text,
  counted_by   uuid references profiles(id) default auth.uid(),
  entered_at   timestamptz not null default now()
);

alter table ingredient_counts enable row level security;

-- Any signed-in staff member can record a count, and only as themselves.
create policy read_ingredient_counts on ingredient_counts for select
  using (current_role_name() is not null);
create policy record_ingredient_counts on ingredient_counts for insert
  with check (current_role_name() is not null and counted_by = auth.uid());

-- Corrections by admin or manager only. Every change is in the audit history.
create policy correct_ingredient_counts on ingredient_counts for update
  using (current_role_name() in ('admin','manager'))
  with check (current_role_name() in ('admin','manager'));
create policy delete_ingredient_counts on ingredient_counts for delete
  using (current_role_name() in ('admin','manager'));

-- Every staff member can see the ingredient names (to count them).
drop policy if exists read_feed_ingredients on feed_ingredients;
create policy read_feed_ingredients on feed_ingredients for select
  using (current_role_name() is not null);

drop trigger if exists audit_ingredient_counts on ingredient_counts;
create trigger audit_ingredient_counts
  after insert or update or delete on ingredient_counts
  for each row execute function write_audit();
