-- =====================================================================
-- Petty cash and account balances.
-- 1. Transfers between accounts (for example bank to petty cash top-ups).
-- 2. Account balances now include expenses paid from the account and
--    transfers in and out. Balance = opening + payments received
--    - expenses paid + transfers in - transfers out.
-- Run in: Supabase dashboard -> SQL Editor, after phase3a_money.sql.
-- =====================================================================

-- 1. Transfers
create table if not exists transfers (
  id               uuid primary key default gen_random_uuid(),
  transfer_date    date not null,
  from_account_id  uuid not null references accounts(id),
  to_account_id    uuid not null references accounts(id),
  amount           numeric(12,2) not null check (amount > 0),
  notes            text,
  entered_by       uuid references profiles(id) default auth.uid(),
  entered_at       timestamptz not null default now(),
  check (from_account_id <> to_account_id)
);

alter table transfers enable row level security;

create policy read_transfers on transfers for select
  using (current_role_name() in ('admin','manager','accountant','director','auditor'));
create policy manage_transfers on transfers for all
  using (current_role_name() in ('admin','manager','accountant'))
  with check (current_role_name() in ('admin','manager','accountant'));

drop trigger if exists audit_transfers on transfers;
create trigger audit_transfers
  after insert or update or delete on transfers
  for each row execute function write_audit();

-- 2. Balances include expenses and transfers
create or replace view v_account_balance with (security_invoker = true) as
select a.id as account_id, a.name, a.kind,
  a.opening_balance
    + coalesce(p.received, 0)
    - coalesce(e.paid, 0)
    + coalesce(ti.moved_in, 0)
    - coalesce(tout.moved_out, 0) as balance
from accounts a
left join (select account_id, sum(amount) as received from payments group by account_id) p
  on p.account_id = a.id
left join (select account_id, sum(amount) as paid from expenses where account_id is not null group by account_id) e
  on e.account_id = a.id
left join (select to_account_id as account_id, sum(amount) as moved_in from transfers group by to_account_id) ti
  on ti.account_id = a.id
left join (select from_account_id as account_id, sum(amount) as moved_out from transfers group by from_account_id) tout
  on tout.account_id = a.id;
