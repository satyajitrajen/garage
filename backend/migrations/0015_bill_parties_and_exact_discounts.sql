-- +goose Up
-- A discount given in rupees on an estimate reaches the job card as a percent
-- of each line. Two decimals were too few: 1,000 off 27,000 is 3.7037037037%.
ALTER TABLE job_card_items ALTER COLUMN discount_percent TYPE numeric(16,10);
ALTER TABLE quotation_items ALTER COLUMN discount_percent TYPE numeric(16,10);
ALTER TABLE invoice_items ALTER COLUMN discount_percent TYPE numeric(16,10);

-- Who a bill was issued by and to, as it stood on that day, so that later
-- changes to the garage or the customer leave issued bills alone.
ALTER TABLE invoices ADD COLUMN seller jsonb, ADD COLUMN buyer jsonb;
-- Earlier details were never saved: existing bills keep today's from now on.
UPDATE invoices i SET
    seller = jsonb_build_object(
        'name', COALESCE(s.profile_name, g.name), 'addressLine', COALESCE(s.address_line, ''),
        'city', COALESCE(s.city, ''), 'gstin', COALESCE(s.gstin, ''),
        'compositionScheme', COALESCE(s.composition_scheme, false)),
    buyer = jsonb_build_object(
        'name', c.name, 'address', COALESCE(c.address, ''), 'gstin', COALESCE(c.gstin, ''))
FROM garages g LEFT JOIN garage_settings s ON s.garage_id = g.id, customers c
WHERE g.id = i.garage_id AND c.id = i.customer_id;

-- +goose Down
ALTER TABLE invoices DROP COLUMN buyer, DROP COLUMN seller;
ALTER TABLE invoice_items ALTER COLUMN discount_percent TYPE numeric(12,2);
ALTER TABLE quotation_items ALTER COLUMN discount_percent TYPE numeric(12,2);
ALTER TABLE job_card_items ALTER COLUMN discount_percent TYPE numeric(12,2);
