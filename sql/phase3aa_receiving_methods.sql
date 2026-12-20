-- =====================================================================
-- 1. Accounts: keep only the five receiving accounts (plus CASH, which stays for expenses).
--    Other accounts are hidden, not deleted, so past records still exist.
-- 2. Payment methods: Cash, Cheque, Momo, Bank transfer. The older method names stay
--    allowed so past payments are unchanged.
-- Run in: Supabase dashboard -> SQL Editor, after phase3z_receiving_accounts.sql.
-- =====================================================================

-- 1. Accounts
update accounts set active = true
  where name in ('MTN Momo - Layer','MTN Momo - Broiler','CASH','Deposit - GCB','Deposit - ADB');

update accounts set active = false
  where name not in ('MTN Momo - Layer','MTN Momo - Broiler','CASH','Deposit - GCB','Deposit - ADB');

-- 2. Payment methods
alter table payments drop constraint if exists payments_method_check;
alter table payments add constraint payments_method_check check (method in
  ('Cash','Cheque','Momo','Bank transfer','MTN MoMo','Telecel Cash','AT Money'));
