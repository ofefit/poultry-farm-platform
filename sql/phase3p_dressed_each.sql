-- =====================================================================
-- Dressed broilers can be sold by kg or by each.
-- Adds a second product, "Dressed broiler (each)", so the invoice can
-- use either the existing kg product or this one. Counts as a bird sold
-- in the bird check and the stock and sales summary.
-- Run in: Supabase dashboard -> SQL Editor, after phase3o_stock_and_sales_summary.sql.
-- Set its price on the Prices tab before invoicing.
-- =====================================================================

insert into products (name, unit, kind)
values ('Dressed broiler (each)', 'each', 'broiler')
on conflict (name) do nothing;
