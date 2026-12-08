-- =====================================================================
-- Phase 1b: handler list and flock management
-- Run once in: Supabase dashboard -> SQL Editor, BEFORE reloading the app.
-- =====================================================================

-- 1. Handler list (coop handlers do not need logins)
create table handlers (
  id         uuid primary key default gen_random_uuid(),
  full_name  text not null,
  phone      text,
  active     boolean not null default true,
  created_at timestamptz not null default now()
);

alter table handlers enable row level security;

create policy read_handlers on handlers for select
  using (current_role_name() is not null);

create policy manage_handlers on handlers for all
  using (current_role_name() in ('admin','manager'))
  with check (current_role_name() in ('admin','manager'));

-- 2. Link daily checks and egg collections to handlers.
--    These columns were empty (no handler was recorded before), so replacing them loses nothing.
alter table daily_checks drop column handler_id;
alter table daily_checks add column handler_id uuid references handlers(id);

alter table egg_collections drop column handler_id;
alter table egg_collections drop column sorted_by;
alter table egg_collections add column collected_by uuid references handlers(id);
alter table egg_collections add column sorted_by    uuid references handlers(id);

-- 3. Flocks: managers and admins can add flocks and close old ones.
--    The manage_flocks policy from phase 1 already covers this.
