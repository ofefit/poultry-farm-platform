-- =====================================================================
-- Correction notes on spot checks.
-- A note is added beside a check. The original check is never changed.
-- Notes can be added by admin, director, or the person who made the check.
-- Anyone who can see a check can read its notes. Notes cannot be edited or deleted.
-- Run in: Supabase dashboard -> SQL Editor, after phase3q_spot_checks_and_review.sql.
-- =====================================================================

create table if not exists spot_check_notes (
  id             uuid primary key default gen_random_uuid(),
  spot_check_id  uuid not null references spot_checks(id),
  note           text not null check (length(trim(note)) > 0),
  noted_by       uuid not null default auth.uid() references profiles(id),
  noted_at       timestamptz not null default now()
);

-- True when the signed-in user made the check.
create or replace function is_checker_of(p_check uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $fn$
  select exists (select 1 from spot_checks s where s.id = p_check and s.checker_id = auth.uid())
$fn$;

-- True when the signed-in user made the check, or is the person it is about.
create or replace function is_check_party(p_check uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $fn$
  select exists (select 1 from spot_checks s
                 where s.id = p_check and (s.checker_id = auth.uid() or s.responsible_id = auth.uid()))
$fn$;

alter table spot_check_notes enable row level security;

drop policy if exists read_spot_check_notes on spot_check_notes;
create policy read_spot_check_notes on spot_check_notes for select
  using (current_role_name() in ('admin','director') or is_check_party(spot_check_id));

drop policy if exists add_spot_check_notes on spot_check_notes;
create policy add_spot_check_notes on spot_check_notes for insert
  with check (noted_by = auth.uid()
    and (current_role_name() in ('admin','director') or is_checker_of(spot_check_id)));

-- No update or delete policies: a note, once added, stays.

drop trigger if exists audit_spot_check_notes on spot_check_notes;
create trigger audit_spot_check_notes
  after insert or update or delete on spot_check_notes
  for each row execute function write_audit();

grant execute on function is_checker_of(uuid) to authenticated;
grant execute on function is_check_party(uuid) to authenticated;
