-- =====================================================================
-- Vaccine programme: a planned schedule per bird type, by age in days.
-- The app works out what is due or overdue for each active flock and shows
-- it on the Today tab. A vaccine counts as given when a medicine dose for
-- that flock is recorded within 7 days either side of the due date.
--
-- The starting programme below is typical for layers and broilers. It must be
-- checked against the farm's vet and hatchery advice before use.
-- Run in: Supabase dashboard -> SQL Editor, after phase1f_feed_store.sql.
-- =====================================================================

-- 1. The vaccines themselves (added to the medicine list; existing names are kept).
insert into medicines (name, kind, unit, withdrawal_days) values
  ('ND + IB live vaccine (drinking water)',       'vaccine', 'doses', 0),
  ('Gumboro (IBD) live vaccine (drinking water)', 'vaccine', 'doses', 0),
  ('Fowl pox vaccine (wing web)',                'vaccine', 'doses', 0),
  ('ND killed vaccine (injection)',              'vaccine', 'doses', 0),
  ('ND + IB + EDS killed vaccine (injection)',   'vaccine', 'doses', 0)
on conflict (name) do nothing;

-- 2. The schedule table.
create table if not exists vaccine_schedule (
  id           uuid primary key default gen_random_uuid(),
  bird_type    text not null check (bird_type in ('layer','broiler')),
  medicine_id  uuid not null references medicines(id),
  age_days     integer not null check (age_days >= 0),
  repeat_days  integer check (repeat_days > 0),     -- null = given once
  notes        text,
  active       boolean not null default true,
  entered_by   uuid references profiles(id) default auth.uid(),
  entered_at   timestamptz not null default now()
);

alter table vaccine_schedule enable row level security;

create policy read_vaccine_schedule on vaccine_schedule for select
  using (current_role_name() is not null);
create policy manage_vaccine_schedule on vaccine_schedule for all
  using (current_role_name() in ('admin','manager'))
  with check (current_role_name() in ('admin','manager'));

drop trigger if exists audit_vaccine_schedule on vaccine_schedule;
create trigger audit_vaccine_schedule
  after insert or update or delete on vaccine_schedule
  for each row execute function write_audit();

-- 3. The starting programme (re-running this does not add duplicates).
insert into vaccine_schedule (bird_type, medicine_id, age_days, notes)
select v.bird_type, m.id, v.age_days, v.notes
from (values
  ('layer',   'ND + IB live vaccine (drinking water)',       7,   'Starting programme. Confirm with the vet.'),
  ('layer',   'Gumboro (IBD) live vaccine (drinking water)', 14,  'Starting programme. Confirm with the vet.'),
  ('layer',   'ND + IB live vaccine (drinking water)',       21,  'Booster. Confirm with the vet.'),
  ('layer',   'Fowl pox vaccine (wing web)',                 49,  'Around 7 weeks. Confirm with the vet.'),
  ('layer',   'ND killed vaccine (injection)',               112, 'Around 16 weeks, before lay. Confirm with the vet.'),
  ('layer',   'ND + IB + EDS killed vaccine (injection)',    126, 'Around 18 weeks, before lay. Confirm with the vet.'),
  ('broiler', 'ND + IB live vaccine (drinking water)',       7,   'Starting programme. Confirm with the hatchery or vet.'),
  ('broiler', 'Gumboro (IBD) live vaccine (drinking water)', 14,  'Starting programme. Confirm with the hatchery or vet.')
) as v(bird_type, medicine_name, age_days, notes)
join medicines m on m.name = v.medicine_name
where not exists (
  select 1 from vaccine_schedule s
  where s.bird_type = v.bird_type and s.age_days = v.age_days and s.medicine_id = m.id
);
