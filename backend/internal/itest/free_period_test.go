package itest

import (
	"strings"
	"testing"
	"time"
)

func TestFreePeriod(t *testing.T) {
	truncate(t)
	owner := registerOwner(t, "free")
	tok, gid := owner.AccessToken, owner.Memberships[0].GarageID
	t.Cleanup(func() { apiStore.FreeUntil, apiStore.FreeOpen = time.Time{}, false })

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
	billing := func() (status string, ends time.Time, free *time.Time) {
		t.Helper()
		code, data := doJSON(t, "GET", "/api/garages/"+gid+"/billing", tok, gid, nil)
		if code != 200 {
			t.Fatalf("billing: %d %s", code, data)
		}
		var b struct {
			Status      string     `json:"status"`
			TrialEndsAt time.Time  `json:"trial_ends_at"`
			FreeUntil   *time.Time `json:"free_until"`
		}
		mustUnmarshal(t, data, &b)
		return b.Status, b.TrialEndsAt, b.FreeUntil
	}
	past, until := time.Now().AddDate(0, 0, -20), time.Now().AddDate(0, 3, 0).Truncate(time.Second)

	for _, status := range []string{"trialing", "cancelled", "past_due"} {
		set(status, past)
		apiStore.FreeUntil = time.Time{}
		if got := write(); got != 402 {
			t.Errorf("%s without an offer: %d", status, got)
		}
		apiStore.FreeUntil = until
		if got := write(); got != 201 {
			t.Errorf("%s in the free period: %d", status, got)
		}
		if st, ends, free := billing(); st != "trialing" || !ends.Equal(until) || free == nil {
			t.Errorf("%s billing: %s %v %v", status, st, ends, free)
		}
		// The day it ends, the old rules are back.
		apiStore.FreeUntil = time.Now().Add(-time.Second)
		if got := write(); got != 402 {
			t.Errorf("%s after the offer: %d", status, got)
		}
	}

	// No end date: always free, and older apps see the 30 days of notice.
	apiStore.FreeUntil, apiStore.FreeOpen = time.Time{}, true
	set("cancelled", past)
	if got := write(); got != 201 {
		t.Errorf("open offer: %d", got)
	}
	if st, ends, free := billing(); st != "trialing" || free != nil ||
		time.Until(ends) < 29*24*time.Hour || time.Until(ends) > 31*24*time.Hour {
		t.Errorf("open offer billing: %s %v %v", st, ends, free)
	}
	set("suspended", past)
	if got := write(); got != 402 {
		t.Errorf("suspended during the open offer: %d", got)
	}
	apiStore.FreeOpen = false

	apiStore.FreeUntil = until
	set("suspended", past)
	if got := write(); got != 402 {
		t.Errorf("suspended by an admin: %d", got)
	}
	set("active", past)
	if st, _, _ := billing(); st != "active" {
		t.Errorf("paying garage shown as %s", st)
	}
	// A trial that outlasts the offer keeps its own end.
	longer := until.AddDate(0, 0, 5)
	set("trialing", longer)
	if _, ends, _ := billing(); !ends.Equal(longer) {
		t.Errorf("longer trial cut to %v", ends)
	}
	code, data := doJSON(t, "POST", "/api/garages/"+gid+"/billing/checkout", tok, gid, map[string]any{"plan": "monthly"})
	if code != 200 || !strings.Contains(string(data), "nothing to pay") {
		t.Errorf("checkout: %d %s", code, data)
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
	apiStore.FreeUntil = time.Time{}
	if code, _, _ := createInvoice(t, tok, gid, body); code == 201 {
		t.Error("trial cap no longer applies without the offer")
	}
}
