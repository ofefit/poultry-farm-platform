-- =====================================================================
-- Eggs are counted and recorded by the administrator only.
-- Staff counts have not been reliable (eggs and crates of eggs have gone missing),
-- so only admin can add egg collections, egg store counts, and egg losses.
-- Managers and directors can still see them, and managers can still correct them
-- on the Corrections tab (unchanged).
-- Run in: Supabase dashboard -> SQL Editor, after phase3t_same_day_edit.sql.
-- =====================================================================

-- Egg collections: admin only
drop policy if exists enter_eggs on egg_collections;
create policy enter_eggs on egg_collections for insert
  with check (current_role_name() = 'admin');

-- Egg store counts: admin only
drop policy if exists record_egg_stock_counts on egg_stock_counts;
create policy record_egg_stock_counts on egg_stock_counts for insert
  with check (current_role_name() = 'admin' and counted_by = auth.uid());

-- Egg losses: admin only
drop policy if exists record_egg_losses on egg_losses;
create policy record_egg_losses on egg_losses for insert
  with check (current_role_name() = 'admin' and entered_by = auth.uid());
