-- =====================================================================
-- TEST DATA ONLY - fictional records for trying the app.
-- Run once in: Supabase dashboard -> SQL Editor, AFTER farm_phase1_schema.sql.
-- Every row is marked so it can be removed later with test_data_cleanup.sql:
--   flocks use codes starting "TEST-" and source 'TEST DATA'
--   medicine doses use lot numbers starting "TEST-LOT-"
-- Withdrawal periods on medicines are still placeholders (0 days).
-- =====================================================================

-- 1. Test flocks: layers in C1-C5, broilers in C6-C9
insert into flocks (code, coop_id, bird_type, breed, placed_on, placed_count, source) values
('TEST-L-C1', (select id from coops where code='C1'), 'layer',   'Isa Brown (test)',  '2026-09-01', 2200, 'TEST DATA'),
('TEST-L-C2', (select id from coops where code='C2'), 'layer',   'Isa Brown (test)',  '2026-09-01', 2200, 'TEST DATA'),
('TEST-L-C3', (select id from coops where code='C3'), 'layer',   'Lohmann (test)',    '2026-09-15', 2200, 'TEST DATA'),
('TEST-L-C4', (select id from coops where code='C4'), 'layer',   'Lohmann (test)',    '2026-09-15', 2200, 'TEST DATA'),
('TEST-L-C5', (select id from coops where code='C5'), 'layer',   'Isa Brown (test)',  '2026-10-01', 2200, 'TEST DATA'),
('TEST-B-C6', (select id from coops where code='C6'), 'broiler', 'Cobb 500 (test)',   '2026-10-20', 1100, 'TEST DATA'),
('TEST-B-C7', (select id from coops where code='C7'), 'broiler', 'Cobb 500 (test)',   '2026-10-20', 1100, 'TEST DATA'),
('TEST-B-C8', (select id from coops where code='C8'), 'broiler', 'Ross 308 (test)',   '2026-11-03', 1100, 'TEST DATA'),
('TEST-B-C9', (select id from coops where code='C9'), 'broiler', 'Ross 308 (test)',   '2026-11-03', 1100, 'TEST DATA');

-- 2. Daily checks: temperatures, feed and water, every day for 14 days (25 Nov to 8 Dec)
--    C1 already has a test row for 8 Dec from earlier, so that one day is skipped.
insert into daily_checks (record_date, coop_id, flock_id, temp_am_c, temp_pm_c, feed_kg, feed_type, water_l, notes)
select d::date, f.coop_id, f.id,
  round((29 + random()*4)::numeric, 1),
  round((25 + random()*5)::numeric, 1),
  round((f.placed_count * 0.105 + random()*10)::numeric, 2),
  case when f.bird_type = 'layer' then 'Layer mash' else 'Grower' end,
  round((f.placed_count * 0.2 + random()*20)::numeric, 2),
  'TEST DATA'
from generate_series('2026-11-25'::date, '2026-12-08'::date, interval '1 day') d
cross join flocks f
where f.source = 'TEST DATA'
on conflict (record_date, coop_id) do nothing;

-- 3. Mortality: about 40% of coop-days have a small number of deaths
insert into mortality (record_date, coop_id, flock_id, deaths, cause)
select d::date, f.coop_id, f.id, floor(random()*4)::int, 'Unknown'
from generate_series('2026-11-25'::date, '2026-12-08'::date, interval '1 day') d
cross join flocks f
where f.source = 'TEST DATA' and random() < 0.4;

-- 4. Egg collections for the layer flocks, with grading and crate counts (30 eggs per crate)
with base as materialized (
  select d::date as record_date, f.coop_id, f.id as flock_id,
    floor(f.placed_count * (0.78 + random()*0.08))::int as total_eggs,
    floor(random()*20)::int as cracked,
    floor(random()*10)::int as dirty,
    floor(random()*15)::int as small,
    floor(random()*5)::int  as rejects
  from generate_series('2026-11-25'::date, '2026-12-08'::date, interval '1 day') d
  cross join flocks f
  where f.source = 'TEST DATA' and f.bird_type = 'layer'
)
insert into egg_collections (record_date, coop_id, flock_id, total_eggs, full_crates, loose_eggs, cracked, dirty, small, rejects)
select record_date, coop_id, flock_id, total_eggs,
  (total_eggs - cracked - dirty - small - rejects) / 30,
  (total_eggs - cracked - dirty - small - rejects) % 30,
  cracked, dirty, small, rejects
from base;

-- 5. A few medicine records, so the sale-block rule has something to show
insert into medicine_doses (given_on, given_time, coop_id, flock_id, medicine_id, quantity, unit, lot_number, expiry_date) values
('2026-11-30', '09:00', (select id from coops where code='C1'), (select id from flocks where code='TEST-L-C1'),
   (select id from medicines where name='Newcastle disease vaccine'), 2200, 'doses', 'TEST-LOT-01', '2027-06-30'),
('2026-12-03', '10:30', (select id from coops where code='C6'), (select id from flocks where code='TEST-B-C6'),
   (select id from medicines where name='Oxytetracycline'), 50, 'ml', 'TEST-LOT-02', '2027-03-31'),
('2026-12-05', '08:15', (select id from coops where code='C2'), (select id from flocks where code='TEST-L-C2'),
   (select id from medicines where name='Multivitamin (ADE)'), 100, 'ml', 'TEST-LOT-03', '2027-09-30');
