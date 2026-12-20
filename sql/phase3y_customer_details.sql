-- =====================================================================
-- Customer details: company name, contact name, region, alternative phone, notes.
-- "name" stays as the display name (company name if given, otherwise the contact name),
-- so invoices and lists keep working.
-- Run in: Supabase dashboard -> SQL Editor, after phase3x_purchase_order.sql.
-- =====================================================================

alter table customers add column if not exists company_name text;
alter table customers add column if not exists contact_name text;
alter table customers add column if not exists region text;
alter table customers add column if not exists alt_phone text;
alter table customers add column if not exists notes text;
