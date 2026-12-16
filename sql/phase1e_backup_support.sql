-- =====================================================================
-- Backup support: lets the app show how full the database is, so the
-- owner is warned before the free-plan limit is reached.
-- Run in: Supabase dashboard -> SQL Editor, after phase1d_handler_assignments.sql.
-- Safe to run more than once.
-- =====================================================================

create index if not exists audit_log_changed_at on audit_log (changed_at);

-- Returns the database size in bytes and the number of history entries.
-- Only signed-in staff can call it, and it returns counts, not records.
create or replace function farm_usage()
returns table (db_bytes bigint, audit_rows bigint)
language plpgsql security definer set search_path = public as $$
begin
  if current_role_name() is null then
    raise exception 'Sign in to see database usage.';
  end if;
  return query
    select pg_database_size(current_database()), (select count(*) from audit_log)::bigint;
end
$$;

revoke all on function farm_usage() from public;
grant execute on function farm_usage() to authenticated;
