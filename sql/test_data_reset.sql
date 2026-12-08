-- =====================================================================
-- RESET TEST DATA ONLY. Removes rows created by test_data_seed.sql so
-- the seed can be run again with a new layout. Leaves real entries alone.
-- Run in: Supabase dashboard -> SQL Editor, then run test_data_seed.sql.
-- =====================================================================

delete from medicine_doses  where lot_number like 'TEST-LOT-%';
delete from egg_collections where flock_id in (select id from flocks where source = 'TEST DATA');
delete from mortality       where flock_id in (select id from flocks where source = 'TEST DATA');
delete from daily_checks    where flock_id in (select id from flocks where source = 'TEST DATA');
delete from flocks          where source = 'TEST DATA';
