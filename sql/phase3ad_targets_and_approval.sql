-- =====================================================================
-- 1. Weight targets by age, used for weight alerts (broilers and layers).
--    Fill these in from the breed guide for the breeds on the farm. No alerts fire until they are set.
-- 3. Director approval for expenses of GHS 1,000 or more.
--    The entry is flagged "pending" until a director (or the administrator) approves it.
--    Nobody can approve an expense they entered. Directors can approve but cannot change amounts.
-- Expenses still count in the costs while pending.
-- Run in: Supabase dashboard -> SQL Editor, after phase3ac_controls.sql.
-- =====================================================================

-- ---------- 1. Weight targets ----------
create table if not exists weight_targets (
  bird_type  text not null check (bird_type in ('layer','broiler')),
  age_days   integer not null check (age_days >= 0),
  target_g   numeric(8,1) not null check (target_g > 0),
  updated_by uuid references profiles(id) default auth.uid(),
  updated_at timestamptz not null default now(),
  primary key (bird_type, age_days)
);

alter table weight_targets enable row level security;

drop policy if exists read_weight_targets on weight_targets;
create policy read_weight_targets on weight_targets for select
  using (current_role_name() is not null);

drop policy if exists write_weight_targets on weight_targets;
create policy write_weight_targets on weight_targets for insert
  with check (current_role_name() in ('admin','manager'));

drop policy if exists update_weight_targets on weight_targets;
create policy update_weight_targets on weight_targets for update
  using (current_role_name() in ('admin','manager'))
  with check (current_role_name() in ('admin','manager'));

drop trigger if exists audit_weight_targets on weight_targets;
create trigger audit_weight_targets after insert or update or delete on weight_targets
  for each row execute function write_audit();

-- ---------- 3. Expense approval ----------
alter table expenses add column if not exists approval_status text;
alter table expenses add column if not exists approved_by uuid references profiles(id);
alter table expenses add column if not exists approved_at timestamptz;

alter table expenses drop constraint if exists expenses_approval_status_check;
alter table expenses add constraint expenses_approval_status_check
  check (approval_status in ('pending','approved','not needed'));

-- Existing expenses were entered before approval existed, so they are not held.
update expenses set approval_status = 'not needed' where approval_status is null;

create or replace function expense_approval_guard()
returns trigger
language plpgsql
set search_path = public
as $fn$
begin
  if tg_op = 'INSERT' then
    new.approval_status := case when new.amount >= 1000 then 'pending' else 'not needed' end;
    new.approved_by := null;
    new.approved_at := null;
    return new;
  end if;

  -- Directors may approve, but may not change the expense itself.
  if current_role_name() = 'director' and (
       new.expense_date is distinct from old.expense_date
    or new.category is distinct from old.category
    or new.cost_centre is distinct from old.cost_centre
    or new.description is distinct from old.description
    or new.amount is distinct from old.amount
    or new.supplier_id is distinct from old.supplier_id
    or new.account_id is distinct from old.account_id
    or new.reference is distinct from old.reference) then
    raise exception 'Directors can approve an expense but cannot change it.';
  end if;

  -- Approval status changes only by an approver, and never for your own entry.
  if new.approval_status is distinct from old.approval_status then
    if current_role_name() not in ('director','admin') then
      raise exception 'Only a director or the administrator can approve an expense.';
    end if;
    if old.approval_status <> 'pending' or new.approval_status <> 'approved' then
      raise exception 'This expense cannot be changed to that status.';
    end if;
    if old.entered_by = auth.uid() then
      raise exception 'You cannot approve an expense you entered.';
    end if;
    if new.approved_by is distinct from auth.uid() then
      raise exception 'The approver must be the person approving.';
    end if;
    new.approved_at := now();
  end if;
  return new;
end;
$fn$;

drop trigger if exists expense_approval_guard on expenses;
create trigger expense_approval_guard before insert or update on expenses
  for each row execute function expense_approval_guard();

-- Directors can read expenses, and can update them only to approve (the trigger above enforces this).
drop policy if exists manage_expenses_read on expenses;
create policy manage_expenses_read on expenses for select
  using (current_role_name() in ('admin','manager','accountant','director'));

drop policy if exists expenses_director_approve on expenses;
create policy expenses_director_approve on expenses for update
  using (current_role_name() = 'director')
  with check (current_role_name() = 'director');
