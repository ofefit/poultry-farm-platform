-- =====================================================================
-- Lets the auditor role read the tables the daily oversight check uses.
-- Read only. The auditor role cannot write to any of these tables.
-- Run in: Supabase dashboard -> SQL Editor, after phase3ad_targets_and_approval.sql.
-- =====================================================================

drop policy if exists auditor_read_daily_checks on daily_checks;
create policy auditor_read_daily_checks on daily_checks for select
  using (current_role_name() = 'auditor');

drop policy if exists auditor_read_mortality on mortality;
create policy auditor_read_mortality on mortality for select
  using (current_role_name() = 'auditor');

drop policy if exists auditor_read_egg_collections on egg_collections;
create policy auditor_read_egg_collections on egg_collections for select
  using (current_role_name() = 'auditor');

drop policy if exists auditor_read_flocks on flocks;
create policy auditor_read_flocks on flocks for select
  using (current_role_name() = 'auditor');

drop policy if exists auditor_read_coops on coops;
create policy auditor_read_coops on coops for select
  using (current_role_name() = 'auditor');

drop policy if exists auditor_read_expenses on expenses;
create policy auditor_read_expenses on expenses for select
  using (current_role_name() = 'auditor');

drop policy if exists auditor_read_vet_visits on vet_visits;
create policy auditor_read_vet_visits on vet_visits for select
  using (current_role_name() = 'auditor');

drop policy if exists auditor_read_lab_samples on lab_samples;
create policy auditor_read_lab_samples on lab_samples for select
  using (current_role_name() = 'auditor');

drop policy if exists auditor_read_audit_log on audit_log;
create policy auditor_read_audit_log on audit_log for select
  using (current_role_name() = 'auditor');
