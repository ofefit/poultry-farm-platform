-- =====================================================================
-- Handler assignments: which handler was at which coop, and for how long.
-- Run in: Supabase dashboard -> SQL Editor, after phase1c_audit_history.sql.
-- Changes go through assign_handler(), which closes the previous handler's
-- period and starts the new one in one step.
-- =====================================================================

create table if not exists handler_assignments (
  id          uuid primary key default gen_random_uuid(),
  coop_id     integer not null references coops(id),
  handler_id  uuid not null references handlers(id),
  start_date  date not null,
  end_date    date,                       -- inclusive; null = still there
  notes       text,
  created_at  timestamptz not null default now(),
  check (end_date is null or end_date >= start_date)
);

-- A coop can have only one handler at a time: periods may not overlap.
create or replace function check_handler_overlap()
returns trigger language plpgsql as $$
begin
  if exists (
    select 1 from handler_assignments a
    where a.coop_id = new.coop_id
      and a.id <> new.id
      and a.start_date <= coalesce(new.end_date, date '9999-12-31')
      and coalesce(a.end_date, date '9999-12-31') >= new.start_date
  ) then
    raise exception 'This coop already has a handler for part of that period.';
  end if;
  return new;
end
$$;

drop trigger if exists handler_assignments_overlap on handler_assignments;
create trigger handler_assignments_overlap
  before insert or update on handler_assignments
  for each row execute function check_handler_overlap();

-- Assign a handler from a start date. The previous handler's period ends the
-- day before, so the time at each coop is never counted twice.
create or replace function assign_handler(p_coop integer, p_handler uuid, p_start date, p_notes text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare new_id uuid;
begin
  if current_role_name() not in ('admin','manager') then
    raise exception 'Only admins and managers can assign handlers.';
  end if;
  if not exists (select 1 from handlers where id = p_handler and active) then
    raise exception 'This handler is not active.';
  end if;

  update handler_assignments
     set end_date = p_start - 1
   where coop_id = p_coop and end_date is null and start_date < p_start;

  -- A handler can be at one coop at a time: close their open period at any other coop
  update handler_assignments
     set end_date = p_start - 1
   where handler_id = p_handler and end_date is null
     and start_date < p_start and coop_id <> p_coop;

  insert into handler_assignments (coop_id, handler_id, start_date, notes)
  values (p_coop, p_handler, p_start, p_notes)
  returning id into new_id;
  return new_id;
end
$$;

alter table handler_assignments enable row level security;

create policy read_assignments on handler_assignments for select
  using (current_role_name() is not null);

create policy manage_assignments on handler_assignments for all
  using (current_role_name() in ('admin','manager'))
  with check (current_role_name() in ('admin','manager'));

create trigger audit_handler_assignments
  after insert or update or delete on handler_assignments
  for each row execute function write_audit();
