package api

import (
	"bytes"
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"net/url"
	"strings"
	"time"

	"errors"

	"github.com/go-chi/chi/v5"

	"garage-backend/internal/auth"
	"garage-backend/internal/free"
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
	status := sub.Status
	accessUntil := sub.PaidUntil()
	if accessUntil != nil {
		// Versions that predate access_until would say access has stopped.
		status = "active"
	}
	out := map[string]any{
		"plan_tier": sub.PlanCode, "status": status, "access_until": accessUntil,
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
		// subscription_status stays the garage's own: a failed renewal can still
		// be cancelled.
		out["status"], out["trial_ends_at"] = "active", nil
		if end := s.Store.Free.End(); end != nil {
			out["status"], out["trial_ends_at"] = "trialing", *end
			if sub.Status == "trialing" && sub.TrialEndsAt.After(*end) {
				out["trial_ends_at"] = sub.TrialEndsAt
			}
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
	prev, err := s.Store.SubscriptionByGarage(r.Context(), garageID)
	if err != nil {
		httputil.Error(w, 500, "internal", "could not load subscription")
		return
	}
	if !prev.CanStartCheckout() {
		httputil.Error(w, 409, "conflict", "this garage already has a subscription")
		return
	}
	// Finish even if the app disconnects: a payment page nobody recorded could
	// still be paid.
	ctx := context.WithoutCancel(r.Context())
	var sub razorpaySubscription
	replaces := "" // an unpaid checkout for the other plan
	if prev.Provider == "razorpay" && prev.ProviderSubscription != "" {
		old, err := s.fetchRazorpaySubscription(ctx, prev.ProviderSubscription)
		switch {
		case err != nil:
			slog.Error("razorpay subscription check failed", "garage", garageID, "subscription", prev.ProviderSubscription, "err", err)
			httputil.Error(w, 502, "internal", "could not start checkout, please try again")
			return
		case old.over():
		case old.Status != "created":
			// Paid, but the webhook is still on its way, or marked cancelled
			// here while Razorpay goes on charging.
			httputil.Error(w, 409, "conflict", "this garage already has a subscription. If you just paid, it shows here in a few minutes")
			return
		case old.PlanID == planID && old.ShortURL != "":
			sub = old // the same page again, so it can't be paid twice
		default:
			replaces = old.ID
		}
	}
	if sub.ID == "" {
		sub, err = s.createRazorpaySubscription(ctx, planID, totalCount, garageID)
		if err != nil {
			slog.Error("razorpay subscription create failed", "garage", garageID, "err", err)
			httputil.Error(w, 502, "internal", "could not start checkout, please try again")
			return
		}
		if err := s.Store.SetProviderSubscription(ctx, prev, sub.ID, req.Plan); err != nil {
			// The customer never sees this page, so close it again.
			s.closeCheckout(ctx, garageID, sub.ID)
			if errors.Is(err, store.ErrConflict) {
				httputil.Error(w, 409, "conflict", "another checkout was just started for this garage, please try again")
				return
			}
			httputil.Error(w, 500, "internal", "could not save subscription")
			return
		}
		if replaces != "" {
			s.closeCheckout(ctx, garageID, replaces)
		}
	}
	httputil.JSON(w, 200, map[string]any{
		"configured": true, "key_id": s.Config.RazorpayKeyID,
		"plan_id": planID, "plan": req.Plan,
		"subscription_id": sub.ID, "short_url": sub.ShortURL,
	})
}

type razorpaySubscription struct {
	ID         string `json:"id"`
	PlanID     string `json:"plan_id"`
	Status     string `json:"status"`
	CurrentEnd int64  `json:"current_end"`
	ShortURL   string `json:"short_url"`
}

// over reports whether Razorpay will never charge the subscription again.
func (r razorpaySubscription) over() bool {
	return r.Status == "cancelled" || r.Status == "completed" || r.Status == "expired"
}

// closeCheckout ends a checkout that must not be paid any more. If that fails
// and the page is paid after all, keepOneSubscription ends the extra one.
func (s *Server) closeCheckout(ctx context.Context, garageID, subID string) {
	if _, _, err := s.stopRazorpaySubscription(ctx, subID); err != nil {
		slog.Error("unpaid razorpay checkout not closed", "garage", garageID, "subscription", subID, "err", err)
	}
}

// errUnknownAtRazorpay means that Razorpay has no such subscription.
var errUnknownAtRazorpay = errors.New("razorpay does not know this id")

// fetchRazorpaySubscription loads a subscription. One that does not exist
// counts as expired, but only for a live key: a test key does not see live
// subscriptions, which may still be charging.
func (s *Server) fetchRazorpaySubscription(ctx context.Context, subID string) (razorpaySubscription, error) {
	return s.callRazorpaySubscription(ctx, subID, "GET", "", nil)
}

func (s *Server) callRazorpaySubscription(ctx context.Context, subID, method, action string, payload any) (razorpaySubscription, error) {
	raw, err := s.razorpay(ctx, method, "/v1/subscriptions/"+url.PathEscape(subID)+action, payload)
	if errors.Is(err, errUnknownAtRazorpay) && strings.HasPrefix(s.Config.RazorpayKeyID, "rzp_live_") {
		slog.Error("subscription unknown to razorpay, treated as ended: if it was made in another razorpay account, cancel it there",
			"subscription", subID)
		return razorpaySubscription{ID: subID, Status: "expired"}, nil
	}
	if err != nil {
		return razorpaySubscription{}, err
	}
	var sub razorpaySubscription
	if err := json.Unmarshal(raw, &sub); err != nil || sub.ID != subID {
		return razorpaySubscription{}, fmt.Errorf("unexpected razorpay response: %s", raw)
	}
	return sub, nil
}

func (s *Server) createRazorpaySubscription(ctx context.Context, planID string, totalCount int, garageID string) (razorpaySubscription, error) {
	raw, err := s.razorpay(ctx, "POST", "/v1/subscriptions", map[string]any{
		"plan_id": planID, "total_count": totalCount, "customer_notify": 1,
		"notes": map[string]string{"garage_id": garageID},
	})
	if err != nil {
		return razorpaySubscription{}, err
	}
	var sub razorpaySubscription
	if err := json.Unmarshal(raw, &sub); err != nil || sub.ID == "" || sub.ShortURL == "" {
		return razorpaySubscription{}, fmt.Errorf("unexpected razorpay response: %s", raw)
	}
	return sub, nil
}

// razorpay calls the Razorpay API and returns the body of a 2xx response.
func (s *Server) razorpay(ctx context.Context, method, path string, payload any) ([]byte, error) {
	var body io.Reader
	if payload != nil {
		b, err := json.Marshal(payload)
		if err != nil {
			return nil, err
		}
		body = bytes.NewReader(b)
	}
	base := s.Config.RazorpayAPIBase
	if base == "" {
		base = "https://api.razorpay.com"
	}
	req, err := http.NewRequestWithContext(ctx, method, base+path, body)
	if err != nil {
		return nil, err
	}
	req.SetBasicAuth(s.Config.RazorpayKeyID, s.Config.RazorpayKeySecret)
	req.Header.Set("Content-Type", "application/json")
	res, err := (&http.Client{Timeout: 15 * time.Second}).Do(req)
	if err != nil {
		return nil, err
	}
	defer res.Body.Close()
	raw, err := io.ReadAll(io.LimitReader(res.Body, 1<<20))
	if err != nil {
		return nil, err
	}
	if res.StatusCode == 400 {
		var body struct {
			Error struct {
				Description string `json:"description"`
			} `json:"error"`
		}
		_ = json.Unmarshal(raw, &body)
		if strings.Contains(strings.ToLower(body.Error.Description), "does not exist") {
			return nil, fmt.Errorf("%w: %s", errUnknownAtRazorpay, raw)
		}
	}
	if res.StatusCode/100 != 2 {
		return nil, fmt.Errorf("razorpay status %d: %s", res.StatusCode, raw)
	}
	return raw, nil
}

// stopRazorpaySubscription cancels the subscription at Razorpay at once, so
// that no further charge can happen. Cancelling at the end of the cycle is not
// used: Razorpay refuses it before the first and in the last cycle. It returns
// the end of the current billing cycle (zero if none) and whether Razorpay had
// already ended the subscription. It only succeeds once Razorpay has confirmed
// that the subscription is over.
func (s *Server) stopRazorpaySubscription(ctx context.Context, subID string) (cycleEnd time.Time, alreadyOver bool, err error) {
	before, err := s.fetchRazorpaySubscription(ctx, subID)
	if err != nil {
		return time.Time{}, false, err
	}
	if before.CurrentEnd > 0 {
		cycleEnd = time.Unix(before.CurrentEnd, 0)
	}
	if before.over() {
		return cycleEnd, true, nil
	}
	after, err := s.callRazorpaySubscription(ctx, subID, "POST", "/cancel", map[string]any{"cancel_at_cycle_end": false})
	if err != nil || !after.over() {
		// The answer may have been lost, or a second tap got there first.
		now, getErr := s.fetchRazorpaySubscription(ctx, subID)
		if getErr == nil && now.Status == "created" {
			// Never authorised by the customer, so Razorpay cannot charge it.
			return time.Time{}, false, nil
		}
		if getErr != nil || !now.over() {
			return time.Time{}, false, fmt.Errorf("razorpay did not cancel (status %q): %w", now.Status, errors.Join(err, getErr))
		}
	}
	return cycleEnd, false, nil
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
	// Razorpay sends the event ID only in this header, and repeats it on every
	// retry; the body "id" is a fallback for payloads that carry one.
	if v := r.Header.Get("X-Razorpay-Event-Id"); v != "" {
		evt.ID = v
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
	entityStatus := evt.Payload.Subscription.Status
	if entityStatus == "" {
		entityStatus = razorpayEntityStatus(generic)
	}
	status, apply := razorpayTargetStatus(evt.Event, entityStatus)
	// Razorpay still reports on a garage after its owner's account is deleted.
	// Accept that, or it retries and in the end switches the webhook off.
	if garageID != "" {
		exists, err := s.Store.GarageExists(r.Context(), garageID)
		if err != nil {
			httputil.Error(w, 500, "internal", "could not load garage")
			return
		}
		if !exists {
			if apply && status != "cancelled" {
				slog.Error("razorpay subscription is live for a garage that does not exist: cancel and refund it in the Razorpay dashboard",
					"garage", garageID, "subscription", evt.Payload.Subscription.ID, "event", evt.Event)
			}
			garageID = ""
		}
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
	wasActive, plan := false, ""
	if apply {
		sub, subErr := s.Store.SubscriptionByGarage(r.Context(), garageID)
		wasActive = subErr == nil && sub.Status == "active"
		// An old checkout page was paid after the garage moved to the App Store.
		// Linking it would charge the garage twice, so end it instead.
		if oldID := evt.Payload.Subscription.ID; subErr == nil && status == "active" && sub.Provider == "apple" &&
			sub.ProviderSubscription != "" && oldID != "" && oldID != sub.ProviderSubscription {
			apply = false
			_, alreadyOver, err := s.stopRazorpaySubscription(context.WithoutCancel(r.Context()), oldID)
			if err != nil {
				slog.Error("razorpay subscription of an app store garage not stopped", "garage", garageID, "subscription", oldID, "err", err)
				_ = s.Store.DeleteSubscriptionEvent(r.Context(), evt.ID)
				httputil.Error(w, 500, "internal", "could not stop the replaced subscription")
				return
			}
			if !alreadyOver {
				slog.Error("razorpay subscription paid by an app store garage was stopped: refund it in the Razorpay dashboard",
					"garage", garageID, "subscription", oldID)
			}
		}
		// Two checkout pages were paid, or an old one was: only one
		// subscription may go on charging the garage.
		chosen := false
		if subErr == nil && apply && status == "active" && sub.Provider == "razorpay" && s.Config.RazorpayKeySecret != "" &&
			sub.ProviderSubscription != "" && evt.Payload.Subscription.ID != "" && evt.Payload.Subscription.ID != sub.ProviderSubscription {
			chosen, plan, err = s.keepOneSubscription(context.WithoutCancel(r.Context()), sub, evt.Payload.Subscription.ID)
			if err != nil {
				slog.Error("second razorpay subscription not settled, will retry", "garage", garageID,
					"linked", sub.ProviderSubscription, "paid", evt.Payload.Subscription.ID, "err", err)
				_ = s.Store.DeleteSubscriptionEvent(r.Context(), evt.ID)
				httputil.Error(w, 500, "internal", "could not settle the second subscription")
				return
			}
			apply = chosen
		}
		// A failed payment must not pull a cancelled or admin-suspended
		// garage back to past_due. A newer charge still clears suspension.
		if subErr == nil && (sub.Status == "cancelled" || sub.Status == "suspended") &&
			(evt.Event == "payment.failed" || evt.Event == "subscription.halted" || evt.Event == "subscription.paused" || status != "active") {
			apply = false
		}
		// A checkout that was never paid does not end the trial.
		if subErr == nil && sub.Status == "trialing" && status == "cancelled" {
			apply = false
			if err := s.Store.UnlinkTrialSubscription(r.Context(), garageID, evt.Payload.Subscription.ID); err != nil {
				_ = s.Store.DeleteSubscriptionEvent(r.Context(), evt.ID)
				httputil.Error(w, 500, "internal", "could not update subscription")
				return
			}
		}
		// Events of an earlier subscription must not end the one that
		// replaced it.
		if subErr == nil && status != "active" && sub.ProviderSubscription != "" &&
			evt.Payload.Subscription.ID != "" && evt.Payload.Subscription.ID != sub.ProviderSubscription {
			apply = false
		}
		if apply && !chosen && subErr == nil {
			if created := eventCreatedAt(generic); !created.IsZero() {
				changedAt, atErr := s.Store.SubscriptionStatusChangedAt(r.Context(), garageID)
				if atErr == nil && !created.After(changedAt) {
					apply = false
				}
			}
		}
	}
	if apply {
		var err error
		if status == "cancelled" {
			// Ended at Razorpay, for example from its dashboard: a garage whose
			// last payment went through keeps the period it paid for.
			var paidUntil *time.Time
			if end := razorpayCurrentEnd(generic); wasActive && end.After(time.Now()) {
				paidUntil = &end
			}
			err = s.Store.CancelSubscription(r.Context(), garageID, paidUntil)
		} else {
			err = s.Store.UpdateSubscriptionStatus(r.Context(), garageID, status, evt.Payload.Subscription.ID, plan)
		}
		if err != nil {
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

// keepOneSubscription settles a payment on paidID while the garage is linked to
// another Razorpay subscription. If the linked one is already being paid, paidID
// is ended. Otherwise the linked one is ended and take is true: paidID is the
// garage's subscription from now on, for the returned plan. Both are looked up at
// Razorpay, because events can arrive late and out of order.
func (s *Server) keepOneSubscription(ctx context.Context, linked store.Subscription, paidID string) (take bool, plan string, err error) {
	paid, err := s.fetchRazorpaySubscription(ctx, paidID)
	if err != nil {
		return false, "", err
	}
	if paid.Status != "active" {
		if paid.over() {
			slog.Error("razorpay subscription was paid but has ended: check in the Razorpay dashboard whether to refund it",
				"garage", linked.GarageID, "subscription", paidID)
		}
		return false, "", nil
	}
	current, err := s.fetchRazorpaySubscription(ctx, linked.ProviderSubscription)
	if err != nil {
		return false, "", err
	}
	if current.Status == "active" {
		if _, _, err := s.stopRazorpaySubscription(ctx, paidID); err != nil {
			return false, "", err
		}
		slog.Error("garage paid for two razorpay subscriptions, the extra one was stopped: refund it in the Razorpay dashboard",
			"garage", linked.GarageID, "kept", linked.ProviderSubscription, "stopped", paidID)
		return false, "", nil
	}
	if _, _, err := s.stopRazorpaySubscription(ctx, linked.ProviderSubscription); err != nil {
		return false, "", err
	}
	switch paid.PlanID {
	case s.Config.RazorpayPlanMonthly:
		plan = "monthly"
	case s.Config.RazorpayPlanYearly:
		plan = "yearly"
	}
	return true, plan, nil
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

// razorpayCurrentEnd reads payload.subscription.entity.current_end, the end of
// the billing cycle.
func razorpayCurrentEnd(generic map[string]any) time.Time {
	payload, _ := generic["payload"].(map[string]any)
	sub, _ := payload["subscription"].(map[string]any)
	ent, _ := sub["entity"].(map[string]any)
	if v, _ := ent["current_end"].(float64); v > 0 {
		return time.Unix(int64(v), 0)
	}
	return time.Time{}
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

// errStillCharging means Razorpay has not confirmed that a subscription ended.
var errStillCharging = errors.New("razorpay subscription not stopped")

// stopBilling ends a garage's Razorpay subscription and saves that. It returns
// until when the garage has paid, nil if it has not, and whether Razorpay still
// had a subscription to end. App Store subscriptions are not handled here.
func (s *Server) stopBilling(ctx context.Context, sub store.Subscription) (accessUntil *time.Time, stopped bool, err error) {
	accessUntil = sub.PaidUntil()
	if sub.ProviderSubscription != "" {
		cycleEnd, alreadyOver, err := s.stopRazorpaySubscription(ctx, sub.ProviderSubscription)
		if err != nil {
			return nil, false, fmt.Errorf("%w: %w", errStillCharging, err)
		}
		stopped = !alreadyOver
		// A garage marked cancelled here while Razorpay kept charging has paid
		// for the current cycle too.
		paid := sub.Status == "active" || (sub.Status == "cancelled" && !alreadyOver)
		if paid && cycleEnd.After(time.Now()) {
			accessUntil = &cycleEnd
		}
	}
	// Cancelling must not lift a suspension set by an admin.
	if sub.Status != "suspended" {
		if err := s.Store.CancelSubscription(ctx, sub.GarageID, accessUntil); err != nil {
			return nil, stopped, err
		}
	}
	return accessUntil, stopped, nil
}

// stopChargesForDeletion ends the Razorpay subscription of every garage that
// goes away with this user's account. Garages with another owner keep theirs.
// It is safe to repeat. stopped tells whether a subscription was ended now.
func (s *Server) stopChargesForDeletion(ctx context.Context, userID string) (stopped bool, err error) {
	subs, err := s.Store.RazorpaySubscriptionsOwnedOnlyBy(ctx, userID)
	if err != nil {
		return false, err
	}
	var errs []error
	for _, sub := range subs {
		var one bool
		var err error
		if sub.Status == "trialing" {
			// Checkout was opened but never paid. The trial goes on if the
			// owner keeps the account, and they can subscribe again.
			_, _, err = s.stopRazorpaySubscription(ctx, sub.ProviderSubscription)
			if err == nil {
				err = s.Store.UnlinkTrialSubscription(ctx, sub.GarageID, sub.ProviderSubscription)
			}
		} else {
			_, one, err = s.stopBilling(ctx, sub)
		}
		stopped = stopped || one
		if err != nil {
			errs = append(errs, fmt.Errorf("garage %s, subscription %s: %w", sub.GarageID, sub.ProviderSubscription, err))
		} else if one {
			s.Store.Audit(ctx, sub.GarageID, userID, "billing.cancel", "subscription", sub.ID, nil)
		}
	}
	return stopped, errors.Join(errs...)
}

// POST /api/garages/{garageId}/billing/cancel (owner) → stops the
// charges at Razorpay, then marks the garage cancelled. Paid time is kept.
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
	// Installed apps show the cancel button to free garages too. One whose
	// renewal failed does have a subscription to stop.
	if s.Store.Free.On(time.Now()) && (sub.ProviderSubscription == "" || sub.Status == "trialing") {
		httputil.Error(w, 400, "invalid_request", free.Message)
		return
	}
	// App Store subscriptions can only be cancelled by the user in Apple's
	// settings; Apple's notification then updates the status here.
	if sub.Provider == "apple" && sub.ProviderSubscription != "" {
		httputil.Error(w, 400, "invalid_request", "cancel this subscription in your Apple ID settings")
		return
	}
	// Finish even if the app disconnects: Razorpay and our copy must agree.
	ctx := context.WithoutCancel(r.Context())
	accessUntil, _, err := s.stopBilling(ctx, sub)
	if errors.Is(err, errStillCharging) {
		slog.Error("razorpay subscription cancel failed", "garage", garageID, "subscription", sub.ProviderSubscription, "err", err)
		httputil.Error(w, 502, "internal", "could not cancel the subscription, so it is still active. Please try again or contact support")
		return
	}
	if err != nil {
		slog.Error("cancelled at razorpay but not saved", "garage", garageID, "err", err)
		httputil.Error(w, 500, "internal", "could not save the cancellation, please try again")
		return
	}
	s.Store.Audit(ctx, garageID, auth.UserID(ctx), "billing.cancel", "subscription", sub.ID, nil)
	httputil.JSON(w, 200, map[string]any{"status": "cancelled", "access_until": accessUntil})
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
