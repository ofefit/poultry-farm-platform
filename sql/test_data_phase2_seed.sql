-- =====================================================================
-- PHASE 2 TEST DATA: one fictional customer with every scenario.
-- FICTIONAL TEST DATA. Safe to delete. Every row is named TEST or
-- starts with TEST-, so it is easy to spot in the app.
--
-- Run in: Supabase dashboard -> SQL Editor, after phase2_sales_receivables.sql.
-- Safe to re-run: it removes the previous TEST rows first.
-- Dates are relative to today, so the ageing buckets stay correct.
--
-- Customer:  TEST - Fictional Agro Mart
-- Accounts:  TEST - MTN MoMo, TEST - Telecel Cash, TEST - AT Money
--
-- WHAT TO CHECK IN THE APP (expected figures, as of the day it was run):
--   Invoices  INV-0001 paid in full
--             INV-0002 part paid, balance 1,250.00
--             INV-0003 paid, with 100.00 held as credit
--             INV-0004 void, not counted anywhere
--             INV-0005 current, 1,500.00
--             INV-0006 1-30 days late, balance 550.00
--             INV-0007 31-60 days late, balance 675.00
--             INV-0008 61-90 days late, balance 1,000.00
--             INV-0009 over 90 days late, balance 450.00
--             INV-0010 current, 600.00, 8 crates still out
--   Receivables: total open balances 6,025.00; customer owes 5,925.00
--                (the 100.00 credit is netted off).
--   Accounts:  Unmatched statement lines to expect:
--              TEST-MP-0005 (MTN, 300.00, 4 days from its payment)
--              TEST-TC-0004 (Telecel, 425.50, payment was 425.00)
--              TEST-AT-0001 (AT Money, 180.00, unknown payer)
--              TEST-MP-0010 (MTN, -150.00 withdrawal, not a payment)
--   The 250.00 MTN line TEST-MP-0009 could match either of two 250.00
--              payments. The app picks the first one it finds, so review it.
-- =====================================================================

begin;

-- ---------- 1. Remove the previous TEST rows (children first) ----------
delete from statement_lines
  where account_id in (select id from accounts where name like 'TEST - %');
delete from payment_allocations
  where payment_id in (select id from payments
    where customer_id in (select id from customers where name like 'TEST - %'));
delete from payments
  where customer_id in (select id from customers where name like 'TEST - %');
delete from crate_movements
  where customer_id in (select id from customers where name like 'TEST - %');
delete from invoice_lines
  where invoice_id in (select id from invoices
    where customer_id in (select id from customers where name like 'TEST - %'));
delete from invoices
  where customer_id in (select id from customers where name like 'TEST - %');
delete from customers where name like 'TEST - %';
delete from accounts  where name like 'TEST - %';

-- ---------- 2. Customer and accounts ----------
insert into customers (name, phone, address, customer_type, credit_limit)
values ('TEST - Fictional Agro Mart', 'TEST-024-000-0001',
        'FICTIONAL TEST DATA. Safe to delete.', 'Retailer', 5000);

insert into accounts (name, kind, opening_balance, opening_date) values
  ('TEST - MTN MoMo',     'momo', 0, current_date - 90),
  ('TEST - Telecel Cash', 'momo', 0, current_date - 90),
  ('TEST - AT Money',     'momo', 0, current_date - 90);

-- ---------- 3. Invoices (one line each: 25.00 per egg crate) ----------
-- Every invoice has one line: quantity x 25.00, so the totals are whole numbers.
with c as (select id from customers where name = 'TEST - Fictional Agro Mart'),
     p as (select id from products where name = 'Eggs (crate of 30)'),
     inv(ref, inv_date, due_date, qty, status, note) as (values
       ('TEST-INV-0001', current_date - 40, current_date - 26,  48, 'open', 'Scenario: paid in full'),
       ('TEST-INV-0002', current_date - 30, current_date - 16,  80, 'open', 'Scenario: part paid, 1-30 days late'),
       ('TEST-INV-0003', current_date - 35, current_date - 21,  36, 'open', 'Scenario: overpaid by 100.00, held as credit'),
       ('TEST-INV-0004', current_date - 50, current_date - 36,  26, 'void', 'Scenario: voided, kept on record, never counted'),
       ('TEST-INV-0005', current_date - 2,  current_date + 12,  60, 'open', 'Scenario: current, not yet due'),
       ('TEST-INV-0006', current_date - 45, current_date - 15,  32, 'open', 'Scenario: 1-30 days late'),
       ('TEST-INV-0007', current_date - 60, current_date - 45,  44, 'open', 'Scenario: 31-60 days late'),
       ('TEST-INV-0008', current_date - 90, current_date - 75,  52, 'open', 'Scenario: 61-90 days late'),
       ('TEST-INV-0009', current_date - 135, current_date - 120, 28, 'open', 'Scenario: over 90 days late'),
       ('TEST-INV-0010', current_date - 12, current_date + 2,   24, 'open', 'Scenario: crates still out (20 out, 12 back)'))
insert into invoices (invoice_no, customer_id, invoice_date, due_date, status, notes)
select inv.ref, c.id, inv.inv_date, inv.due_date, inv.status,
       'FICTIONAL TEST DATA. ' || inv.note
from inv, c;

insert into invoice_lines (invoice_id, product_id, quantity, unit_price)
select i.id, p.id, x.qty, 25.00
from (values
  ('TEST-INV-0001', 48), ('TEST-INV-0002', 80), ('TEST-INV-0003', 36),
  ('TEST-INV-0004', 26), ('TEST-INV-0005', 60), ('TEST-INV-0006', 32),
  ('TEST-INV-0007', 44), ('TEST-INV-0008', 52), ('TEST-INV-0009', 28),
  ('TEST-INV-0010', 24)) as x(ref, qty)
join invoices i on i.invoice_no = x.ref
cross join (select id from products where name = 'Eggs (crate of 30)') p;

-- ---------- 4. Payments and their allocations ----------
-- Each payment uses the same account as its wallet. Allocations follow the
-- app's rule (oldest invoice first). The 100.00 left over from INV-0003
-- stays as customer credit.
with c as (select id from customers where name = 'TEST - Fictional Agro Mart')
insert into payments (customer_id, payment_date, amount, method, account_id, reference, notes)
select c.id, x.pay_date, x.amount, x.method, a.id, x.ref, 'FICTIONAL TEST DATA. ' || x.note
from c, (values
  (current_date - 25, 1200.00, 'MTN MoMo',     'TEST - MTN MoMo',     'TEST-MP-0001', 'Pays INV-0001 in full'),
  (current_date - 20,  750.00, 'Telecel Cash', 'TEST - Telecel Cash', 'TEST-TC-0001', 'Part payment on INV-0002'),
  (current_date - 10, 1000.00, 'Telecel Cash', 'TEST - Telecel Cash', 'TEST-TC-0002', 'Overpays INV-0003 by 100.00'),
  (current_date - 8,   300.00, 'MTN MoMo',     'TEST - MTN MoMo',     'TEST-MP-0002', 'Shows as unmatched on statement (4 days later)'),
  (current_date - 6,   425.00, 'Telecel Cash', 'TEST - Telecel Cash', 'TEST-TC-0003', 'Statement shows 425.50, so it stays unmatched'),
  (current_date - 3,   250.00, 'MTN MoMo',     'TEST - MTN MoMo',     'TEST-MP-0003', 'One of two same-amount payments'),
  (current_date - 1,   250.00, 'MTN MoMo',     'TEST - MTN MoMo',     'TEST-MP-0004', 'The other same-amount payment')
) as x(pay_date, amount, method, acct, ref, note)
join accounts a on a.name = x.acct;

-- Allocations by invoice (payment reference -> invoice number)
insert into payment_allocations (payment_id, invoice_id, amount)
select p.id, i.id, x.amount
from (values
  ('TEST-MP-0001', 'TEST-INV-0001', 1200.00),
  ('TEST-TC-0001', 'TEST-INV-0002',  750.00),
  ('TEST-TC-0002', 'TEST-INV-0003',  900.00),
  ('TEST-MP-0002', 'TEST-INV-0008',  300.00),
  ('TEST-TC-0003', 'TEST-INV-0007',  425.00),
  ('TEST-MP-0003', 'TEST-INV-0006',  250.00),
  ('TEST-MP-0004', 'TEST-INV-0009',  250.00)
) as x(ref, inv, amount)
join payments p on p.reference = x.ref
join invoices i on i.invoice_no = x.inv;

-- ---------- 5. Crate movements ----------
insert into crate_movements (customer_id, movement_date, crates_out, crates_in, invoice_id, notes)
select c.id, x.mdate, x.out_n, x.in_n, i.id, 'FICTIONAL TEST DATA. ' || x.note
from (select id from customers where name = 'TEST - Fictional Agro Mart') c,
  (values
    (current_date - 12, 20, 0, 'TEST-INV-0010', 'Crates out with TEST-INV-0010'),
    (current_date - 3,   0, 12, null,           'Crates returned, 8 still out')
  ) as x(mdate, out_n, in_n, inv, note)
left join invoices i on i.invoice_no = x.inv;

-- ---------- 6. Bank and mobile money statement lines ----------
-- Money in is positive, money out is negative.
-- Matched lines use the same reference as their payment, so they link
-- cleanly. The others are there to test the unmatched lists.
insert into statement_lines (account_id, txn_date, reference, description, amount)
select a.id, x.tdate, x.ref, x.descr, x.amount
from (values
  ('TEST - MTN MoMo',     current_date - 25, 'TEST-MP-0001', 'Transfer from TEST - Fictional Agro Mart',   1200.00),
  ('TEST - MTN MoMo',     current_date - 4,  'TEST-MP-0005', 'Transfer from TEST - Fictional Agro Mart',    300.00),
  ('TEST - MTN MoMo',     current_date - 2,  'TEST-MP-0009', 'Transfer from TEST - Fictional Agro Mart',    250.00),
  ('TEST - MTN MoMo',     current_date - 4,  'TEST-MP-0010', 'Withdrawal fee, not a customer payment',     -150.00),
  ('TEST - Telecel Cash', current_date - 18, 'TEST-TC-0001', 'Transfer from TEST - Fictional Agro Mart',    750.00),
  ('TEST - Telecel Cash', current_date - 10, 'TEST-TC-0002', 'Transfer from TEST - Fictional Agro Mart',   1000.00),
  ('TEST - Telecel Cash', current_date - 6,  'TEST-TC-0004', 'Transfer from TEST - Fictional Agro Mart',    425.50),
  ('TEST - AT Money',     current_date - 5,  'TEST-AT-0001', 'Incoming from unknown payer, TEST data',       180.00)
) as x(acct, tdate, ref, descr, amount)
join accounts a on a.name = x.acct;

commit;
