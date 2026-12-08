-- =====================================================================
-- REMOVE ALL TEST DATA. Run only when the platform goes live, and only
-- after confirming with the owner that no real records are affected.
-- Run in: Supabase dashboard -> SQL Editor.
--
-- Note: this also removes records entered in the app before flocks were
-- linked (flock_id is empty). Check that no real records exist first:
--   select count(*) from daily_checks where flock_id is null;
-- =====================================================================

delete from medicine_doses where lot_number like 'TEST-LOT-%';
delete from egg_collections where flock_id in (select id from flocks where source = 'TEST DATA');
delete from mortality       where flock_id in (select id from flocks where source = 'TEST DATA');
delete from daily_checks    where flock_id in (select id from flocks where source = 'TEST DATA');
delete from flocks          where source = 'TEST DATA';

-- Early test entries made in the app before flocks were linked:
delete from daily_checks    where flock_id is null;
delete from mortality       where flock_id is null;
delete from egg_collections where flock_id is null;
