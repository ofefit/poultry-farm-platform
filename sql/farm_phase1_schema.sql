-- =====================================================================
-- Poultry Farm Platform - Phase 1 database (daily operations)
-- Run once in: Supabase dashboard -> SQL Editor (project: poultry-farm)
-- Safe to re-run? No. Run on a fresh project only.
-- =====================================================================

create extension if not exists pgcrypto;

-- ---------- Roles and users ----------
create type user_role as enum ('admin','director','manager','accountant','handler','auditor');

-- One profile per login. Admin creates logins; no self-signup.
create table profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  full_name   text not null,
  role        user_role not null default 'handler',
  phone       text,
  active      boolean not null default true,
  created_at  timestamptz not null default now()
);

create or replace function current_role_name()
returns user_role
language sql stable security definer set search_path = public
as $$
  select role from profiles where id = auth.uid() and active
$$;

-- ---------- Farm structure ----------
create table coops (
  id        serial primary key,
  code      text not null unique,          -- e.g. C1 .. C9
  name      text,
  bird_type text check (bird_type in ('layer','broiler')),  -- set once known
  active    boolean not null default true
);

insert into coops (code, name) values
  ('C1','Coop 1'),('C2','Coop 2'),('C3','Coop 3'),
  ('C4','Coop 4'),('C5','Coop 5'),('C6','Coop 6'),
  ('C7','Coop 7'),('C8','Coop 8'),('C9','Coop 9');

-- A flock is one batch of birds placed together (all-in/all-out for broilers).
create table flocks (
  id           uuid primary key default gen_random_uuid(),
  code         text not null unique,      -- e.g. L-2026-01, B-2026-03
  coop_id      integer not null references coops(id),
  bird_type    text not null check (bird_type in ('layer','broiler')),
  breed        text,                      -- Isa Brown, Lohmann, Cobb 500, Ross 308 ...
  placed_on    date not null,
  placed_count integer not null check (placed_count > 0),
  source       text,                      -- hatchery or supplier
  status       text not null default 'active' check (status in ('active','closed')),
  closed_on    date,
  created_by   uuid references profiles(id) default auth.uid(),
  created_at   timestamptz not null default now()
);

-- ---------- Daily records ----------
-- One row per coop per day: temperatures, feed, water, handler.
create table daily_checks (
  id          uuid primary key default gen_random_uuid(),
  record_date date not null,
  coop_id     integer not null references coops(id),
  flock_id    uuid references flocks(id),
  temp_am_c   numeric(4,1),              -- morning reading
  temp_pm_c   numeric(4,1),              -- late afternoon reading
  feed_kg     numeric(10,2) check (feed_kg >= 0),
  feed_type   text,                      -- starter, grower, layer mash, finisher ...
  water_l     numeric(10,2) check (water_l >= 0),
  handler_id  uuid references profiles(id),
  notes       text,
  entered_by  uuid references profiles(id) default auth.uid(),
  entered_at  timestamptz not null default now(),
  unique (record_date, coop_id)
);

create table mortality (
  id          uuid primary key default gen_random_uuid(),
  record_date date not null,
  coop_id     integer not null references coops(id),
  flock_id    uuid references flocks(id),
  deaths      integer not null check (deaths >= 0),
  cause       text,                      -- unknown, disease, heat, injury, culled ...
  entered_by  uuid references profiles(id) default auth.uid(),
  entered_at  timestamptz not null default now()
);

-- Egg collection and grading. Crates are 30 eggs each.
create table egg_collections (
  id           uuid primary key default gen_random_uuid(),
  record_date  date not null,
  coop_id      integer not null references coops(id),
  flock_id     uuid references flocks(id),
  total_eggs   integer not null check (total_eggs >= 0),
  full_crates  integer not null default 0 check (full_crates >= 0),   -- each = 30 eggs
  loose_eggs   integer not null default 0 check (loose_eggs >= 0),
  cracked      integer not null default 0 check (cracked >= 0),
  dirty        integer not null default 0 check (dirty >= 0),
  small        integer not null default 0 check (small >= 0),
  rejects      integer not null default 0 check (rejects >= 0),
  handler_id   uuid references profiles(id),   -- collected by
  sorted_by    uuid references profiles(id),   -- sorted by (piece-rate pay later)
  entered_by   uuid references profiles(id) default auth.uid(),
  entered_at   timestamptz not null default now()
);

-- ---------- Medicines, vaccines, antibiotics ----------
create table medicines (
  id              uuid primary key default gen_random_uuid(),
  name            text not null unique,
  kind            text not null check (kind in ('medicine','vaccine','antibiotic')),
  unit            text not null,              -- ml, g, doses, sachets ...
  withdrawal_days integer not null default 0 check (withdrawal_days >= 0),
  active          boolean not null default true
);

create table medicine_doses (
  id               uuid primary key default gen_random_uuid(),
  given_on         date not null,
  given_time       time,
  coop_id          integer not null references coops(id),
  flock_id         uuid references flocks(id),
  medicine_id      uuid not null references medicines(id),
  quantity         numeric(12,2) not null check (quantity > 0),
  unit             text not null,
  lot_number       text,
  expiry_date      date,
  withdrawal_until date,                       -- filled automatically by trigger
  given_by         uuid references profiles(id) default auth.uid(),
  entered_at       timestamptz not null default now()
);

-- Sets withdrawal_until so eggs/birds cannot be sold before it passes.
create or replace function set_withdrawal()
returns trigger language plpgsql as $$
begin
  select new.given_on + make_interval(days => m.withdrawal_days)
    into new.withdrawal_until
    from medicines m where m.id = new.medicine_id;
  return new;
end $$;

create trigger medicine_doses_withdrawal
  before insert or update on medicine_doses
  for each row execute function set_withdrawal();

-- ---------- Row level security ----------
alter table profiles        enable row level security;
alter table coops           enable row level security;
alter table flocks          enable row level security;
alter table daily_checks    enable row level security;
alter table mortality       enable row level security;
alter table egg_collections enable row level security;
alter table medicines       enable row level security;
alter table medicine_doses  enable row level security;

-- Everyone logged in with an active profile can read farm operations.
-- Phase 1 has no finance tables, so auditors and accountants read here too.
create policy read_ops on coops           for select using (current_role_name() is not null);
create policy read_ops on flocks          for select using (current_role_name() is not null);
create policy read_ops on daily_checks    for select using (current_role_name() is not null);
create policy read_ops on mortality       for select using (current_role_name() is not null);
create policy read_ops on egg_collections for select using (current_role_name() is not null);
create policy read_ops on medicines       for select using (current_role_name() is not null);
create policy read_ops on medicine_doses  for select using (current_role_name() is not null);

-- Own profile visible to self; admins see all.
create policy read_profiles on profiles for select
  using (id = auth.uid() or current_role_name() = 'admin');
create policy admin_manage_profiles on profiles for all
  using (current_role_name() = 'admin') with check (current_role_name() = 'admin');

-- Entry roles: handlers, managers, directors and admins enter daily records.
create policy enter_daily on daily_checks for insert
  with check (current_role_name() in ('admin','director','manager','handler'));
create policy enter_mortality on mortality for insert
  with check (current_role_name() in ('admin','director','manager','handler'));
create policy enter_eggs on egg_collections for insert
  with check (current_role_name() in ('admin','director','manager','handler'));
create policy enter_doses on medicine_doses for insert
  with check (current_role_name() in ('admin','director','manager','handler'));

-- Corrections: managers and admins can update; nothing is ever deleted.
create policy correct_daily on daily_checks for update
  using (current_role_name() in ('admin','manager'))
  with check (current_role_name() in ('admin','manager'));
create policy correct_mortality on mortality for update
  using (current_role_name() in ('admin','manager'))
  with check (current_role_name() in ('admin','manager'));
create policy correct_eggs on egg_collections for update
  using (current_role_name() in ('admin','manager'))
  with check (current_role_name() in ('admin','manager'));
create policy correct_doses on medicine_doses for update
  using (current_role_name() in ('admin','manager'))
  with check (current_role_name() in ('admin','manager'));

-- Flocks and medicine list: managed by admin and manager.
create policy manage_flocks on flocks for all
  using (current_role_name() in ('admin','manager'))
  with check (current_role_name() in ('admin','manager'));
create policy manage_medicines on medicines for all
  using (current_role_name() in ('admin','manager'))
  with check (current_role_name() in ('admin','manager'));
create policy manage_coops on coops for update
  using (current_role_name() = 'admin') with check (current_role_name() = 'admin');

-- No delete policies exist, so rows cannot be deleted from the app.

-- ---------- Helpful views for reports ----------
create view v_daily_summary as
select
  d.record_date,
  d.coop_id,
  c.code as coop,
  d.temp_am_c, d.temp_pm_c,
  d.feed_kg, d.feed_type, d.water_l,
  coalesce((select sum(m.deaths) from mortality m
            where m.record_date = d.record_date and m.coop_id = d.coop_id), 0) as deaths,
  coalesce((select sum(e.total_eggs) from egg_collections e
            where e.record_date = d.record_date and e.coop_id = d.coop_id), 0) as eggs
from daily_checks d
join coops c on c.id = d.coop_id;

-- Grant the views to logged-in users only.
revoke all on v_daily_summary from anon;
grant select on v_daily_summary to authenticated;
