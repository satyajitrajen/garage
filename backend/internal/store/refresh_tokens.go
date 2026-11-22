package store

import (
	"context"
	"time"
)

func (s *Store) InsertRefreshToken(ctx context.Context, userID, tokenHash string, expiresAt time.Time) error {
	_, err := s.Pool.Exec(ctx,
		`INSERT INTO refresh_tokens (user_id, token_hash, expires_at) VALUES ($1, $2, $3)`,
		userID, tokenHash, expiresAt)
	return mapPGError(err)
}

// RotateRefreshToken atomically revokes the old token (only if it is active:
// present, unrevoked, unexpired) and inserts the replacement, returning the
// owning user id. Anything else returns ErrNotFound.
func (s *Store) RotateRefreshToken(ctx context.Context, oldHash, newHash string, newExpiresAt time.Time) (string, error) {
	tx, err := s.Pool.Begin(ctx)
	if err != nil {
		return "", err
	}
	defer tx.Rollback(context.WithoutCancel(ctx))

	var userID, familyID string
	var revokedAt *time.Time
	var expiresAt time.Time
	err = tx.QueryRow(ctx,
		`SELECT user_id, family_id, revoked_at, expires_at
		 FROM refresh_tokens WHERE token_hash = $1 FOR UPDATE`, oldHash).
		Scan(&userID, &familyID, &revokedAt, &expiresAt)
	if err != nil {
		return "", mapPGError(err)
	}
	// A revoked token presented again means the successor may be stolen.
	if revokedAt != nil {
		if _, err := tx.Exec(ctx,
			`UPDATE refresh_tokens SET revoked_at = now()
			 WHERE family_id = $1 AND revoked_at IS NULL`, familyID); err != nil {
			return "", mapPGError(err)
		}
		if err := tx.Commit(ctx); err != nil {
			return "", err
		}
		return "", ErrNotFound
	}
	if !expiresAt.After(time.Now()) {
		return "", ErrNotFound
	}
	if _, err := tx.Exec(ctx,
		`UPDATE refresh_tokens SET revoked_at = now() WHERE token_hash = $1`, oldHash); err != nil {
		return "", mapPGError(err)
	}
	if _, err := tx.Exec(ctx,
		`INSERT INTO refresh_tokens (user_id, token_hash, expires_at, family_id)
		 VALUES ($1, $2, $3, $4)`,
		userID, newHash, newExpiresAt, familyID); err != nil {
		return "", mapPGError(err)
	}
	if err := tx.Commit(ctx); err != nil {
		return "", err
	}
	return userID, nil
}

// RevokeRefreshToken is idempotent: revoking an unknown or already-revoked
// token is not an error.
func (s *Store) RevokeRefreshToken(ctx context.Context, tokenHash string) error {
	_, err := s.Pool.Exec(ctx,
		`UPDATE refresh_tokens SET revoked_at = now()
		 WHERE token_hash = $1 AND revoked_at IS NULL`, tokenHash)
	return mapPGError(err)
}
