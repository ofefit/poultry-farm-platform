-- =====================================================================
-- Phase 2: customers, prices, invoices, crates, payments, accounts,
-- receivables and mobile money reconciliation.
-- Run once in: Supabase dashboard -> SQL Editor, AFTER phase1c_audit_history.sql.
-- All changes are logged in the change history automatically.
-- =====================================================================

create sequence invoice_seq start 1;

-- ---------- Customers and products ----------
create table customers (
  id           uuid primary key default gen_random_uuid(),
  name         text not null,
  phone        text,
  address      text,
  customer_type text not null default 'Other' check (customer_type in
    ('Retailer','Market trader','Bakery','Hotel or restaurant','Individual','Other')),
  credit_limit numeric(12,2) check (credit_limit is null or credit_limit >= 0),
  active       boolean not null default true,
  created_at   timestamptz not null default now()
);

create table products (
  id     uuid primary key default gen_random_uuid(),
  name   text not null unique,
  unit   text not null,     -- crate, egg, bird, kg, bag
  kind   text not null check (kind in ('egg','broiler','spent_hen','other')),
  active boolean not null default true
);

insert into products (name, unit, kind) values
  ('Eggs (crate of 30)',       'crate', 'egg'),
  ('Loose eggs',               'egg',   'egg'),
  ('Live broiler',             'bird',  'broiler'),
  ('Dressed broiler',          'kg',    'broiler'),
  ('Spent hen (culled layer)', 'bird',  'spent_hen'),
  ('Manure',                   'bag',   'other');

-- Prices are entered in the app. Nothing is pre-filled, so no guessed prices are used.
create table price_list (
  id             uuid primary key default gen_random_uuid(),
  product_id     uuid not null references products(id),
  customer_type  text check (customer_type is null or customer_type in
    ('Retailer','Market trader','Bakery','Hotel or restaurant','Individual','Other')),  -- null = all customers
  unit_price     numeric(12,2) not null check (unit_price >= 0),
  effective_from date not null default current_date,
  created_by     uuid default auth.uid()
);

-- ---------- Invoices ----------
create table invoices (
  id          uuid primary key default gen_random_uuid(),
  invoice_no  text not null unique default ('INV-' || lpad(nextval('invoice_seq')::text, 6, '0')),
  customer_id uuid not null references customers(id),
  invoice_date date not null default current_date,
  due_date    date not null,
  status      text not null default 'open' check (status in ('open','void')),
  notes       text,
  created_by  uuid default auth.uid(),
  created_at  timestamptz not null default now()
);

create table invoice_lines (
  id          uuid primary key default gen_random_uuid(),
  invoice_id  uuid not null references invoices(id),
  product_id  uuid not null references products(id),
  quantity    numeric(12,2) not null check (quantity > 0),
  unit_price  numeric(12,2) not null check (unit_price >= 0),
  line_total  numeric(14,2) generated always as (round(quantity * unit_price, 2)) stored
);

-- Crates delivered out and returned in. Balance per customer = out minus in.
create table crate_movements (
  id            uuid primary key default gen_random_uuid(),
  customer_id   uuid not null references customers(id),
  movement_date date not null default current_date,
  crates_out    integer not null default 0 check (crates_out >= 0),
  crates_in     integer not null default 0 check (crates_in >= 0),
  invoice_id    uuid references invoices(id),
  notes         text,
  created_by    uuid default auth.uid(),
  created_at    timestamptz not null default now()
);

-- ---------- Accounts and payments ----------
create table accounts (
  id              uuid primary key default gen_random_uuid(),
  name            text not null unique,
  kind            text not null check (kind in ('cash','bank','momo','petty_cash')),
  opening_balance numeric(14,2) not null default 0,
  opening_date    date not null default current_date,
  active          boolean not null default true
);

create table payments (
  id            uuid primary key default gen_random_uuid(),
  customer_id   uuid not null references customers(id),
  payment_date  date not null default current_date,
  amount        numeric(14,2) not null check (amount > 0),
  method        text not null check (method in
    ('Cash','MTN MoMo','Telecel Cash','AT Money','Bank transfer','Cheque')),
  account_id    uuid not null references accounts(id),
  reference     text,
  notes         text,
  created_by    uuid default auth.uid(),
  created_at    timestamptz not null default now()
);

create table payment_allocations (
  id         uuid primary key default gen_random_uuid(),
  payment_id uuid not null references payments(id),
  invoice_id uuid not null references invoices(id),
  amount     numeric(14,2) not null check (amount > 0)
);

-- Lines from a bank or mobile money statement, imported from CSV.
create table statement_lines (
  id                 uuid primary key default gen_random_uuid(),
  account_id         uuid not null references accounts(id),
  txn_date           date not null,
  description        text,
  reference          text,
  amount             numeric(14,2) not null,   -- positive = money in
  matched_payment_id uuid unique references payments(id),
  imported_at        timestamptz not null default now()
);

-- Checks that stop an allocation going over the invoice balance or the payment amount.
create or replace function check_allocation()
returns trigger language plpgsql security definer set search_path = public
as $$
declare
  inv_status text;
  bal numeric;
  pay_amount numeric;
  already numeric;
begin
  select status into inv_status from invoices where id = new.invoice_id;
  if inv_status is null then raise exception 'Invoice not found.'; end if;
  if inv_status = 'void' then raise exception 'This invoice has been voided.'; end if;

  select balance into bal from v_invoice_balance where invoice_id = new.invoice_id;
  if new.amount > bal then
    raise exception 'The payment is more than the invoice balance (%).', bal;
  end if;

  select amount into pay_amount from payments where id = new.payment_id;
  select coalesce(sum(amount), 0) into already from payment_allocations where payment_id = new.payment_id;
  if already + new.amount > pay_amount then
    raise exception 'The allocations are more than the payment amount.';
  end if;
  return new;
end
$$;

create trigger payment_allocations_check
  before insert on payment_allocations
  for each row execute function check_allocation();

-- ---------- Views used by the app (they respect the caller's access rules) ----------
create view v_invoice_balance with (security_invoker = true) as
select i.id as invoice_id, i.invoice_no, i.customer_id, i.invoice_date, i.due_date, i.status,
  coalesce(l.total, 0) as total,
  coalesce(a.paid, 0)  as paid,
  coalesce(l.total, 0) - coalesce(a.paid, 0) as balance
from invoices i
left join (select invoice_id, sum(line_total) as total from invoice_lines group by invoice_id) l
  on l.invoice_id = i.id
left join (select invoice_id, sum(amount) as paid from payment_allocations group by invoice_id) a
  on a.invoice_id = i.id;

-- What each customer owes: open invoices minus all payments received from them.
-- A negative figure means the customer has paid in advance.
create view v_customer_balance with (security_invoker = true) as
select c.id as customer_id, c.name,
  coalesce(inv.total, 0) - coalesce(pay.paid, 0) as owed
from customers c
left join (select i.customer_id, sum(l.line_total) as total
           from invoices i join invoice_lines l on l.invoice_id = i.id
           where i.status = 'open' group by i.customer_id) inv on inv.customer_id = c.id
left join (select customer_id, sum(amount) as paid from payments group by customer_id) pay
  on pay.customer_id = c.id;

create view v_crate_balance with (security_invoker = true) as
select customer_id, sum(crates_out) - sum(crates_in) as crates_owed
from crate_movements group by customer_id;

create view v_account_balance with (security_invoker = true) as
select a.id as account_id, a.name, a.kind,
  a.opening_balance + coalesce(p.received, 0) as balance
from accounts a
left join (select account_id, sum(amount) as received from payments group by account_id) p
  on p.account_id = a.id;

-- ---------- Row level security ----------
alter table customers           enable row level security;
alter table products            enable row level security;
alter table price_list          enable row level security;
alter table invoices            enable row level security;
alter table invoice_lines       enable row level security;
alter table crate_movements     enable row level security;
alter table accounts            enable row level security;
alter table payments            enable row level security;
alter table payment_allocations enable row level security;
alter table statement_lines     enable row level security;

-- Finance reading: admin, manager, director, accountant, auditor.
create policy read_customers     on customers           for select using (current_role_name() in ('admin','manager','director','accountant','auditor'));
create policy read_products      on products            for select using (current_role_name() in ('admin','manager','director','accountant','auditor'));
create policy read_prices        on price_list          for select using (current_role_name() in ('admin','manager','director','accountant','auditor'));
create policy read_invoices      on invoices            for select using (current_role_name() in ('admin','manager','director','accountant','auditor'));
create policy read_invoice_lines on invoice_lines       for select using (current_role_name() in ('admin','manager','director','accountant','auditor'));
create policy read_crates        on crate_movements     for select using (current_role_name() in ('admin','manager','director','accountant','auditor'));
create policy read_accounts      on accounts            for select using (current_role_name() in ('admin','manager','director','accountant','auditor'));
create policy read_payments      on payments            for select using (current_role_name() in ('admin','manager','director','accountant','auditor'));
create policy read_allocations   on payment_allocations for select using (current_role_name() in ('admin','manager','director','accountant','auditor'));
create policy read_statements    on statement_lines     for select using (current_role_name() in ('admin','manager','director','accountant','auditor'));

-- Sales side (customers, invoices, crates): admin, manager, accountant.
create policy sales_customers on customers for all
  using (current_role_name() in ('admin','manager','accountant'))
  with check (current_role_name() in ('admin','manager','accountant'));
create policy sales_invoices on invoices for all
  using (current_role_name() in ('admin','manager','accountant'))
  with check (current_role_name() in ('admin','manager','accountant'));
create policy sales_lines on invoice_lines for all
  using (current_role_name() in ('admin','manager','accountant'))
  with check (current_role_name() in ('admin','manager','accountant'));
create policy sales_crates on crate_movements for all
  using (current_role_name() in ('admin','manager','accountant'))
  with check (current_role_name() in ('admin','manager','accountant'));

-- Money side (payments, accounts, prices, statements): admin and accountant only.
create policy money_prices on price_list for all
  using (current_role_name() in ('admin','accountant'))
  with check (current_role_name() in ('admin','accountant'));
create policy money_accounts on accounts for all
  using (current_role_name() in ('admin','accountant'))
  with check (current_role_name() in ('admin','accountant'));
create policy money_payments on payments for all
  using (current_role_name() in ('admin','accountant'))
  with check (current_role_name() in ('admin','accountant'));
create policy money_allocations on payment_allocations for all
  using (current_role_name() in ('admin','accountant'))
  with check (current_role_name() in ('admin','accountant'));
create policy money_statements on statement_lines for all
  using (current_role_name() in ('admin','accountant'))
  with check (current_role_name() in ('admin','accountant'));

-- Products list is maintained by the database only (no app writes).
-- No delete policies exist, so records cannot be deleted through the app.

-- ---------- Change history for the new tables ----------
create trigger audit_customers           after insert or update or delete on customers           for each row execute function write_audit();
create trigger audit_invoices            after insert or update or delete on invoices            for each row execute function write_audit();
create trigger audit_invoice_lines       after insert or update or delete on invoice_lines       for each row execute function write_audit();
create trigger audit_crate_movements     after insert or update or delete on crate_movements     for each row execute function write_audit();
create trigger audit_accounts            after insert or update or delete on accounts            for each row execute function write_audit();
create trigger audit_payments            after insert or update or delete on payments            for each row execute function write_audit();
create trigger audit_payment_allocations after insert or update or delete on payment_allocations for each row execute function write_audit();
create trigger audit_statement_lines     after insert or update or delete on statement_lines     for each row execute function write_audit();
create trigger audit_price_list          after insert or update or delete on price_list          for each row execute function write_audit();
