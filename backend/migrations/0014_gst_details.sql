-- +goose Up
-- gst_rules says how a document's tax was worked out, so issued bills never
-- change: 0 = before this migration (unrounded, always CGST + SGST),
-- 1 = lines and each tax rounded to paise, IGST for other states.
ALTER TABLE invoices
    ADD COLUMN gst_rules smallint NOT NULL DEFAULT 0,
    ADD COLUMN inter_state boolean NOT NULL DEFAULT false,
    ADD COLUMN place_of_supply text NOT NULL DEFAULT '';
ALTER TABLE quotations
    ADD COLUMN gst_rules smallint NOT NULL DEFAULT 0,
    ADD COLUMN inter_state boolean NOT NULL DEFAULT false,
    ADD COLUMN place_of_supply text NOT NULL DEFAULT '';

-- HSN (goods) or SAC (services) code of each line; NULL = not filled in.
ALTER TABLE invoice_items ADD COLUMN hsn_code text;
ALTER TABLE quotation_items ADD COLUMN hsn_code text;
ALTER TABLE job_card_items ADD COLUMN hsn_code text;
ALTER TABLE catalog_items ADD COLUMN hsn_code text;

-- Two-digit GST state code; NULL = same state as the garage.
ALTER TABLE customers ADD COLUMN state_code text;

ALTER TABLE garage_settings ADD COLUMN composition_scheme boolean NOT NULL DEFAULT false;

-- The 12% and 28% slabs ended on 22 September 2025. Only the choices offered
-- change: a garage's default rate and its saved items are left alone.
ALTER TABLE garage_settings ALTER COLUMN tax_percent_options SET DEFAULT '[0,5,18]';
UPDATE garage_settings g SET tax_percent_options = kept.list
FROM (SELECT s.garage_id, jsonb_agg(o.v ORDER BY o.n) AS list
      FROM garage_settings s,
           jsonb_array_elements(s.tax_percent_options::jsonb) WITH ORDINALITY AS o(v, n)
      WHERE o.v NOT IN ('12'::jsonb, '28'::jsonb)
      GROUP BY s.garage_id) kept
WHERE kept.garage_id = g.garage_id;

-- Codes for the starter parts every garage was given.
UPDATE catalog_items c SET hsn_code = d.hsn
FROM (VALUES
    ('OIL-SYN-5W30', '271019'), ('OIL-MIN-15W40', '271019'), ('GEAR-80W90-1L', '271019'),
    ('CLNT-PRE-1L', '382000'), ('BRK-DOT4-500', '381900'),
    ('FLTR-OIL-OEM', '842123'), ('FLTR-AIR-STD', '842131'), ('FLTR-AC-CARB', '842139'),
    ('BRK-PAD-FRT', '870830'), ('BRK-SHOE-RR', '870830'),
    ('SPK-PLUG-IRID', '851110'), ('WIP-BLD-PR', '851240'), ('BAT-12V45AH', '850710')
) AS d(part_number, hsn)
WHERE c.part_number = d.part_number;

-- +goose Down
ALTER TABLE garage_settings ALTER COLUMN tax_percent_options SET DEFAULT '[0,5,12,18,28]';
ALTER TABLE garage_settings DROP COLUMN composition_scheme;
ALTER TABLE customers DROP COLUMN state_code;
ALTER TABLE catalog_items DROP COLUMN hsn_code;
ALTER TABLE job_card_items DROP COLUMN hsn_code;
ALTER TABLE quotation_items DROP COLUMN hsn_code;
ALTER TABLE invoice_items DROP COLUMN hsn_code;
ALTER TABLE quotations DROP COLUMN place_of_supply, DROP COLUMN inter_state, DROP COLUMN gst_rules;
ALTER TABLE invoices DROP COLUMN place_of_supply, DROP COLUMN inter_state, DROP COLUMN gst_rules;
