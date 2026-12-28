package itest

import (
	"testing"
	"time"

	"garage-backend/internal/free"
)

func TestFreePeriod(t *testing.T) {
	truncate(t)
	owner := registerOwner(t, "free")
	tok, gid := owner.AccessToken, owner.Memberships[0].GarageID
	t.Cleanup(func() { apiStore.Free = free.Period{} })

	set := func(status string, trialEnds time.Time) {
		t.Helper()
		for _, q := range []string{
			`UPDATE garages SET subscription_status=$2, trial_ends_at=$3,
			 suspended_at=CASE WHEN $2 IN ('cancelled','suspended') THEN now() END WHERE id=$1`,
			`UPDATE subscriptions SET status=$2, trial_ends_at=$3, updated_at=now()-interval '30 days' WHERE garage_id=$1`,
		} {
			if _, err := pool.Exec(ctx, q, gid, status, trialEnds); err != nil {
				t.Fatal(err)
			}
		}
	}
	write := func() int {
		status, _, _ := createCustomer(t, tok, gid, customerBody("C"))
		return status
	}
	type billingState struct {
		Status      string     `json:"status"`
		Own         string     `json:"subscription_status"`
		IsFree      bool       `json:"is_free"`
		TrialEndsAt *time.Time `json:"trial_ends_at"`
	}
	billing := func() (b billingState) {
		t.Helper()
		code, data := doJSON(t, "GET", "/api/garages/"+gid+"/billing", tok, gid, nil)
		if code != 200 {
			t.Fatalf("billing: %d %s", code, data)
		}
		mustUnmarshal(t, data, &b)
		return b
	}
	offer := func(v string) {
		t.Helper()
		var err error
		if apiStore.Free, err = free.Parse(v); err != nil {
			t.Fatal(err)
		}
	}
	past, day := time.Now().AddDate(0, 0, -20), time.Now().AddDate(0, 3, 0).Format("2006-01-02")

	for _, status := range []string{"trialing", "cancelled", "past_due"} {
		set(status, past)
		offer("")
		if got := write(); got != 402 {
			t.Errorf("%s without an offer: %d", status, got)
		}
		if b := billing(); b.IsFree {
			t.Errorf("%s shown as free without an offer", status)
		}
		offer(day)
		if got := write(); got != 201 {
			t.Errorf("%s in the free period: %d", status, got)
		}
		// The new app needs the garage's own status to offer cancelling.
		if b := billing(); !b.IsFree || b.Status != "trialing" || b.Own != status ||
			b.TrialEndsAt == nil || !b.TrialEndsAt.Equal(*apiStore.Free.End()) {
			t.Errorf("%s billing: %+v", status, b)
		}
	}

	// A trial that outlasts the offer keeps its own end.
	longer := apiStore.Free.End().AddDate(0, 0, 5)
	set("trialing", longer)
	if b := billing(); b.TrialEndsAt == nil || !b.TrialEndsAt.Equal(longer) {
		t.Errorf("longer trial cut to %v", b.TrialEndsAt)
	}

	// Paid-plan caps apply: the 101st bill of the month goes through.
	_, _, c := createCustomer(t, tok, gid, customerBody("Many"))
	v := createVehicleFor(t, tok, gid, c.ID)
	if _, err := pool.Exec(ctx, `INSERT INTO invoices (garage_id, invoice_number, customer_id, vehicle_id)
		SELECT $1, 'X-' || n, $2, $3 FROM generate_series(1,100) n`, gid, c.ID, v.ID); err != nil {
		t.Fatal(err)
	}
	body := map[string]any{"customerId": c.ID, "vehicleId": v.ID, "kmReading": 1,
		"items": []map[string]any{{"name": "A", "category": "custom", "unitPrice": 1.0, "quantity": 1.0}}}
	if code, data, _ := createInvoice(t, tok, gid, body); code != 201 {
		t.Errorf("bill 101 in the free period: %d %s", code, data)
	}
	offer("")
	if code, _, _ := createInvoice(t, tok, gid, body); code == 201 {
		t.Error("trial cap no longer applies without the offer")
	}
}
