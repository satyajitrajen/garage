package api

import (
	"bytes"
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"garage-backend/internal/free"
	"io"
	"log/slog"
	"net/http"
	"time"

	"errors"

	"github.com/go-chi/chi/v5"

	"garage-backend/internal/auth"
	"garage-backend/internal/httputil"
	"garage-backend/internal/store"
)

// GET /api/garages/{garageId}/billing → plan + subscription + trial state.
func (s *Server) getBilling(w http.ResponseWriter, r *http.Request) {
	garageID := auth.GarageID(r.Context())
	sub, err := s.Store.SubscriptionByGarage(r.Context(), garageID)
	if err != nil {
		httputil.Error(w, 500, "internal", "could not load subscription")
		return
	}
	st, _ := s.Store.BillingState(r.Context(), garageID)
	out := map[string]any{
		"plan_tier": sub.PlanCode, "status": sub.Status,
		"trial_ends_at": sub.TrialEndsAt, "current_period_end": sub.CurrentPeriodEnd,
		"subscription_status":      st.SubscriptionStatus,
		"provider_subscription_id": sub.ProviderSubscription,
		"provider":                 sub.Provider,
		"apple_product_monthly":    s.Config.AppleProductMonthly,
		"apple_product_yearly":     s.Config.AppleProductYearly,
		"razorpay_key_id":          s.Config.RazorpayKeyID,
		"price_monthly":            s.Config.PlanPriceMonthly,
		"price_yearly":             s.Config.PlanPriceYearly,
	}
	paid := sub.Status == "active" && sub.ProviderSubscription != ""
	if s.Store.Free.On(time.Now()) && !paid && st.SubscriptionStatus != "suspended" {
		// What installed apps show: no trial countdown or prices while the offer is
		// open, and a countdown once it has an end date.
		out["is_free"], out["plan_tier"] = true, "free"
		out["status"], out["subscription_status"], out["trial_ends_at"] = "active", "active", nil
		if end := s.Store.Free.End(); end != nil {
			out["status"], out["subscription_status"], out["trial_ends_at"] = "trialing", "trialing", *end
		}
		out["price_monthly"], out["price_yearly"] = 0, 0
		out["apple_product_monthly"], out["apple_product_yearly"] = "", ""
	}
	httputil.JSON(w, 200, out)
}

// POST /api/garages/{garageId}/billing/checkout {plan: monthly|yearly}
// Creates a Razorpay subscription server-side (tagged with the garage id so
// webhooks can find it) and returns its hosted payment page (short_url) for
// the app to open. Activation arrives via webhook. When Razorpay is
// unconfigured, returns manual instructions.
func (s *Server) createCheckout(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Plan string `json:"plan"`
	}
	if !httputil.Decode(w, r, &req) || (req.Plan != "monthly" && req.Plan != "yearly") {
		httputil.Error(w, 400, "invalid_request", "plan must be monthly or yearly")
		return
	}
	if auth.Role(r.Context()) != "owner" {
		httputil.Error(w, 403, "forbidden", "owner only")
		return
	}
	if s.Store.Free.On(time.Now()) {
		httputil.JSON(w, 200, map[string]any{"configured": false, "message": free.Message})
		return
	}
	planID, totalCount := s.Config.RazorpayPlanMonthly, 120
	if req.Plan == "yearly" {
		planID, totalCount = s.Config.RazorpayPlanYearly, 10
	}
	if s.Config.RazorpayKeyID == "" || s.Config.RazorpayKeySecret == "" || planID == "" {
		httputil.JSON(w, 200, map[string]any{
			"configured": false,
			"message":    "Online payment is not configured yet; contact support to activate.",
		})
		return
	}
	garageID := auth.GarageID(r.Context())
	sub, err := s.createRazorpaySubscription(r.Context(), planID, totalCount, garageID)
	if err != nil {
		slog.Error("razorpay subscription create failed", "garage", garageID, "err", err)
		httputil.Error(w, 502, "internal", "could not start checkout, please try again")
		return
	}
	if err := s.Store.SetProviderSubscription(r.Context(), garageID, sub.ID, req.Plan); err != nil {
		if errors.Is(err, store.ErrConflict) {
			httputil.Error(w, 409, "conflict", "this garage already has a subscription")
			return
		}
		httputil.Error(w, 500, "internal", "could not save subscription")
		return
	}
	httputil.JSON(w, 200, map[string]any{
		"configured": true, "key_id": s.Config.RazorpayKeyID,
		"plan_id": planID, "plan": req.Plan,
		"subscription_id": sub.ID, "short_url": sub.ShortURL,
	})
}

type razorpaySubscription struct {
	ID       string `json:"id"`
	ShortURL string `json:"short_url"`
}

func (s *Server) createRazorpaySubscription(ctx context.Context, planID string, totalCount int, garageID string) (razorpaySubscription, error) {
	body, _ := json.Marshal(map[string]any{
		"plan_id": planID, "total_count": totalCount, "customer_notify": 1,
		"notes": map[string]string{"garage_id": garageID},
	})
	base := s.Config.RazorpayAPIBase
	if base == "" {
		base = "https://api.razorpay.com"
	}
	req, err := http.NewRequestWithContext(ctx, "POST", base+"/v1/subscriptions", bytes.NewReader(body))
	if err != nil {
		return razorpaySubscription{}, err
	}
	req.SetBasicAuth(s.Config.RazorpayKeyID, s.Config.RazorpayKeySecret)
	req.Header.Set("Content-Type", "application/json")
	res, err := (&http.Client{Timeout: 15 * time.Second}).Do(req)
	if err != nil {
		return razorpaySubscription{}, err
	}
	defer res.Body.Close()
	raw, _ := io.ReadAll(io.LimitReader(res.Body, 1<<20))
	if res.StatusCode/100 != 2 {
		return razorpaySubscription{}, fmt.Errorf("razorpay status %d: %s", res.StatusCode, raw)
	}
	var sub razorpaySubscription
	if err := json.Unmarshal(raw, &sub); err != nil || sub.ID == "" || sub.ShortURL == "" {
		return razorpaySubscription{}, fmt.Errorf("unexpected razorpay response: %s", raw)
	}
	return sub, nil
}

// POST /api/billing/webhooks/razorpay — public, HMAC-verified, idempotent.
func (s *Server) razorpayWebhook(w http.ResponseWriter, r *http.Request) {
	raw, err := io.ReadAll(http.MaxBytesReader(w, r.Body, 1<<20))
	if err != nil {
		httputil.Error(w, 400, "invalid_request", "body too large")
		return
	}
	// Fail closed: without the webhook secret no signature can be verified,
	// so unsigned requests must never flip subscriptions to active.
	if s.Config.RazorpayWebhookSecret == "" {
		httputil.Error(w, 503, "internal", "webhook not configured")
		return
	}
	mac := hmac.New(sha256.New, []byte(s.Config.RazorpayWebhookSecret))
	mac.Write(raw)
	want := hex.EncodeToString(mac.Sum(nil))
	if !hmac.Equal([]byte(want), []byte(r.Header.Get("X-Razorpay-Signature"))) {
		httputil.Error(w, 401, "unauthorized", "bad webhook signature")
		return
	}
	var evt struct {
		ID      string `json:"id"`
		Event   string `json:"event"`
		Payload struct {
			Subscription struct {
				ID     string `json:"id"`
				Status string `json:"status"`
				Notes  struct {
					GarageID string `json:"garage_id"`
				} `json:"notes"`
			} `json:"subscription"`
			Payment struct {
				SubscriptionID string `json:"subscription_id"`
			} `json:"payment"`
		} `json:"payload"`
	}
	// Razorpay nests under payload.subscription.entity; accept both shapes.
	var generic map[string]any
	_ = json.Unmarshal(raw, &generic)
	_ = json.Unmarshal(raw, &evt)
	if evt.ID == "" {
		if v, _ := generic["id"].(string); v != "" {
			evt.ID = v
		}
	}
	if evt.Event == "" {
		if v, _ := generic["event"].(string); v != "" {
			evt.Event = v
		}
	}
	garageID := evt.Payload.Subscription.Notes.GarageID
	if garageID == "" {
		// Real Razorpay shape: payload.subscription.entity.{id, notes}.
		if p, ok := generic["payload"].(map[string]any); ok {
			if sub, ok := p["subscription"].(map[string]any); ok {
				if ent, ok := sub["entity"].(map[string]any); ok {
					if notes, ok := ent["notes"].(map[string]any); ok {
						garageID, _ = notes["garage_id"].(string)
					}
					if evt.Payload.Subscription.ID == "" {
						evt.Payload.Subscription.ID, _ = ent["id"].(string)
					}
				}
			}
			// payment.* events reference the subscription, not the garage:
			// resolve via the stored provider subscription id.
			if garageID == "" {
				if pay, ok := p["payment"].(map[string]any); ok {
					if ent, ok := pay["entity"].(map[string]any); ok {
						if subID, _ := ent["subscription_id"].(string); subID != "" {
							if gid, err := s.Store.GarageIDByProviderSubscription(r.Context(), subID); err == nil {
								garageID = gid
								evt.Payload.Subscription.ID = subID
							}
						}
					}
				}
			}
		}
	}
	if evt.ID == "" {
		httputil.Error(w, 400, "invalid_request", "missing event id")
		return
	}
	inserted, err := s.Store.RecordSubscriptionEvent(r.Context(), garageID, "razorpay", evt.ID, evt.Event, string(raw))
	if err != nil {
		httputil.Error(w, 500, "internal", "could not record event")
		return
	}
	if !inserted || garageID == "" {
		httputil.JSON(w, 200, map[string]string{"status": "ok"})
		return
	}
	entityStatus := evt.Payload.Subscription.Status
	if entityStatus == "" {
		entityStatus = razorpayEntityStatus(generic)
	}
	status, apply := razorpayTargetStatus(evt.Event, entityStatus)
	if apply {
		sub, subErr := s.Store.SubscriptionByGarage(r.Context(), garageID)
		// A failed payment must not pull a cancelled or admin-suspended
		// garage back to past_due. A newer charge still clears suspension.
		if subErr == nil && (sub.Status == "cancelled" || sub.Status == "suspended") &&
			(evt.Event == "payment.failed" || evt.Event == "subscription.halted" || evt.Event == "subscription.paused" || status != "active") {
			apply = false
		}
		if apply && subErr == nil {
			if created := eventCreatedAt(generic); !created.IsZero() {
				changedAt, atErr := s.Store.SubscriptionStatusChangedAt(r.Context(), garageID)
				if atErr == nil && !created.After(changedAt) {
					apply = false
				}
			}
		}
	}
	if apply {
		if err := s.Store.UpdateSubscriptionStatus(r.Context(), garageID, status, evt.Payload.Subscription.ID, ""); err != nil {
			_ = s.Store.DeleteSubscriptionEvent(r.Context(), evt.ID)
			httputil.Error(w, 500, "internal", "could not update subscription")
			return
		}
		switch evt.Event {
		case "subscription.activated", "subscription.resumed":
			s.notifyGarage(garageID, "Subscription active", "Thanks! Your NT Garage subscription is now active.", map[string]string{"type": "billing"})
		case "payment.failed", "subscription.halted":
			s.notifyGarage(garageID, "Payment failed", "We couldn't renew your NT Garage subscription. Please update your payment method.", map[string]string{"type": "billing"})
		}
	}
	httputil.JSON(w, 200, map[string]string{"status": "ok"})
}

// razorpayEntityStatus reads payload.subscription.entity.status.
func razorpayEntityStatus(generic map[string]any) string {
	payload, _ := generic["payload"].(map[string]any)
	sub, _ := payload["subscription"].(map[string]any)
	if ent, ok := sub["entity"].(map[string]any); ok {
		if st, ok := ent["status"].(string); ok {
			return st
		}
	}
	st, _ := sub["status"].(string)
	return st
}

// eventCreatedAt reads the unix timestamp Razorpay puts on the event.
func eventCreatedAt(generic map[string]any) time.Time {
	switch v := generic["created_at"].(type) {
	case float64:
		if v <= 0 {
			return time.Time{}
		}
		return time.Unix(int64(v), 0)
	default:
		return time.Time{}
	}
}

// razorpayTargetStatus maps a subscription entity status, then the event
// name. created and authenticated leave the stored status alone.
func razorpayTargetStatus(event, entityStatus string) (string, bool) {
	switch entityStatus {
	case "active":
		return "active", true
	case "halted", "pending", "paused":
		return "past_due", true
	case "cancelled", "completed", "expired":
		return "cancelled", true
	case "created", "authenticated":
		return "", false
	}
	switch event {
	case "subscription.activated", "subscription.charged", "subscription.resumed":
		return "active", true
	case "subscription.halted", "subscription.paused", "payment.failed":
		return "past_due", true
	case "subscription.cancelled", "subscription.completed":
		return "cancelled", true
	default:
		return "", false
	}
}

// POST /api/garages/{garageId}/billing/cancel (owner) → mark cancelled.
func (s *Server) cancelBilling(w http.ResponseWriter, r *http.Request) {
	garageID := auth.GarageID(r.Context())
	if auth.Role(r.Context()) != "owner" {
		httputil.Error(w, 403, "forbidden", "owner only")
		return
	}
	sub, err := s.Store.SubscriptionByGarage(r.Context(), garageID)
	if err != nil {
		httputil.Error(w, 500, "internal", "could not load subscription")
		return
	}
	if s.Store.Free.On(time.Now()) && sub.Status != "active" {
		httputil.Error(w, 400, "invalid_request", free.Message)
		return
	}
	// App Store subscriptions can only be cancelled by the user in Apple's
	// settings; Apple's notification then updates the status here.
	if sub.Provider == "apple" && sub.ProviderSubscription != "" {
		httputil.Error(w, 400, "invalid_request", "cancel this subscription in your Apple ID settings")
		return
	}
	_ = s.Store.UpdateSubscriptionStatus(r.Context(), garageID, "cancelled", sub.ProviderSubscription, sub.PlanCode)
	s.Store.Audit(r.Context(), garageID, auth.UserID(r.Context()), "billing.cancel", "subscription", sub.ID, nil)
	httputil.JSON(w, 200, map[string]string{"status": "cancelled"})
}

// GET /api/admin/garages + POST suspend/unsuspend + GET metrics (superadmin).
func (s *Server) adminGarages(w http.ResponseWriter, r *http.Request) {
	limit, offset, _ := pageParams(r)
	if limit == 0 {
		limit = 50
	}
	rows, err := s.Store.Pool.Query(r.Context(),
		`SELECT id, name, plan_tier, subscription_status, trial_ends_at, suspended_at, created_at
		 FROM garages ORDER BY created_at DESC LIMIT $1 OFFSET $2`, limit, offset)
	if err != nil {
		httputil.Error(w, 500, "internal", "could not list garages")
		return
	}
	defer rows.Close()
	type g struct {
		ID, Name, Plan, Status string
		TrialEndsAt            any
		SuspendedAt            any
		CreatedAt              any
	}
	var out []g
	for rows.Next() {
		var x g
		if err := rows.Scan(&x.ID, &x.Name, &x.Plan, &x.Status, &x.TrialEndsAt, &x.SuspendedAt, &x.CreatedAt); err != nil {
			httputil.Error(w, 500, "internal", "could not scan garages")
			return
		}
		out = append(out, x)
	}
	if out == nil {
		out = []g{}
	}
	httputil.JSON(w, 200, map[string]any{"items": out, "limit": limit, "offset": offset})
}

func (s *Server) adminSuspend(w http.ResponseWriter, r *http.Request) {
	id := chi.URLParam(r, "garageId")
	if _, err := parseID(id); err != nil {
		httputil.Error(w, 404, "not_found", "garage not found")
		return
	}
	if err := s.Store.SuspendGarage(r.Context(), id, true); err != nil {
		httputil.Error(w, 500, "internal", "could not suspend")
		return
	}
	s.Store.Audit(r.Context(), id, auth.UserID(r.Context()), "admin.suspend", "garage", id, nil)
	httputil.JSON(w, 200, map[string]string{"status": "suspended"})
}

func (s *Server) adminUnsuspend(w http.ResponseWriter, r *http.Request) {
	id := chi.URLParam(r, "garageId")
	if _, err := parseID(id); err != nil {
		httputil.Error(w, 404, "not_found", "garage not found")
		return
	}
	if err := s.Store.SuspendGarage(r.Context(), id, false); err != nil {
		httputil.Error(w, 500, "internal", "could not unsuspend")
		return
	}
	s.Store.Audit(r.Context(), id, auth.UserID(r.Context()), "admin.unsuspend", "garage", id, nil)
	httputil.JSON(w, 200, map[string]string{"status": "active"})
}

func (s *Server) adminMetrics(w http.ResponseWriter, r *http.Request) {
	var total, trialing, active, pastDue, suspended int
	_ = s.Store.Pool.QueryRow(r.Context(),
		`SELECT COUNT(*),
		 COUNT(*) FILTER (WHERE subscription_status='trialing'),
		 COUNT(*) FILTER (WHERE subscription_status='active'),
		 COUNT(*) FILTER (WHERE subscription_status='past_due'),
		 COUNT(*) FILTER (WHERE subscription_status='suspended')
		 FROM garages`).Scan(&total, &trialing, &active, &pastDue, &suspended)
	httputil.JSON(w, 200, map[string]any{
		"garages_total": total, "trialing": trialing, "active": active,
		"past_due": pastDue, "suspended": suspended,
	})
}

func (s *Server) adminAudit(w http.ResponseWriter, r *http.Request) {
	limit, offset, _ := pageParams(r)
	if limit == 0 {
		limit = 50
	}
	garage := r.URL.Query().Get("garage_id")
	q := `SELECT id, garage_id, actor_id, action, entity, entity_id, created_at FROM audit_log ORDER BY created_at DESC LIMIT $1 OFFSET $2`
	args := []any{limit, offset}
	if garage != "" {
		if _, err := parseID(garage); err != nil {
			httputil.Error(w, 400, "invalid_request", "invalid garage_id")
			return
		}
		q = `SELECT id, garage_id, actor_id, action, entity, entity_id, created_at FROM audit_log WHERE garage_id=$3 ORDER BY created_at DESC LIMIT $1 OFFSET $2`
		args = append(args, garage)
	}
	dbRows, err := s.Store.Pool.Query(r.Context(), q, args...)
	if err != nil {
		httputil.Error(w, 500, "internal", "could not load audit")
		return
	}
	defer dbRows.Close()
	var out []map[string]any
	for dbRows.Next() {
		var id, gid, aid, action, entity, eid any
		var at any
		if err := dbRows.Scan(&id, &gid, &aid, &action, &entity, &eid, &at); err != nil {
			httputil.Error(w, 500, "internal", "could not scan audit")
			return
		}
		out = append(out, map[string]any{"id": id, "garage_id": gid, "actor_id": aid,
			"action": action, "entity": entity, "entity_id": eid, "created_at": at})
	}
	if out == nil {
		out = []map[string]any{}
	}
	httputil.JSON(w, 200, map[string]any{"items": out})
}
