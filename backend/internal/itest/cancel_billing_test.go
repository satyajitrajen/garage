package itest

import (
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"garage-backend/internal/api"
	"garage-backend/internal/auth"
	"garage-backend/internal/config"
	"garage-backend/internal/free"
)

// fakeRazorpay is one subscription that behaves as Razorpay documents it.
type fakeRazorpay struct {
	status   string
	end      time.Time
	cancels  int
	down     bool // every call fails
	loseBody bool // cancels, but the answer is an error
	refuse   bool // does not cancel
}

func (f *fakeRazorpay) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	if u, p, ok := r.BasicAuth(); !ok || u != "rzp_key" || p != "rzp_secret" {
		w.WriteHeader(401)
		return
	}
	if f.down {
		w.WriteHeader(500)
		return
	}
	switch r.Method + " " + r.URL.Path {
	case "GET /v1/subscriptions/sub_c":
	case "POST /v1/subscriptions/sub_c/cancel":
		var body map[string]any
		_ = json.NewDecoder(r.Body).Decode(&body)
		if f.refuse || body["cancel_at_cycle_end"] != false || f.status == "cancelled" {
			w.WriteHeader(400)
			return
		}
		f.cancels++
		f.status = "cancelled"
		if f.loseBody {
			w.WriteHeader(504)
			return
		}
	default:
		w.WriteHeader(404)
		return
	}
	fmt.Fprintf(w, `{"id":"sub_c","status":%q,"current_end":%d}`, f.status, f.end.Unix())
}

func TestCancelStopsRazorpay(t *testing.T) {
	truncate(t)
	fake := &fakeRazorpay{}
	rzp := httptest.NewServer(fake)
	defer rzp.Close()
	orig := ts
	ts = httptest.NewServer(api.NewRouter(&api.Server{
		Store:  apiStore,
		Issuer: auth.NewTokenIssuer("test-secret-16-chars"),
		Config: config.Config{
			RazorpayKeyID: "rzp_key", RazorpayKeySecret: "rzp_secret",
			RazorpayWebhookSecret: webhookSecret, RazorpayAPIBase: rzp.URL,
		},
	}))
	defer func() { ts.Close(); ts = orig }()

	owner := registerOwner(t, "cancel")
	tok, gid := owner.AccessToken, owner.Memberships[0].GarageID
	end := time.Now().AddDate(0, 0, 12).Truncate(time.Second)

	start := func(ours, theirs string) {
		t.Helper()
		*fake = fakeRazorpay{status: theirs, end: end}
		for _, q := range []string{
			`UPDATE garages SET subscription_status=$2, trial_ends_at=now()-interval '30 days',
			 suspended_at=CASE WHEN $2 IN ('cancelled','suspended') THEN now() END WHERE id=$1`,
			`UPDATE subscriptions SET status=$2, plan_code='monthly', provider='razorpay', provider_subscription_id='sub_c',
			 current_period_end=NULL, updated_at=now()-interval '10 days' WHERE garage_id=$1`,
		} {
			if _, err := pool.Exec(ctx, q, gid, ours); err != nil {
				t.Fatal(err)
			}
		}
	}
	cancel := func() (int, *time.Time) {
		t.Helper()
		code, data := doJSON(t, "POST", "/api/garages/"+gid+"/billing/cancel", tok, gid, nil)
		var res struct {
			AccessUntil *time.Time `json:"access_until"`
		}
		_ = json.Unmarshal(data, &res)
		return code, res.AccessUntil
	}
	write := func() int {
		code, _, _ := createCustomer(t, tok, gid, customerBody("C"))
		return code
	}
	stored := func() string {
		t.Helper()
		sub, err := apiStore.SubscriptionByGarage(ctx, gid)
		if err != nil {
			t.Fatal(err)
		}
		return sub.Status
	}

	// Paying garage: Razorpay stops, the paid days stay usable, then it ends.
	start("active", "active")
	code, until := cancel()
	if code != 200 || fake.cancels != 1 || until == nil || !until.Equal(end) {
		t.Fatalf("cancel: %d, razorpay cancels %d, access until %v", code, fake.cancels, until)
	}
	if got := write(); got != 201 {
		t.Errorf("paid days after cancelling: %d", got)
	}
	_, data := doJSON(t, "GET", "/api/garages/"+gid+"/billing", tok, gid, nil)
	if s := string(data); !strings.Contains(s, `"status":"active"`) || !strings.Contains(s, `"subscription_status":"cancelled"`) || strings.Contains(s, `"access_until":null`) {
		t.Errorf("billing after cancelling: %s", s)
	}
	// Razorpay's own notice and a second tap change nothing.
	event := func(id, sub, name, status string) {
		t.Helper()
		code, data := postWebhookEvent(t, id, map[string]any{
			"event": name, "created_at": time.Now().Add(time.Minute).Unix(),
			"payload": map[string]any{"subscription": map[string]any{"entity": map[string]any{
				"id": sub, "status": status, "current_end": end.Unix(),
				"notes": map[string]any{"garage_id": gid},
			}}},
		})
		if code != 200 {
			t.Fatalf("%s: %d %s", id, code, data)
		}
	}
	event("evt_c1", "sub_c", "subscription.cancelled", "cancelled")
	if code, until := cancel(); code != 200 || fake.cancels != 1 || until == nil || !until.Equal(end) {
		t.Errorf("second cancel: %d, %d, %v", code, fake.cancels, until)
	}
	if got := write(); got != 201 {
		t.Errorf("after the second cancel: %d", got)
	}
	if _, err := pool.Exec(ctx, `UPDATE subscriptions SET current_period_end=now()-interval '1 second' WHERE garage_id=$1`, gid); err != nil {
		t.Fatal(err)
	}
	if got := write(); got != 402 {
		t.Errorf("after the paid period: %d", got)
	}

	// Razorpay fails or refuses: never claim it is cancelled.
	start("active", "active")
	fake.down = true
	if code, _ := cancel(); code != 502 || stored() != "active" {
		t.Errorf("razorpay down: %d %s", code, stored())
	}
	fake.down, fake.refuse = false, true
	if code, _ := cancel(); code != 502 || stored() != "active" {
		t.Errorf("razorpay refused: %d %s", code, stored())
	}
	// It cancelled but the answer got lost.
	fake.refuse, fake.loseBody = false, true
	if code, until := cancel(); code != 200 || until == nil || stored() != "cancelled" {
		t.Errorf("lost answer: %d %v %s", code, until, stored())
	}

	// A failed renewal was not paid for, so no days are left.
	start("past_due", "pending")
	if code, until := cancel(); code != 200 || fake.cancels != 1 || until != nil {
		t.Errorf("past due: %d %d %v", code, fake.cancels, until)
	}
	if got := write(); got != 402 {
		t.Errorf("past due after cancelling: %d", got)
	}

	// Cancelled here by the old version while Razorpay kept charging.
	start("cancelled", "active")
	if code, until := cancel(); code != 200 || fake.cancels != 1 || until == nil {
		t.Errorf("old cancellation: %d %d %v", code, fake.cancels, until)
	}

	// An admin's suspension outlives cancelling, but the charges stop.
	start("suspended", "active")
	if code, _ := cancel(); code != 200 || fake.cancels != 1 || stored() != "suspended" {
		t.Errorf("suspended: %d %d %s", code, fake.cancels, stored())
	}

	// Cancelled from Razorpay's dashboard: paid days are kept as well.
	start("active", "active")
	event("evt_c2", "sub_c", "subscription.cancelled", "cancelled")
	if stored() != "cancelled" || write() != 201 {
		t.Errorf("dashboard cancel: %s", stored())
	}
	// The end of an earlier subscription does not touch the current one.
	start("active", "active")
	event("evt_c3", "sub_old", "subscription.cancelled", "cancelled")
	if stored() != "active" {
		t.Errorf("old subscription's event changed the status to %s", stored())
	}

	// The free offer: a failed renewal and a paid plan can still be stopped, but
	// a garage without one has nothing to cancel and keeps its trial.
	apiStore.Free, _ = free.Parse("open")
	defer func() { apiStore.Free = free.Period{} }()
	for _, ours := range []string{"past_due", "active"} {
		start(ours, "active")
		if code, _ := cancel(); code != 200 || fake.cancels != 1 || stored() != "cancelled" {
			t.Errorf("%s in the offer: %d %d %s", ours, code, fake.cancels, stored())
		}
	}
	start("trialing", "created")
	if code, _ := cancel(); code != 400 || fake.cancels != 0 || stored() != "trialing" {
		t.Errorf("trial in the offer: %d %d %s", code, fake.cancels, stored())
	}
}
