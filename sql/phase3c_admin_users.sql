-- =====================================================================
-- Staff logins from the app (admin only).
-- The browser cannot create sign-in accounts safely, so the admin creates the
-- login in Supabase (Authentication > Users > Add user, with email and password),
-- then adds the person in the app's Users tab. The function below links that
-- login to a staff profile with a role.
-- Run in: Supabase dashboard -> SQL Editor, after phase3b_petty_cash.sql.
-- =====================================================================

create or replace function add_staff_login(
  p_email      text,
  p_full_name  text,
  p_role       user_role,
  p_phone      text default null
)
returns uuid
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  uid uuid;
begin
  if current_role_name() is distinct from 'admin' then
    raise exception 'Only an admin can add staff.';
  end if;

  select id into uid from auth.users where lower(email) = lower(trim(p_email));
  if uid is null then
    raise exception 'No sign-in account with that email. Create it in Supabase first (Authentication > Users > Add user), then try again.';
  end if;

  insert into profiles (id, full_name, role, phone, active)
  values (uid, trim(p_full_name), p_role, nullif(trim(coalesce(p_phone, '')), ''), true)
  on conflict (id) do update
    set full_name = excluded.full_name,
        role      = excluded.role,
        phone     = excluded.phone,
        active    = true;

  return uid;
end;
$$;

revoke execute on function add_staff_login(text, text, user_role, text) from public;
grant execute on function add_staff_login(text, text, user_role, text) to authenticated;
