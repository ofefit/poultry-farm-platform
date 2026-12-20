-- =====================================================================
-- Optional customer purchase order number on each invoice.
-- Shown on the invoice and in the WhatsApp text. Crates delivered is no longer
-- asked for on invoices; the items already record the sale.
-- Run in: Supabase dashboard -> SQL Editor, after phase3w_vet_followups.sql.
-- =====================================================================

alter table invoices add column if not exists purchase_order text;
