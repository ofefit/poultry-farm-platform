-- =====================================================================
-- Money, first slice: suppliers, expenses (paid from cash, bank, MoMo or
-- petty cash), and the cost of feed bought. Each cost is tagged to a cost
-- centre: layers, broilers, or shared (split by birds on the farm).
-- Run in: Supabase dashboard -> SQL Editor, after phase1g_vaccine_schedule.sql.
-- =====================================================================

-- 1. Suppliers
create table if not exists suppliers (
  id          uuid primary key default gen_random_uuid(),
  name        text not null unique,
  phone       text,
  notes       text,
  active      boolean not null default true,
  entered_by  uuid references profiles(id) default auth.uid(),
  entered_at  timestamptz not null default now()
);

-- 2. Expenses
create table if not exists expenses (
  id            uuid primary key default gen_random_uuid(),
  expense_date  date not null,
  category      text not null check (category in (
                  'Feed','Chicks','Medicine and vaccines','Labour','Fuel and transport',
                  'Utilities','Equipment and repairs','Packaging','Other')),
  cost_centre   text not null check (cost_centre in ('layer','broiler','shared')),
  description   text not null,
  amount        numeric(12,2) not null check (amount > 0),
  supplier_id   uuid references suppliers(id),
  account_id    uuid references accounts(id),        -- paid from (cash, bank, MoMo or petty cash)
  reference     text,                                -- receipt or MoMo reference
  entered_by    uuid references profiles(id) default auth.uid(),
  entered_at    timestamptz not null default now()
);

-- 3. Cost of feed bought (optional, so older purchases still work)
alter table feed_purchases add column if not exists total_cost numeric(12,2) check (total_cost >= 0);

-- 4. Security. Read: finance roles. Write: admin, manager, accountant.
alter table suppliers enable row level security;
alter table expenses  enable row level security;

create policy read_suppliers on suppliers for select
  using (current_role_name() in ('admin','manager','accountant','director','auditor'));
create policy manage_suppliers on suppliers for all
  using (current_role_name() in ('admin','manager','accountant'))
  with check (current_role_name() in ('admin','manager','accountant'));

create policy read_expenses on expenses for select
  using (current_role_name() in ('admin','manager','accountant','director','auditor'));
create policy manage_expenses on expenses for all
  using (current_role_name() in ('admin','manager','accountant'))
  with check (current_role_name() in ('admin','manager','accountant'));

-- 5. Audit history (same as the other tables)
drop trigger if exists audit_suppliers on suppliers;
create trigger audit_suppliers
  after insert or update or delete on suppliers
  for each row execute function write_audit();

drop trigger if exists audit_expenses on expenses;
create trigger audit_expenses
  after insert or update or delete on expenses
  for each row execute function write_audit();
