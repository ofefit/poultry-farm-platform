-- =====================================================================
-- Layer weights and egg weights, recorded weekly by staff.
-- Each weighing stores the age of the flock on the day (age_days), using the
-- same trigger as the broiler weighings (set_weighing_age, from phase3h).
-- Run in: Supabase dashboard -> SQL Editor, after phase3h_weighing_age.sql.
-- =====================================================================

-- Weekly weighing of a sample of hens
create table if not exists layer_weighings (
  id             uuid primary key default gen_random_uuid(),
  flock_id       uuid not null references flocks(id),
  weighed_on     date not null,
  age_days       integer,
  birds_sampled  integer not null check (birds_sampled > 0),
  sample_kg      numeric(10,3) not null check (sample_kg > 0),   -- total weight of the sampled hens
  notes          text,
  entered_by     uuid references profiles(id) default auth.uid(),
  entered_at     timestamptz not null default now()
);

-- Weekly weighing of a sample of eggs
create table if not exists egg_weighings (
  id             uuid primary key default gen_random_uuid(),
  flock_id       uuid not null references flocks(id),
  weighed_on     date not null,
  age_days       integer,
  eggs_sampled   integer not null check (eggs_sampled > 0),
  sample_grams   numeric(10,2) not null check (sample_grams > 0),  -- total weight of the sampled eggs
  notes          text,
  entered_by     uuid references profiles(id) default auth.uid(),
  entered_at     timestamptz not null default now()
);

alter table layer_weighings enable row level security;
alter table egg_weighings enable row level security;

-- Any signed-in staff member can record a weighing, as themselves only.
-- Corrections and deletions are for admin and manager, and are kept in the audit history.
drop policy if exists read_layer_weighings on layer_weighings;
create policy read_layer_weighings on layer_weighings for select
  using (current_role_name() is not null);
drop policy if exists record_layer_weighings on layer_weighings;
create policy record_layer_weighings on layer_weighings for insert
  with check (current_role_name() is not null and entered_by = auth.uid());
drop policy if exists correct_layer_weighings on layer_weighings;
create policy correct_layer_weighings on layer_weighings for update
  using (current_role_name() in ('admin','manager'))
  with check (current_role_name() in ('admin','manager'));
drop policy if exists delete_layer_weighings on layer_weighings;
create policy delete_layer_weighings on layer_weighings for delete
  using (current_role_name() in ('admin','manager'));

drop policy if exists read_egg_weighings on egg_weighings;
create policy read_egg_weighings on egg_weighings for select
  using (current_role_name() is not null);
drop policy if exists record_egg_weighings on egg_weighings;
create policy record_egg_weighings on egg_weighings for insert
  with check (current_role_name() is not null and entered_by = auth.uid());
drop policy if exists correct_egg_weighings on egg_weighings;
create policy correct_egg_weighings on egg_weighings for update
  using (current_role_name() in ('admin','manager'))
  with check (current_role_name() in ('admin','manager'));
drop policy if exists delete_egg_weighings on egg_weighings;
create policy delete_egg_weighings on egg_weighings for delete
  using (current_role_name() in ('admin','manager'));

-- Audit history
drop trigger if exists audit_layer_weighings on layer_weighings;
create trigger audit_layer_weighings
  after insert or update or delete on layer_weighings
  for each row execute function write_audit();

drop trigger if exists audit_egg_weighings on egg_weighings;
create trigger audit_egg_weighings
  after insert or update or delete on egg_weighings
  for each row execute function write_audit();

-- Age of the flock on the weighing day, set by the database
drop trigger if exists set_layer_weighing_age on layer_weighings;
create trigger set_layer_weighing_age
  before insert or update of weighed_on, flock_id on layer_weighings
  for each row execute function set_weighing_age();

drop trigger if exists set_egg_weighing_age on egg_weighings;
create trigger set_egg_weighing_age
  before insert or update of weighed_on, flock_id on egg_weighings
  for each row execute function set_weighing_age();

-- Fill in the age for any weighings already saved (none expected yet, but safe to run).
update layer_weighings w set age_days = w.weighed_on - f.placed_on
from flocks f where f.id = w.flock_id and w.age_days is null;

update egg_weighings w set age_days = w.weighed_on - f.placed_on
from flocks f where f.id = w.flock_id and w.age_days is null;
