-- +goose Up
-- Plan prices: ₹499 a month, ₹4,990 a year (two months free).
UPDATE plans SET price_paise = 49900 WHERE code = 'monthly';
UPDATE plans SET price_paise = 499000 WHERE code = 'yearly';

-- +goose Down
UPDATE plans SET price_paise = 99900 WHERE code = 'monthly';
UPDATE plans SET price_paise = 999900 WHERE code = 'yearly';
