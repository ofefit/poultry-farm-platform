-- =====================================================================
-- Only the administrator can add or change money accounts.
-- Before: the accountant could add and change accounts.
-- Read access is unchanged (administrator and accountant can still see them).
-- Run in: Supabase dashboard -> SQL Editor, after phase3ae_auditor_read.sql.
-- =====================================================================

drop policy if exists money_accounts_insert on accounts;
drop policy if exists accounts_insert_admin on accounts;
create policy accounts_insert_admin on accounts for insert
  with check (current_role_name() = 'admin');

drop policy if exists money_accounts_update on accounts;
drop policy if exists accounts_update_admin on accounts;
create policy accounts_update_admin on accounts for update
  using (current_role_name() = 'admin')
  with check (current_role_name() = 'admin');
