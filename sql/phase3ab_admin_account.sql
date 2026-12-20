-- =====================================================================
-- Adds "Admin" to the "Received into" list. Kind is petty_cash, so it is not left out
-- of the list the way the cash account is. Keeps it active if phase3aa was run before.
-- Run in: Supabase dashboard -> SQL Editor, after phase3aa_receiving_methods.sql.
-- =====================================================================

insert into accounts (name, kind, opening_balance, opening_date) values
  ('Admin', 'petty_cash', 0, current_date)
on conflict (name) do nothing;

update accounts set active = true where name = 'Admin';
