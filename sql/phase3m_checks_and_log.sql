-- =====================================================================
-- Health checks and a log of which SQL files have been run.
-- 1. schema_log: one row per SQL file, with the date it was run and by whom.
-- 2. v_table_security: lists every table in the public schema and flags any
--    table with row-level security off, or with no access rules at all.
-- Run in: Supabase dashboard -> SQL Editor, after phase3l_supplier_credit.sql.
-- =====================================================================

create table if not exists schema_log (
  file_name   text primary key,
  applied_at  timestamptz not null default now(),
  applied_by  uuid default auth.uid(),
  notes       text
);

alter table schema_log enable row level security;

drop policy if exists read_schema_log on schema_log;
create policy read_schema_log on schema_log for select
  using (current_role_name() = 'admin');

drop policy if exists write_schema_log on schema_log;
create policy write_schema_log on schema_log for all
  using (current_role_name() = 'admin')
  with check (current_role_name() = 'admin');

-- Backfill the files already run. Entries marked "confirm" were run earlier in the project
-- and should be checked against the record.
insert into schema_log (file_name, notes) values
  ('farm_phase1_schema.sql', 'Backfilled. Confirm.'),
  ('phase1b_handlers_flocks.sql', 'Backfilled. Confirm.'),
  ('phase1c_audit_history.sql', 'Backfilled. Confirm.'),
  ('phase1d_handler_assignments.sql', 'Backfilled.'),
  ('phase1e_backup_support.sql', 'Backfilled.'),
  ('phase1f_feed_store.sql', 'Backfilled.'),
  ('phase1g_vaccine_schedule.sql', 'Backfilled.'),
  ('phase2_sales_receivables.sql', 'Backfilled.'),
  ('phase3a_money.sql', 'Backfilled.'),
  ('phase3b_petty_cash.sql', 'Backfilled.'),
  ('phase3c_admin_users.sql', 'Backfilled.'),
  ('phase3d_feed_mill.sql', 'Backfilled.'),
  ('phase3e_ingredient_counts.sql', 'Backfilled.'),
  ('phase3f_waste.sql', 'Backfilled.'),
  ('phase3g_broiler_weighing.sql', 'Backfilled.'),
  ('phase3h_weighing_age.sql', 'Backfilled.'),
  ('phase3i_layer_weights.sql', 'Backfilled.'),
  ('phase3j_flock_plans.sql', 'Backfilled.'),
  ('phase3k_suppliers.sql', 'Backfilled.'),
  ('phase3l_supplier_credit.sql', 'Backfilled.'),
  ('phase3m_checks_and_log.sql', 'This file.')
on conflict (file_name) do nothing;

-- Security check: one row per table. Anything other than OK needs attention.
create or replace view v_table_security with (security_invoker = true) as
select c.relname as table_name,
  c.relrowsecurity as rls_enabled,
  count(p.oid) as policies,
  case
    when not c.relrowsecurity then 'RLS OFF: anyone with the publishable key can read and change this table'
    when count(p.oid) = 0 then 'NO POLICIES: nobody except the database owner can use this table'
    else 'OK'
  end as result
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
left join pg_policy p on p.polrelid = c.oid
where n.nspname = 'public' and c.relkind = 'r'
group by c.oid, c.relname, c.relrowsecurity
order by (case when c.relrowsecurity and count(p.oid) > 0 then 1 else 0 end), c.relname;
