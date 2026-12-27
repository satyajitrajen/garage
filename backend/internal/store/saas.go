package store

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"time"
)

// NextDocNumber atomically bumps the per-garage counter for kind
// (jobcard|quotation|invoice) and returns the formatted number.
// Prefixes mirror the Flutter provider: JC-<n>, EST-<n>, INV-<YYYY>-<n>.
func (s *Store) NextDocNumber(ctx context.Context, garageID, kind string) (string, error) {
	switch kind {
	case "jobcard", "quotation", "invoice":
	default:
		return "", fmt.Errorf("unknown doc kind %q", kind)
	}
	tx, err := s.Pool.Begin(ctx)
	if err != nil {
		return "", err
	}
	defer tx.Rollback(context.WithoutCancel(ctx))

	var n int64
	err = tx.QueryRow(ctx,
		`INSERT INTO doc_sequences (garage_id, kind, last_n) VALUES ($1, $2, 1001)
		 ON CONFLICT (garage_id, kind) DO UPDATE SET last_n = doc_sequences.last_n + 1
		 RETURNING last_n`, garageID, kind).Scan(&n)
	if err != nil {
		return "", mapPGError(err)
	}
	if err := tx.Commit(ctx); err != nil {
		return "", err
	}
	switch kind {
	case "jobcard":
		return fmt.Sprintf("JC-%d", n), nil
	case "quotation":
		return fmt.Sprintf("EST-%d", n), nil
	default:
		return fmt.Sprintf("INV-%d-%d", time.Now().Year(), n), nil
	}
}

// GarageBillingState reports trial/subscription/suspension for gating.
type GarageBillingState struct {
	PlanTier           string
	SubscriptionStatus string
	TrialEndsAt        time.Time
	SuspendedAt        *time.Time
}

// BillingState loads garages row state.
func (s *Store) BillingState(ctx context.Context, garageID string) (GarageBillingState, error) {
	var st GarageBillingState
	err := s.Pool.QueryRow(ctx,
		`SELECT plan_tier, subscription_status, trial_ends_at, suspended_at
		 FROM garages WHERE id = $1`, garageID).
		Scan(&st.PlanTier, &st.SubscriptionStatus, &st.TrialEndsAt, &st.SuspendedAt)
	return st, mapPGError(err)
}

// PastDueGracePeriod is how long writes stay allowed after a payment fails
// before the gate blocks with 402. Anchored to the last status change
// (subscriptions.updated_at), which only moves on real transitions.
const PastDueGracePeriod = 72 * time.Hour

// Writable reports whether the garage may perform mutating calls.
// trialing/active → yes; past_due within grace → yes; cancelled until the paid
// period ends → yes; else no.
func (s *Store) Writable(ctx context.Context, garageID string) (bool, string) {
	st, err := s.BillingState(ctx, garageID)
	if err != nil {
		return false, "unknown"
	}
	// The free period covers everyone but garages an admin suspended.
	if s.FreeNow() && st.SubscriptionStatus != "suspended" {
		return true, st.SubscriptionStatus
	}
	// A cancelled plan works until the end of the period already paid for.
	if st.SubscriptionStatus == "cancelled" {
		sub, err := s.SubscriptionByGarage(ctx, garageID)
		return err == nil && sub.PaidUntil() != nil, st.SubscriptionStatus
	}
	if st.SuspendedAt != nil || st.SubscriptionStatus == "suspended" {
		return false, st.SubscriptionStatus
	}
	if st.SubscriptionStatus == "trialing" {
		if time.Now().After(st.TrialEndsAt) {
			return false, "trial_expired"
		}
		return true, st.SubscriptionStatus
	}
	if st.SubscriptionStatus == "past_due" {
		changedAt, err := s.SubscriptionStatusChangedAt(ctx, garageID)
		if err != nil {
			return false, st.SubscriptionStatus
		}
		if time.Now().Before(changedAt.Add(PastDueGracePeriod)) {
			return true, st.SubscriptionStatus
		}
		return false, st.SubscriptionStatus
	}
	return true, st.SubscriptionStatus
}

// AssertPlanLimit returns ErrLocked when the garage is at the seeded cap
// for key ("invoices_per_month" or "staff"). Trials get the paid plan's caps
// during the free period. A missing or zero cap does not block.
func (s *Store) AssertPlanLimit(ctx context.Context, garageID, key string) error {
	var raw []byte
	err := s.Pool.QueryRow(ctx,
		`SELECT p.limits FROM subscriptions sub
		 JOIN plans p ON p.code = CASE WHEN $2 AND sub.plan_code = 'trial'
		                               THEN 'monthly' ELSE sub.plan_code END
		 WHERE sub.garage_id = $1`, garageID, s.FreeNow()).Scan(&raw)
	if errors.Is(mapPGError(err), ErrNotFound) || len(raw) == 0 {
		return nil
	}
	if err != nil {
		return mapPGError(err)
	}
	var limits map[string]float64
	if json.Unmarshal(raw, &limits) != nil {
		return nil
	}
	limit := int(limits[key])
	if limit <= 0 {
		return nil
	}
	var n int
	switch key {
	case "invoices_per_month":
		err = s.Pool.QueryRow(ctx,
			`SELECT count(*) FROM invoices
			 WHERE garage_id = $1 AND created_at >= date_trunc('month', now())`, garageID).Scan(&n)
	case "staff":
		err = s.Pool.QueryRow(ctx,
			`SELECT count(*) FROM memberships
			 WHERE garage_id = $1 AND role <> 'owner'`, garageID).Scan(&n)
	default:
		return nil
	}
	if err != nil {
		return err
	}
	if n >= limit {
		return ErrLocked
	}
	return nil
}

// Audit inserts a best-effort audit row; callers ignore errors.
func (s *Store) Audit(ctx context.Context, garageID, actorID, action, entity, entityID string, meta any) {
	metaJSON := "{}"
	if meta != nil {
		if b, err := json.Marshal(meta); err == nil {
			metaJSON = string(b)
		}
	}
	var gid, aid any
	if garageID != "" {
		gid = garageID
	}
	if actorID != "" {
		aid = actorID
	}
	_, _ = s.Pool.Exec(ctx,
		`INSERT INTO audit_log (garage_id, actor_id, action, entity, entity_id, meta)
		 VALUES ($1,$2,$3,$4,$5,$6::jsonb)`, gid, aid, action, entity, entityID, metaJSON)
}
