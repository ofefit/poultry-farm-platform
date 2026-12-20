-- =====================================================================
-- Controls, from the platform review:
--  1. Money tables: no delete for anyone. Voids and corrections only.
--  2. Stock and farm tables: no delete for anyone.
--  5. Handlers can record only for today and yesterday.
--  6. One mortality record per coop per day (the database refuses a second).
--  7. Only the administrator can change egg collection records.
--  8. Every table is audited.
-- Run in: Supabase dashboard -> SQL Editor, after phase3aa, phase3ab, phase3x, phase3y and phase3z
-- (run it once; it is safe to run again).
-- =====================================================================

-- ---------- 1. Money tables: split "for all" into read, insert and update ----------

-- customers
drop policy if exists sales_customers on customers;
drop policy if exists sales_customers_read on customers;
create policy sales_customers_read on customers for select using (current_role_name() in ('admin','manager','accountant'));
drop policy if exists sales_customers_insert on customers;
create policy sales_customers_insert on customers for insert with check (current_role_name() in ('admin','manager','accountant'));
drop policy if exists sales_customers_update on customers;
create policy sales_customers_update on customers for update using (current_role_name() in ('admin','manager','accountant')) with check (current_role_name() in ('admin','manager','accountant'));

-- invoices
drop policy if exists sales_invoices on invoices;
drop policy if exists sales_invoices_read on invoices;
create policy sales_invoices_read on invoices for select using (current_role_name() in ('admin','manager','accountant'));
drop policy if exists sales_invoices_insert on invoices;
create policy sales_invoices_insert on invoices for insert with check (current_role_name() in ('admin','manager','accountant'));
drop policy if exists sales_invoices_update on invoices;
create policy sales_invoices_update on invoices for update using (current_role_name() in ('admin','manager','accountant')) with check (current_role_name() in ('admin','manager','accountant'));

-- invoice_lines
drop policy if exists sales_lines on invoice_lines;
drop policy if exists sales_lines_read on invoice_lines;
create policy sales_lines_read on invoice_lines for select using (current_role_name() in ('admin','manager','accountant'));
drop policy if exists sales_lines_insert on invoice_lines;
create policy sales_lines_insert on invoice_lines for insert with check (current_role_name() in ('admin','manager','accountant'));
drop policy if exists sales_lines_update on invoice_lines;
create policy sales_lines_update on invoice_lines for update using (current_role_name() in ('admin','manager','accountant')) with check (current_role_name() in ('admin','manager','accountant'));

-- crate_movements
drop policy if exists sales_crates on crate_movements;
drop policy if exists sales_crates_read on crate_movements;
create policy sales_crates_read on crate_movements for select using (current_role_name() in ('admin','manager','accountant'));
drop policy if exists sales_crates_insert on crate_movements;
create policy sales_crates_insert on crate_movements for insert with check (current_role_name() in ('admin','manager','accountant'));
drop policy if exists sales_crates_update on crate_movements;
create policy sales_crates_update on crate_movements for update using (current_role_name() in ('admin','manager','accountant')) with check (current_role_name() in ('admin','manager','accountant'));

-- payments
drop policy if exists money_payments on payments;
drop policy if exists money_payments_read on payments;
create policy money_payments_read on payments for select using (current_role_name() in ('admin','accountant'));
drop policy if exists money_payments_insert on payments;
create policy money_payments_insert on payments for insert with check (current_role_name() in ('admin','accountant'));
drop policy if exists money_payments_update on payments;
create policy money_payments_update on payments for update using (current_role_name() in ('admin','accountant')) with check (current_role_name() in ('admin','accountant'));

-- payment_allocations
drop policy if exists money_allocations on payment_allocations;
drop policy if exists money_allocations_read on payment_allocations;
create policy money_allocations_read on payment_allocations for select using (current_role_name() in ('admin','accountant'));
drop policy if exists money_allocations_insert on payment_allocations;
create policy money_allocations_insert on payment_allocations for insert with check (current_role_name() in ('admin','accountant'));
drop policy if exists money_allocations_update on payment_allocations;
create policy money_allocations_update on payment_allocations for update using (current_role_name() in ('admin','accountant')) with check (current_role_name() in ('admin','accountant'));

-- statement_lines
drop policy if exists money_statements on statement_lines;
drop policy if exists money_statements_read on statement_lines;
create policy money_statements_read on statement_lines for select using (current_role_name() in ('admin','accountant'));
drop policy if exists money_statements_insert on statement_lines;
create policy money_statements_insert on statement_lines for insert with check (current_role_name() in ('admin','accountant'));
drop policy if exists money_statements_update on statement_lines;
create policy money_statements_update on statement_lines for update using (current_role_name() in ('admin','accountant')) with check (current_role_name() in ('admin','accountant'));

-- accounts
drop policy if exists money_accounts on accounts;
drop policy if exists money_accounts_read on accounts;
create policy money_accounts_read on accounts for select using (current_role_name() in ('admin','accountant'));
drop policy if exists money_accounts_insert on accounts;
create policy money_accounts_insert on accounts for insert with check (current_role_name() in ('admin','accountant'));
drop policy if exists money_accounts_update on accounts;
create policy money_accounts_update on accounts for update using (current_role_name() in ('admin','accountant')) with check (current_role_name() in ('admin','accountant'));

-- price_list
drop policy if exists money_prices on price_list;
drop policy if exists money_prices_read on price_list;
create policy money_prices_read on price_list for select using (current_role_name() in ('admin','accountant'));
drop policy if exists money_prices_insert on price_list;
create policy money_prices_insert on price_list for insert with check (current_role_name() in ('admin','accountant'));
drop policy if exists money_prices_update on price_list;
create policy money_prices_update on price_list for update using (current_role_name() in ('admin','accountant')) with check (current_role_name() in ('admin','accountant'));

-- expenses
drop policy if exists manage_expenses on expenses;
drop policy if exists manage_expenses_read on expenses;
create policy manage_expenses_read on expenses for select using (current_role_name() in ('admin','manager','accountant'));
drop policy if exists manage_expenses_insert on expenses;
create policy manage_expenses_insert on expenses for insert with check (current_role_name() in ('admin','manager','accountant'));
drop policy if exists manage_expenses_update on expenses;
create policy manage_expenses_update on expenses for update using (current_role_name() in ('admin','manager','accountant')) with check (current_role_name() in ('admin','manager','accountant'));

-- suppliers
drop policy if exists manage_suppliers on suppliers;
drop policy if exists manage_suppliers_read on suppliers;
create policy manage_suppliers_read on suppliers for select using (current_role_name() in ('admin','manager','accountant'));
drop policy if exists manage_suppliers_insert on suppliers;
create policy manage_suppliers_insert on suppliers for insert with check (current_role_name() in ('admin','manager','accountant'));
drop policy if exists manage_suppliers_update on suppliers;
create policy manage_suppliers_update on suppliers for update using (current_role_name() in ('admin','manager','accountant')) with check (current_role_name() in ('admin','manager','accountant'));

-- transfers (petty cash)
drop policy if exists manage_transfers on transfers;
drop policy if exists manage_transfers_read on transfers;
create policy manage_transfers_read on transfers for select using (current_role_name() in ('admin','manager','accountant'));
drop policy if exists manage_transfers_insert on transfers;
create policy manage_transfers_insert on transfers for insert with check (current_role_name() in ('admin','manager','accountant'));
drop policy if exists manage_transfers_update on transfers;
create policy manage_transfers_update on transfers for update using (current_role_name() in ('admin','manager','accountant')) with check (current_role_name() in ('admin','manager','accountant'));

-- ---------- 2. Stock and farm tables: split, and remove delete ----------

-- flocks
drop policy if exists manage_flocks on flocks;
drop policy if exists manage_flocks_read on flocks;
create policy manage_flocks_read on flocks for select using (current_role_name() in ('admin','manager'));
drop policy if exists manage_flocks_insert on flocks;
create policy manage_flocks_insert on flocks for insert with check (current_role_name() in ('admin','manager'));
drop policy if exists manage_flocks_update on flocks;
create policy manage_flocks_update on flocks for update using (current_role_name() in ('admin','manager')) with check (current_role_name() in ('admin','manager'));

-- medicines
drop policy if exists manage_medicines on medicines;
drop policy if exists manage_medicines_read on medicines;
create policy manage_medicines_read on medicines for select using (current_role_name() in ('admin','manager'));
drop policy if exists manage_medicines_insert on medicines;
create policy manage_medicines_insert on medicines for insert with check (current_role_name() in ('admin','manager'));
drop policy if exists manage_medicines_update on medicines;
create policy manage_medicines_update on medicines for update using (current_role_name() in ('admin','manager')) with check (current_role_name() in ('admin','manager'));

-- feed_purchases
drop policy if exists manage_feed_purchases on feed_purchases;
drop policy if exists manage_feed_purchases_read on feed_purchases;
create policy manage_feed_purchases_read on feed_purchases for select using (current_role_name() in ('admin','manager'));
drop policy if exists manage_feed_purchases_insert on feed_purchases;
create policy manage_feed_purchases_insert on feed_purchases for insert with check (current_role_name() in ('admin','manager'));
drop policy if exists manage_feed_purchases_update on feed_purchases;
create policy manage_feed_purchases_update on feed_purchases for update using (current_role_name() in ('admin','manager')) with check (current_role_name() in ('admin','manager'));

-- feed_counts
drop policy if exists manage_feed_counts on feed_counts;
drop policy if exists manage_feed_counts_read on feed_counts;
create policy manage_feed_counts_read on feed_counts for select using (current_role_name() in ('admin','manager'));
drop policy if exists manage_feed_counts_insert on feed_counts;
create policy manage_feed_counts_insert on feed_counts for insert with check (current_role_name() in ('admin','manager'));
drop policy if exists manage_feed_counts_update on feed_counts;
create policy manage_feed_counts_update on feed_counts for update using (current_role_name() in ('admin','manager')) with check (current_role_name() in ('admin','manager'));

-- vaccine_schedule
drop policy if exists manage_vaccine_schedule on vaccine_schedule;
drop policy if exists manage_vaccine_schedule_read on vaccine_schedule;
create policy manage_vaccine_schedule_read on vaccine_schedule for select using (current_role_name() in ('admin','manager'));
drop policy if exists manage_vaccine_schedule_insert on vaccine_schedule;
create policy manage_vaccine_schedule_insert on vaccine_schedule for insert with check (current_role_name() in ('admin','manager'));
drop policy if exists manage_vaccine_schedule_update on vaccine_schedule;
create policy manage_vaccine_schedule_update on vaccine_schedule for update using (current_role_name() in ('admin','manager')) with check (current_role_name() in ('admin','manager'));

-- handlers
drop policy if exists manage_handlers on handlers;
drop policy if exists manage_handlers_read on handlers;
create policy manage_handlers_read on handlers for select using (current_role_name() in ('admin','manager'));
drop policy if exists manage_handlers_insert on handlers;
create policy manage_handlers_insert on handlers for insert with check (current_role_name() in ('admin','manager'));
drop policy if exists manage_handlers_update on handlers;
create policy manage_handlers_update on handlers for update using (current_role_name() in ('admin','manager')) with check (current_role_name() in ('admin','manager'));

-- handler_assignments
drop policy if exists manage_assignments on handler_assignments;
drop policy if exists manage_assignments_read on handler_assignments;
create policy manage_assignments_read on handler_assignments for select using (current_role_name() in ('admin','manager'));
drop policy if exists manage_assignments_insert on handler_assignments;
create policy manage_assignments_insert on handler_assignments for insert with check (current_role_name() in ('admin','manager'));
drop policy if exists manage_assignments_update on handler_assignments;
create policy manage_assignments_update on handler_assignments for update using (current_role_name() in ('admin','manager')) with check (current_role_name() in ('admin','manager'));

-- Remove delete rights from the records that could be deleted before
drop policy if exists delete_ingredient_counts on ingredient_counts;
drop policy if exists delete_feed_waste on feed_waste;
drop policy if exists delete_broiler_weighings on broiler_weighings;
drop policy if exists delete_layer_weighings on layer_weighings;
drop policy if exists delete_egg_weighings on egg_weighings;
drop policy if exists delete_egg_stock_counts on egg_stock_counts;
drop policy if exists delete_egg_losses on egg_losses;

-- ---------- 5. Handlers: today and yesterday only ----------
-- Managers, directors and admin are not limited by date.
-- Handler logins are not yet linked to handler records, so the coop check is not in this file.

drop policy if exists enter_daily on daily_checks;
drop policy if exists enter_daily on daily_checks;
create policy enter_daily on daily_checks for insert with check (
  current_role_name() in ('admin','director','manager')
  or (current_role_name() = 'handler' and record_date between current_date - 1 and current_date));

drop policy if exists enter_mortality on mortality;
drop policy if exists enter_mortality on mortality;
create policy enter_mortality on mortality for insert with check (
  current_role_name() in ('admin','director','manager')
  or (current_role_name() = 'handler' and record_date between current_date - 1 and current_date));

drop policy if exists enter_doses on medicine_doses;
drop policy if exists enter_doses on medicine_doses;
create policy enter_doses on medicine_doses for insert with check (
  current_role_name() in ('admin','director','manager')
  or (current_role_name() = 'handler' and given_on between current_date - 1 and current_date));

-- ---------- 6. Mortality: one record per coop per day ----------
-- Stops if duplicates already exist, so they can be corrected first.
do $$
begin
  if exists (select 1 from mortality group by record_date, coop_id having count(*) > 1) then
    raise exception 'Duplicate mortality records exist for the same coop and day. Correct them first, then run this file again.';
  end if;
end $$;

create unique index if not exists mortality_one_per_coop_day on mortality (record_date, coop_id);

-- ---------- 7. Egg collections: only the administrator can change them ----------
drop policy if exists correct_eggs on egg_collections;
drop policy if exists correct_eggs_admin on egg_collections;
create policy correct_eggs_admin on egg_collections for update
  using (current_role_name() = 'admin') with check (current_role_name() = 'admin');

-- ---------- 8. Audit every table that was not audited ----------
drop trigger if exists audit_products on products;
create trigger audit_products after insert or update or delete on products
  for each row execute function write_audit();

drop trigger if exists audit_feed_batches on feed_batches;
create trigger audit_feed_batches after insert or update or delete on feed_batches
  for each row execute function write_audit();

drop trigger if exists audit_feed_batch_lines on feed_batch_lines;
create trigger audit_feed_batch_lines after insert or update or delete on feed_batch_lines
  for each row execute function write_audit();

drop trigger if exists audit_feed_recipes on feed_recipes;
create trigger audit_feed_recipes after insert or update or delete on feed_recipes
  for each row execute function write_audit();

drop trigger if exists audit_feed_recipe_lines on feed_recipe_lines;
create trigger audit_feed_recipe_lines after insert or update or delete on feed_recipe_lines
  for each row execute function write_audit();

drop trigger if exists audit_feed_ingredients on feed_ingredients;
create trigger audit_feed_ingredients after insert or update or delete on feed_ingredients
  for each row execute function write_audit();

drop trigger if exists audit_ingredient_purchases on ingredient_purchases;
create trigger audit_ingredient_purchases after insert or update or delete on ingredient_purchases
  for each row execute function write_audit();

drop trigger if exists audit_schema_log on schema_log;
create trigger audit_schema_log after insert or update or delete on schema_log
  for each row execute function write_audit();
