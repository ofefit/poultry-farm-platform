-- =====================================================================
-- Supplier credit: purchases on credit, due dates, how each purchase was paid,
-- and payments to suppliers that settle specific purchases.
-- Account balances: a purchase paid now reduces its account on the purchase date;
-- a payment to a supplier reduces its account on the payment date.
-- Run in: Supabase dashboard -> SQL Editor, after phase3k_suppliers.sql.
-- =====================================================================

-- 1. How each purchase is paid
alter table supplier_purchases add column if not exists payment_terms text not null default 'Paid now'
  check (payment_terms in ('Paid now','On credit'));
alter table supplier_purchases add column if not exists due_date date;
alter table supplier_purchases add column if not exists payment_method text
  check (payment_method in ('Cash','MoMo','Bank transfer','Cheque','Card','Other'));

-- A credit purchase must have a due date.
alter table supplier_purchases drop constraint if exists supplier_credit_needs_due_date;
alter table supplier_purchases add constraint supplier_credit_needs_due_date
  check (payment_terms = 'Paid now' or due_date is not null);

-- 2. Payments made to suppliers
create table if not exists supplier_payments (
  id              uuid primary key default gen_random_uuid(),
  supplier_id     uuid not null references suppliers(id),
  paid_on         date not null,
  amount          numeric(12,2) not null check (amount > 0),
  payment_method  text not null check (payment_method in ('Cash','MoMo','Bank transfer','Cheque','Card','Other')),
  account_id      uuid not null references accounts(id),     -- the cash box, bank or MoMo wallet it came from
  reference       text,                                       -- cheque number, MoMo or bank reference
  notes           text,
  entered_by      uuid references profiles(id) default auth.uid(),
  entered_at      timestamptz not null default now()
);

-- 3. Which purchases a payment settles, and how much of each
create table if not exists supplier_payment_allocations (
  id                  uuid primary key default gen_random_uuid(),
  supplier_payment_id uuid not null references supplier_payments(id) on delete cascade,
  purchase_id         uuid not null references supplier_purchases(id),
  amount              numeric(12,2) not null check (amount > 0),
  unique (supplier_payment_id, purchase_id)
);

-- Stop an allocation going over the purchase's cost or the payment's amount.
create or replace function check_supplier_allocation()
returns trigger
language plpgsql
set search_path = public
as $fn$
declare
  cost numeric(12,2);
  paid_before numeric(12,2);
  pay_amount numeric(12,2);
  used_on_payment numeric(12,2);
begin
  select total_cost into cost from supplier_purchases
  where id = new.purchase_id and payment_terms = 'On credit';
  if cost is null then
    raise exception 'Only purchases on credit can be settled by a supplier payment.';
  end if;
  select coalesce(sum(a.amount), 0) into paid_before
  from supplier_payment_allocations a
  where a.purchase_id = new.purchase_id and a.id <> new.id;
  if paid_before + new.amount > cost then
    raise exception 'More is paid on this purchase than it costs (cost %, already paid %).', cost, paid_before;
  end if;

  select amount into pay_amount from supplier_payments where id = new.supplier_payment_id;
  select coalesce(sum(a.amount), 0) into used_on_payment
  from supplier_payment_allocations a
  where a.supplier_payment_id = new.supplier_payment_id and a.id <> new.id;
  if used_on_payment + new.amount > pay_amount then
    raise exception 'The payment is %, but it is being spread over more than that.', pay_amount;
  end if;
  return new;
end;
$fn$;

drop trigger if exists check_supplier_allocation on supplier_payment_allocations;
create trigger check_supplier_allocation
  before insert or update on supplier_payment_allocations
  for each row execute function check_supplier_allocation();

-- 4. Record a payment and its allocations in one step.
-- p_allocations is a list such as [{"purchase_id": "...", "amount": 120.00}].
create or replace function record_supplier_payment(
  p_supplier_id uuid, p_paid_on date, p_payment_method text, p_account_id uuid,
  p_reference text, p_notes text, p_allocations jsonb)
returns uuid
language plpgsql
set search_path = public
as $fn$
declare
  new_id uuid;
  total numeric(12,2) := 0;
  item jsonb;
begin
  if jsonb_array_length(coalesce(p_allocations, '[]'::jsonb)) = 0 then
    raise exception 'Choose at least one purchase to pay.';
  end if;
  for item in select * from jsonb_array_elements(p_allocations) loop
    total := total + (item->>'amount')::numeric;
  end loop;
  if total <= 0 then
    raise exception 'Enter an amount to pay.';
  end if;

  insert into supplier_payments (supplier_id, paid_on, amount, payment_method, account_id, reference, notes)
  values (p_supplier_id, p_paid_on, total, p_payment_method, p_account_id, nullif(p_reference, ''), nullif(p_notes, ''))
  returning id into new_id;

  insert into supplier_payment_allocations (supplier_payment_id, purchase_id, amount)
  select new_id, (x->>'purchase_id')::uuid, (x->>'amount')::numeric
  from jsonb_array_elements(p_allocations) x
  where (x->>'amount')::numeric > 0;

  return new_id;
end;
$fn$;

-- 5. Security. Read: finance roles. Write: admin, manager, accountant.
alter table supplier_payments enable row level security;
alter table supplier_payment_allocations enable row level security;

drop policy if exists read_supplier_payments on supplier_payments;
create policy read_supplier_payments on supplier_payments for select
  using (current_role_name() in ('admin','manager','accountant','director','auditor'));
drop policy if exists manage_supplier_payments on supplier_payments;
create policy manage_supplier_payments on supplier_payments for all
  using (current_role_name() in ('admin','manager','accountant'))
  with check (current_role_name() in ('admin','manager','accountant'));

drop policy if exists read_supplier_payment_allocations on supplier_payment_allocations;
create policy read_supplier_payment_allocations on supplier_payment_allocations for select
  using (current_role_name() in ('admin','manager','accountant','director','auditor'));
drop policy if exists manage_supplier_payment_allocations on supplier_payment_allocations;
create policy manage_supplier_payment_allocations on supplier_payment_allocations for all
  using (current_role_name() in ('admin','manager','accountant'))
  with check (current_role_name() in ('admin','manager','accountant'));

-- 6. Audit history
drop trigger if exists audit_supplier_payments on supplier_payments;
create trigger audit_supplier_payments
  after insert or update or delete on supplier_payments
  for each row execute function write_audit();

drop trigger if exists audit_supplier_payment_allocations on supplier_payment_allocations;
create trigger audit_supplier_payment_allocations
  after insert or update or delete on supplier_payment_allocations
  for each row execute function write_audit();

-- 7. What is owed on each credit purchase
create or replace view v_supplier_outstanding with (security_invoker = true) as
select p.id as purchase_id, p.supplier_id, s.name as supplier_name, p.purchased_on, p.due_date,
  p.item_description, p.reference, p.total_cost,
  coalesce(a.paid, 0) as paid,
  p.total_cost - coalesce(a.paid, 0) as outstanding,
  case
    when p.total_cost - coalesce(a.paid, 0) <= 0 then 'Paid'
    when p.due_date < current_date then 'Overdue'
    when coalesce(a.paid, 0) > 0 then 'Part paid'
    else 'Open'
  end as status
from supplier_purchases p
join suppliers s on s.id = p.supplier_id
left join (select purchase_id, sum(amount) as paid from supplier_payment_allocations group by purchase_id) a
  on a.purchase_id = p.id
where p.payment_terms = 'On credit';

-- 8. Account balances: paid-now purchases on the purchase date, and supplier payments on the payment date.
create or replace view v_account_balance with (security_invoker = true) as
select a.id as account_id, a.name, a.kind,
  a.opening_balance
    + coalesce(p.received, 0)
    - coalesce(e.paid, 0)
    - coalesce(sp.paid, 0)
    - coalesce(spp.paid, 0)
    + coalesce(ti.moved_in, 0)
    - coalesce(tout.moved_out, 0) as balance
from accounts a
left join (select account_id, sum(amount) as received from payments group by account_id) p
  on p.account_id = a.id
left join (select account_id, sum(amount) as paid from expenses where account_id is not null group by account_id) e
  on e.account_id = a.id
left join (select account_id, sum(total_cost) as paid from supplier_purchases
           where account_id is not null and payment_terms = 'Paid now' group by account_id) sp
  on sp.account_id = a.id
left join (select account_id, sum(amount) as paid from supplier_payments group by account_id) spp
  on spp.account_id = a.id
left join (select to_account_id as account_id, sum(amount) as moved_in from transfers group by to_account_id) ti
  on ti.account_id = a.id
left join (select from_account_id as account_id, sum(amount) as moved_out from transfers group by from_account_id) tout
  on tout.account_id = a.id;
