package itest

import (
	"encoding/json"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"garage-backend/internal/api"
	"garage-backend/internal/auth"
	"garage-backend/internal/config"
	"garage-backend/internal/free"
	"garage-backend/internal/store"
)

// FREE_UNTIL: an ended trial works again, an admin suspension does not, and nobody can pay.
func TestFreeOffer(t *testing.T) {
	truncate(t)
	owner := registerOwner(t, "free-offer")
	gid := owner.Memberships[0].GarageID
	if _, err := pool.Exec(ctx, `UPDATE garages SET trial_ends_at = now() - interval '9 days' WHERE id=$1`, gid); err != nil {
		t.Fatal(err)
	}
	write := func(name string) int {
		status, _ := doJSON(t, "POST", "/api/customers", owner.AccessToken, gid, customerBody(name))
		return status
	}
	if got := write("Before"); got != 402 {
		t.Fatalf("ended trial without the offer: %d", got)
	}

	st := store.New(pool)
	st.Free, _ = free.Parse("open")
	srv := httptest.NewServer(api.NewRouter(&api.Server{Store: st, Issuer: auth.NewTokenIssuer("test-secret-16-chars"),
		Config: config.Config{RazorpayWebhookSecret: webhookSecret, PlanPriceMonthly: 499,
			RazorpayKeyID: "k", RazorpayKeySecret: "s", RazorpayPlanMonthly: "p", RazorpayAPIBase: "http://127.0.0.1:1"}}))
	defer srv.Close()
	old := ts
	ts = srv
	defer func() { ts = old }()

	billing := func() map[string]any {
		_, data := doJSON(t, "GET", "/api/garages/"+gid+"/billing", owner.AccessToken, gid, nil)
		var b map[string]any
		_ = json.Unmarshal(data, &b)
		return b
	}
	if got := write("During"); got != 201 {
		t.Fatalf("free write: %d", got)
	}
	if status, _ := doJSON(t, "GET", "/api/garages/"+gid+"/doc-numbers/next?kind=jobcard", owner.AccessToken, gid, nil); status != 200 {
		t.Fatalf("free document number: %d", status)
	}
	if b := billing(); b["status"] != "active" || b["is_free"] != true || b["trial_ends_at"] != nil || b["price_monthly"] != 0.0 {
		t.Fatalf("open offer billing: %v", b)
	}
	status, data := doJSON(t, "POST", "/api/garages/"+gid+"/billing/checkout", owner.AccessToken, gid, map[string]string{"plan": "monthly"})
	if status != 200 || !strings.Contains(string(data), free.Message) {
		t.Fatalf("checkout during the offer: %d %s", status, data)
	}
	if status, _ := doJSON(t, "POST", "/api/garages/"+gid+"/billing/cancel", owner.AccessToken, gid, nil); status != 400 {
		t.Fatalf("cancel with no plan: %d", status)
	}
	// 100 invoices a month is the trial's cap; free garages get the paid one.
	if _, err := pool.Exec(ctx, `UPDATE plans SET limits = '{"invoices_per_month": 0, "staff": 1}' WHERE code='yearly'`); err != nil {
		t.Fatal(err)
	}
	if err := st.AssertPlanLimit(ctx, gid, "invoices_per_month"); err != nil {
		t.Fatal(err)
	}
	_, _ = pool.Exec(ctx, `UPDATE plans SET limits = (SELECT limits FROM plans WHERE code='monthly') WHERE code='yearly'`)

	st.Free, _ = free.Parse(time.Now().AddDate(0, 0, 30).Format("2006-01-02"))
	if b := billing(); b["status"] != "trialing" || b["trial_ends_at"] == nil {
		t.Fatalf("dated offer billing: %v", b)
	}
	if err := st.SuspendGarage(ctx, gid, true); err != nil {
		t.Fatal(err)
	}
	if got := write("Suspended"); got != 402 {
		t.Fatalf("suspended garage during the offer: %d", got)
	}
	// Un-suspending marks a garage active, so put it back on its ended trial.
	if _, err := pool.Exec(ctx, `UPDATE garages SET subscription_status='trialing', suspended_at=NULL WHERE id=$1`, gid); err != nil {
		t.Fatal(err)
	}
	st.Free, _ = free.Parse("2026-01-01")
	if got := write("After"); got != 402 {
		t.Fatalf("after the offer ends: %d", got)
	}
}
