-- =====================================================================
-- Flock planning: planned chick orders per coop.
-- A plan is confirmed once the birds arrive. Confirming creates the real flock
-- and closes the coop's previous active flock on the placement date, the same
-- as adding a flock on the Flocks tab.
-- Run in: Supabase dashboard -> SQL Editor, after phase3i_layer_weights.sql.
-- =====================================================================

create table if not exists flock_plans (
  id             uuid primary key default gen_random_uuid(),
  coop_id        integer not null references coops(id),
  bird_type      text not null check (bird_type in ('layer','broiler')),
  breed          text,
  source         text,
  planned_on     date not null,
  planned_count  integer not null check (planned_count > 0),
  status         text not null default 'planned' check (status in ('planned','placed','cancelled')),
  flock_id       uuid references flocks(id),
  notes          text,
  entered_by     uuid references profiles(id) default auth.uid(),
  entered_at     timestamptz not null default now()
);

alter table flock_plans enable row level security;

-- Everyone signed in can see the plans; admin, manager and director make and change them.
drop policy if exists read_flock_plans on flock_plans;
create policy read_flock_plans on flock_plans for select
  using (current_role_name() is not null);

drop policy if exists manage_flock_plans on flock_plans;
create policy manage_flock_plans on flock_plans for all
  using (current_role_name() in ('admin','manager','director'))
  with check (current_role_name() in ('admin','manager','director'));

drop trigger if exists audit_flock_plans on flock_plans;
create trigger audit_flock_plans
  after insert or update or delete on flock_plans
  for each row execute function write_audit();

-- Confirm a planned placement: creates the flock and closes the coop's previous flock.
-- Runs with the caller's rights, so the flocks table rules still apply.
create or replace function confirm_flock_plan(p_plan_id uuid, p_placed_on date, p_placed_count integer)
returns uuid
language plpgsql
set search_path = public
as $fn$
declare
  plan flock_plans%rowtype;
  coop_code text;
  new_id uuid;
begin
  select * into plan from flock_plans where id = p_plan_id;
  if not found then
    raise exception 'That planned placement was not found.';
  end if;
  if plan.status <> 'planned' then
    raise exception 'This placement is already %.', plan.status;
  end if;
  if p_placed_count is null or p_placed_count <= 0 then
    raise exception 'Enter the number of birds placed.';
  end if;

  select code into coop_code from coops where id = plan.coop_id;

  insert into flocks (code, coop_id, bird_type, breed, placed_on, placed_count, source, status)
  values (
    (case when plan.bird_type = 'layer' then 'L' else 'B' end)
      || '-' || to_char(p_placed_on, 'YYYYMMDD') || '-' || coop_code,
    plan.coop_id, plan.bird_type, plan.breed, p_placed_on, p_placed_count, plan.source, 'active'
  )
  returning id into new_id;

  update flocks set status = 'closed', closed_on = p_placed_on
  where coop_id = plan.coop_id and status = 'active' and id <> new_id;

  update flock_plans set status = 'placed', flock_id = new_id
  where id = p_plan_id;

  return new_id;
end;
$fn$;
