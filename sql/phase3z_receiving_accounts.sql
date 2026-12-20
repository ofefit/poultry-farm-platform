-- =====================================================================
-- Accounts that money is received into (payments and the "Received into" list).
-- Adds the five accounts. Accounts that already exist with these names are left as they are.
-- Other accounts are not changed here.
-- Run in: Supabase dashboard -> SQL Editor, after phase3y_customer_details.sql.
-- =====================================================================

insert into accounts (name, kind, opening_balance, opening_date) values
  ('MTN Momo - Layer',   'momo', 0, current_date),
  ('MTN Momo - Broiler', 'momo', 0, current_date),
  ('CASH',               'cash', 0, current_date),
  ('Deposit - GCB',      'bank', 0, current_date),
  ('Deposit - ADB',      'bank', 0, current_date)
on conflict (name) do nothing;
