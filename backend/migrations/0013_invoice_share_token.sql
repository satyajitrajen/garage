-- +goose Up
-- Unguessable token behind the public invoice link (GET /bill/{token}) that
-- garages send to customers. Existing invoices each get their own.
ALTER TABLE invoices ADD COLUMN share_token uuid NOT NULL DEFAULT gen_random_uuid();
CREATE UNIQUE INDEX invoices_share_token_key ON invoices (share_token);

-- +goose Down
DROP INDEX invoices_share_token_key;
ALTER TABLE invoices DROP COLUMN share_token;
