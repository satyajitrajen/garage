package itest

import (
	"testing"
	"time"

	"garage-backend/internal/store"
)

// TestRazorpayWebhookDocumentedShape sends events the way Razorpay does: no
// "id" in the body, the event ID in the X-Razorpay-Event-Id header, and the
// subscription under payload.subscription.entity.
func TestRazorpayWebhookDocumentedShape(t *testing.T) {
	owner := registerOwner(t, "rzp-shape")
	gid := owner.Memberships[0].GarageID
	st := &store.Store{Pool: pool}

	event := func(name, status string, createdAt time.Time) map[string]any {
		return map[string]any{
			"entity": "event", "account_id": "acc_test", "event": name,
			"contains":   []string{"subscription"},
			"created_at": createdAt.Unix(),
			"payload": map[string]any{"subscription": map[string]any{"entity": map[string]any{
				"id": "sub_rzp_shape", "entity": "subscription", "status": status,
				"notes": map[string]any{"garage_id": gid},
			}}},
		}
	}
	wantStatus := func(want string) {
		t.Helper()
		sub, err := st.SubscriptionByGarage(ctx, gid)
		if err != nil || sub.Status != want {
			t.Fatalf("subscription: got %q err=%v, want %q", sub.Status, err, want)
		}
	}
	later := time.Now().Add(time.Minute)

	if status, data := postWebhookEvent(t, "", event("subscription.activated", "active", later)); status != 400 {
		t.Fatalf("no event id anywhere: status %d body %s", status, data)
	}
	wantStatus("trialing")

	if status, data := postWebhookEvent(t, "evt_shape_1", event("subscription.activated", "active", later)); status != 200 {
		t.Fatalf("activated: status %d body %s", status, data)
	}
	wantStatus("active")

	// A different event must not be mistaken for a replay of the first.
	if status, data := postWebhookEvent(t, "evt_shape_2", event("subscription.cancelled", "cancelled", later.Add(time.Minute))); status != 200 {
		t.Fatalf("cancelled: status %d body %s", status, data)
	}
	wantStatus("cancelled")

	// Razorpay retries with the same event ID: accepted, but not applied again.
	if status, data := postWebhookEvent(t, "evt_shape_1", event("subscription.activated", "active", later.Add(2*time.Minute))); status != 200 {
		t.Fatalf("retry: status %d body %s", status, data)
	}
	wantStatus("cancelled")
}
