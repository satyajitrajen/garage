// Package store holds all pgx queries. Every query is parameterized and
// scoped by garage_id supplied from the auth middleware, never from request
// bodies.
package store

import (
	"errors"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"
)

var (
	ErrNotFound  = errors.New("not found")
	ErrDuplicate = errors.New("duplicate")
	// ErrForbidden marks an authorization mismatch detected in the store
	// layer (e.g. an invite consumed by a user it was not issued to).
	ErrForbidden = errors.New("forbidden")
	// ErrLocked is a state guard (paid or cancelled invoice, plan cap).
	ErrLocked = errors.New("locked")
	// ErrConflict is a unique-state clash (provider subscription already linked).
	ErrConflict = errors.New("conflict")
)

// Payment guard sentinels for the atomic record path.
var (
	errCancelled = errors.New("invoice is cancelled")
	errOverpaid  = errors.New("payment exceeds balance due")
)

// IsCancelled reports the atomic-payment cancelled guard.
func IsCancelled(err error) bool { return errors.Is(err, errCancelled) }

// IsOverpaid reports the atomic-payment overpay guard.
func IsOverpaid(err error) bool { return errors.Is(err, errOverpaid) }

type Store struct {
	Pool *pgxpool.Pool
	// FreeUntil is the last moment of the launch offer: until then every
	// garage may use the app without a plan. Zero means no offer.
	FreeUntil time.Time
	// FreeOpen is the same offer without an end date.
	FreeOpen bool
}

// FreeNotice is how far ahead garages are told that the offer ends.
const FreeNotice = 30 * 24 * time.Hour

// FreeNow reports whether the launch offer is running.
func (s *Store) FreeNow() bool { return s.FreeOpen || time.Now().Before(s.FreeUntil) }

func New(pool *pgxpool.Pool) *Store { return &Store{Pool: pool} }

func mapPGError(err error) error {
	if err == nil {
		return nil
	}
	var pgErr *pgconn.PgError
	if errors.As(err, &pgErr) && pgErr.Code == "23505" {
		return ErrDuplicate
	}
	if errors.Is(err, pgx.ErrNoRows) {
		return ErrNotFound
	}
	return err
}
