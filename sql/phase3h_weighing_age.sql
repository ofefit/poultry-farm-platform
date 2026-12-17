-- =====================================================================
-- Age of the birds at each broiler weighing.
-- The database works out age_days from the flock's placed_on date and the
-- weighing date, whenever a weighing is saved or its date or flock is changed.
-- So the age is always fixed at the time of the weighing, and cannot drift.
-- Run in: Supabase dashboard -> SQL Editor, after phase3g_broiler_weighing.sql.
-- =====================================================================

alter table broiler_weighings add column if not exists age_days integer;

create or replace function set_weighing_age()
returns trigger
language plpgsql
set search_path = public
as $fn$
begin
  new.age_days := (
    select new.weighed_on - f.placed_on
    from flocks f
    where f.id = new.flock_id
  );
  return new;
end;
$fn$;

drop trigger if exists set_weighing_age on broiler_weighings;
create trigger set_weighing_age
  before insert or update of weighed_on, flock_id on broiler_weighings
  for each row execute function set_weighing_age();

-- Fill in the age for weighings that were already saved.
update broiler_weighings w
set age_days = w.weighed_on - f.placed_on
from flocks f
where f.id = w.flock_id
  and w.age_days is null;
