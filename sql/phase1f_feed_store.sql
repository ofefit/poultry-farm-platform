-- =====================================================================
-- Feed store: feed bought (purchases) and feed counted on the shelf.
-- Stock is worked out in the app: last count + purchases since - feed used
-- since (from the daily checks). Each count shows any difference.
-- Run in: Supabase dashboard -> SQL Editor, after phase1e_backup_support.sql.
-- =====================================================================

create table if not exists feed_purchases (
  id           uuid primary key default gen_random_uuid(),
  purchased_on date not null,
  feed_type    text not null check (feed_type in ('Starter','Grower','Finisher','Layer mash','Pre-layer')),
  bags         integer not null check (bags > 0),
  kg_per_bag   numeric(8,2) not null default 50 check (kg_per_bag > 0),
  supplier     text,
  notes        text,
  entered_by   uuid references profiles(id) default auth.uid(),
  entered_at   timestamptz not null default now()
);

create table if not exists feed_counts (
  id          uuid primary key default gen_random_uuid(),
  counted_on  date not null,
  feed_type   text not null check (feed_type in ('Starter','Grower','Finisher','Layer mash','Pre-layer')),
  kg_counted  numeric(10,2) not null check (kg_counted >= 0),
  notes       text,
  entered_by  uuid references profiles(id) default auth.uid(),
  entered_at  timestamptz not null default now()
);

alter table feed_purchases enable row level security;
alter table feed_counts    enable row level security;

create policy read_feed_purchases on feed_purchases for select
  using (current_role_name() is not null);
create policy manage_feed_purchases on feed_purchases for all
  using (current_role_name() in ('admin','manager'))
  with check (current_role_name() in ('admin','manager'));

create policy read_feed_counts on feed_counts for select
  using (current_role_name() is not null);
create policy manage_feed_counts on feed_counts for all
  using (current_role_name() in ('admin','manager'))
  with check (current_role_name() in ('admin','manager'));

drop trigger if exists audit_feed_purchases on feed_purchases;
create trigger audit_feed_purchases
  after insert or update or delete on feed_purchases
  for each row execute function write_audit();

drop trigger if exists audit_feed_counts on feed_counts;
create trigger audit_feed_counts
  after insert or update or delete on feed_counts
  for each row execute function write_audit();
