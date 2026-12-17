-- =====================================================================
-- Suppliers: contact details, and a record of every item bought from them
-- (date, description, quantity, unit price and total).
-- Purchases count as costs on the Money tab, in the same way as expenses.
-- Run in: Supabase dashboard -> SQL Editor, after phase3j_flock_plans.sql.
-- =====================================================================

-- 1. More supplier details
alter table suppliers add column if not exists contact_person text;
alter table suppliers add column if not exists address text;
alter table suppliers add column if not exists supplies text;   -- what they sell us, in words

-- 2. Items bought from a supplier, one row per item
create table if not exists supplier_purchases (
  id               uuid primary key default gen_random_uuid(),
  supplier_id      uuid not null references suppliers(id),
  purchased_on     date not null,
  category         text not null check (category in (
                     'Feed','Chicks','Medicine and vaccines','Labour','Fuel and transport',
                     'Utilities','Equipment and repairs','Packaging','Other')),
  cost_centre      text not null check (cost_centre in ('layer','broiler','shared')),
  item_description text not null,
  quantity         numeric(12,2) not null check (quantity > 0),
  unit             text not null,                           -- bag, crate, kg, litre, piece ...
  unit_price       numeric(12,2) not null check (unit_price >= 0),
  total_cost       numeric(12,2) generated always as (round(quantity * unit_price, 2)) stored,
  account_id       uuid references accounts(id),            -- paid from, if recorded
  reference        text,                                    -- invoice or receipt number
  notes            text,
  entered_by       uuid references profiles(id) default auth.uid(),
  entered_at       timestamptz not null default now()
);

alter table supplier_purchases enable row level security;

-- Read: finance roles. Write: admin, manager, accountant (same as expenses).
drop policy if exists read_supplier_purchases on supplier_purchases;
create policy read_supplier_purchases on supplier_purchases for select
  using (current_role_name() in ('admin','manager','accountant','director','auditor'));

drop policy if exists manage_supplier_purchases on supplier_purchases;
create policy manage_supplier_purchases on supplier_purchases for all
  using (current_role_name() in ('admin','manager','accountant'))
  with check (current_role_name() in ('admin','manager','accountant'));

-- 3. Audit history
drop trigger if exists audit_supplier_purchases on supplier_purchases;
create trigger audit_supplier_purchases
  after insert or update or delete on supplier_purchases
  for each row execute function write_audit();

-- 4. Account balances: a purchase paid from an account reduces that account.
-- Same columns as before (phase3b), with supplier purchases added to the payments out.
create or replace view v_account_balance with (security_invoker = true) as
select a.id as account_id, a.name, a.kind,
  a.opening_balance
    + coalesce(p.received, 0)
    - coalesce(e.paid, 0)
    - coalesce(sp.paid, 0)
    + coalesce(ti.moved_in, 0)
    - coalesce(tout.moved_out, 0) as balance
from accounts a
left join (select account_id, sum(amount) as received from payments group by account_id) p
  on p.account_id = a.id
left join (select account_id, sum(amount) as paid from expenses where account_id is not null group by account_id) e
  on e.account_id = a.id
left join (select account_id, sum(total_cost) as paid from supplier_purchases where account_id is not null group by account_id) sp
  on sp.account_id = a.id
left join (select to_account_id as account_id, sum(amount) as moved_in from transfers group by to_account_id) ti
  on ti.account_id = a.id
left join (select from_account_id as account_id, sum(amount) as moved_out from transfers group by from_account_id) tout
  on tout.account_id = a.id;
