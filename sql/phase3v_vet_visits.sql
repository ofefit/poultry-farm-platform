-- =====================================================================
-- Vet visits: the clinic and vet, when they came, the coop visited, what they found,
-- the results, the work done, whether the report has come back, and any follow-up.
-- Admin, manager and director record and read visits. Visits cannot be deleted.
-- Run in: Supabase dashboard -> SQL Editor, after phase3u_admin_counts_eggs.sql.
-- =====================================================================

create table if not exists vet_visits (
  id                  uuid primary key default gen_random_uuid(),
  visit_on            date not null,
  visit_time          time,
  clinic_name         text not null check (length(trim(clinic_name)) > 0),
  vet_name            text,
  coop_id             integer references coops(id),        -- null means the whole farm
  reason              text,
  findings            text,
  results             text,
  work_completed      text,
  report_received     boolean not null default false,
  report_received_on  date,
  follow_up_on        date,
  notes               text,
  entered_by          uuid references profiles(id) default auth.uid(),
  entered_at          timestamptz not null default now()
);

alter table vet_visits enable row level security;

drop policy if exists read_vet_visits on vet_visits;
create policy read_vet_visits on vet_visits for select
  using (current_role_name() in ('admin','manager','director'));

drop policy if exists record_vet_visits on vet_visits;
create policy record_vet_visits on vet_visits for insert
  with check (current_role_name() in ('admin','manager','director') and entered_by = auth.uid());

drop policy if exists correct_vet_visits on vet_visits;
create policy correct_vet_visits on vet_visits for update
  using (current_role_name() in ('admin','manager'))
  with check (current_role_name() in ('admin','manager'));

-- No delete policy: a visit, once recorded, stays.

drop trigger if exists audit_vet_visits on vet_visits;
create trigger audit_vet_visits
  after insert or update or delete on vet_visits
  for each row execute function write_audit();
