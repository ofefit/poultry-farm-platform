-- =====================================================================
-- Phase 1c: change history (audit log)
-- Run once in: Supabase dashboard -> SQL Editor, BEFORE reloading the app.
-- Records every insert, update and delete on farm data, with who made it
-- and what changed. Written by the database itself, so the app cannot skip it.
-- History cannot be edited or deleted, even from the SQL Editor.
-- Changes made before this script runs are not in the history.
-- =====================================================================

create table audit_log (
  id              bigint generated always as identity primary key,
  table_name      text not null,
  record_id       text not null,
  action          text not null check (action in ('INSERT','UPDATE','DELETE')),
  changed_by      uuid,
  changed_by_name text,
  changed_at      timestamptz not null default now(),
  changes         jsonb,      -- for updates: { field: { old, new } }
  old_values      jsonb,
  new_values      jsonb
);

create index audit_log_changed_at on audit_log (changed_at);
create index audit_log_table_record on audit_log (table_name, record_id);

-- Writes the history. Runs with the database owner's rights, so users cannot switch it off.
create or replace function write_audit()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  old_j jsonb := case when TG_OP in ('UPDATE','DELETE') then to_jsonb(OLD) else null end;
  new_j jsonb := case when TG_OP in ('INSERT','UPDATE') then to_jsonb(NEW) else null end;
  diff  jsonb := '{}'::jsonb;
  k     text;
  who   uuid := auth.uid();
  who_name text;
begin
  if TG_OP = 'UPDATE' then
    for k in select jsonb_object_keys(new_j) loop
      if (old_j -> k) is distinct from (new_j -> k) then
        diff := diff || jsonb_build_object(k, jsonb_build_object('old', old_j -> k, 'new', new_j -> k));
      end if;
    end loop;
    -- Nothing actually changed (for example, a save with the same values): no history entry.
    if diff = '{}'::jsonb then
      return NEW;
    end if;
  end if;

  select full_name into who_name from profiles where id = who;

  insert into audit_log (table_name, record_id, action, changed_by, changed_by_name, changes, old_values, new_values)
  values (
    TG_TABLE_NAME,
    coalesce(new_j ->> 'id', old_j ->> 'id', ''),
    TG_OP,
    who,
    who_name,
    case when TG_OP = 'UPDATE' then diff else null end,
    old_j,
    new_j
  );
  return coalesce(NEW, OLD);
end
$$;

-- Attach the history to every farm table.
create trigger audit_daily_checks    after insert or update or delete on daily_checks    for each row execute function write_audit();
create trigger audit_mortality       after insert or update or delete on mortality       for each row execute function write_audit();
create trigger audit_egg_collections after insert or update or delete on egg_collections for each row execute function write_audit();
create trigger audit_medicine_doses  after insert or update or delete on medicine_doses  for each row execute function write_audit();
create trigger audit_flocks          after insert or update or delete on flocks          for each row execute function write_audit();
create trigger audit_handlers        after insert or update or delete on handlers        for each row execute function write_audit();
create trigger audit_medicines       after insert or update or delete on medicines       for each row execute function write_audit();
create trigger audit_profiles        after insert or update or delete on profiles        for each row execute function write_audit();
create trigger audit_coops           after insert or update or delete on coops           for each row execute function write_audit();

-- History is append-only: nobody can change or remove an entry.
create or replace function block_audit_change()
returns trigger
language plpgsql
as $$
begin
  raise exception 'The change history cannot be edited or deleted.';
end
$$;

create trigger audit_log_protect
  before update or delete on audit_log
  for each row execute function block_audit_change();

revoke update, delete, truncate on audit_log from authenticated, anon;

-- Row level security: managers, directors, admins and auditors can read the history.
alter table audit_log enable row level security;

create policy read_audit on audit_log for select
  using (current_role_name() in ('admin','director','manager','auditor'));
