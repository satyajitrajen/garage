-- +goose Up
-- Common spare parts are filled in once per garage by the app. The timestamp
-- stops a later restart from putting back an item the garage removed.
ALTER TABLE garages
    ADD COLUMN IF NOT EXISTS catalog_seeded_at timestamptz;

-- +goose Down
ALTER TABLE garages DROP COLUMN IF EXISTS catalog_seeded_at;
