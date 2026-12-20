-- =====================================================================
-- Step 1: remove the duplicate mortality record for coop C1 on 8 December 2026.
-- Keeps the 3-bird Heat record. Removes the 2-bird Unknown record entered directly in the SQL Editor.
-- Run in: Supabase dashboard -> SQL Editor. Run this before phase3ac_controls.sql.
-- =====================================================================

delete from mortality
where id = 'bdcb2244-d809-40f7-a44b-91f853be0c61'
  and record_date = '2026-12-08'
  and coop_id = 1
  and deaths = 2;
