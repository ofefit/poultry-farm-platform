-- =====================================================================
-- Same-day edits to the daily check.
-- The daily check is one record per coop per day (already enforced by the database).
-- Whoever saved today's record can now edit or add to it, for today only.
-- After today, only manager and admin can change it (the existing correct_daily rule).
-- Every change is written to the change history.
-- Run in: Supabase dashboard -> SQL Editor, after phase3s_crates.sql.
-- =====================================================================

drop policy if exists edit_own_daily_today on daily_checks;
create policy edit_own_daily_today on daily_checks for update
  using (
    entered_by = auth.uid()
    and record_date = current_date
    and current_role_name() in ('admin','director','manager','handler')
  )
  with check (
    entered_by = auth.uid()
    and record_date = current_date
  );
