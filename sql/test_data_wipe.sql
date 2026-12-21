-- =====================================================================
-- WIPE ALL TEST TRANSACTIONS. Run only on the administrator's instruction.
--
-- Clears every day-to-day record: daily checks, mortality, eggs, weighings,
-- feed, medicines given, vet visits, lab samples, spot checks, expenses,
-- supplier purchases and payments, invoices, payments, statements, transfers,
-- crate movements, flocks and weight targets.
--
-- KEPT (set-up that real use needs):
--   profiles (staff logins and roles), coops, accounts (balances reset to
--   their opening balances), customers, suppliers, handlers, products,
--   price_list, medicines, feed_ingredients, feed_recipes, feed_recipe_lines,
--   vaccine_schedule, audit_log, schema_log.
--
-- TRUNCATE is used, so it clears the tables at once and does not write
-- one audit line per row. The record of this wipe is this file.
--
-- HOW TO RUN
--   1. Run this file as it is. It rolls back at the end: nothing is removed.
--      Check there is no error.
--   2. To remove the data for real, change the last line from
--      "rollback;" to "commit;" and run the file again.
-- =====================================================================

begin;

truncate table
  spot_check_notes,
  spot_checks,
  daily_checks,
  mortality,
  egg_collections,
  egg_weighings,
  layer_weighings,
  broiler_weighings,
  egg_losses,
  egg_stock_counts,
  feed_batch_lines,
  feed_batches,
  feed_counts,
  feed_purchases,
  feed_waste,
  ingredient_counts,
  ingredient_purchases,
  medicine_doses,
  vet_visits,
  lab_samples,
  handler_assignments,
  weight_targets,
  flock_plans,
  flock_removals,
  flocks,
  expenses,
  supplier_payment_allocations,
  supplier_payments,
  supplier_purchases,
  payment_allocations,
  payments,
  invoice_lines,
  invoices,
  crate_movements,
  statement_lines,
  transfers
restart identity;

-- Balances are now the opening balances only.
select name, opening_balance from accounts order by name;

rollback;
