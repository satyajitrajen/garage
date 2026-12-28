package itest

import (
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"garage-backend/internal/api"
	"garage-backend/internal/auth"
	"garage-backend/internal/config"
)

type sentMail struct{ bodies []string }

func (m *sentMail) Send(_, _, body string) error { m.bodies = append(m.bodies, body); return nil }

func TestDeleteAccountStopsRazorpay(t *testing.T) {
	truncate(t)
	fake := &fakeRazorpay{}
	rzp := httptest.NewServer(fake)
	defer rzp.Close()
	mail := &sentMail{}
	srv := &api.Server{
		Store: apiStore, Issuer: auth.NewTokenIssuer("test-secret-16-chars"), Mail: mail,
		Config: config.Config{
			RazorpayKeyID: "rzp_key", RazorpayKeySecret: "rzp_secret",
			RazorpayWebhookSecret: webhookSecret, RazorpayAPIBase: rzp.URL,
		},
	}
	orig := ts
	ts = httptest.NewServer(api.NewRouter(srv))
	defer func() { ts.Close(); ts = orig }()

	end := time.Now().AddDate(0, 0, 12).Truncate(time.Second)
	exec := func(q string, args ...any) {
		t.Helper()
		if _, err := pool.Exec(ctx, q, args...); err != nil {
			t.Fatal(err)
		}
	}
	// start registers an owner whose garage has subscription sub_c.
	start := func(name, ours, theirs string) (tok, uid, gid string) {
		t.Helper()
		o := registerOwner(t, name)
		tok, uid, gid = o.AccessToken, o.User.ID, o.Memberships[0].GarageID
		*fake = fakeRazorpay{status: theirs, end: end}
		exec(`UPDATE subscriptions SET provider_subscription_id=NULL`)
		exec(`UPDATE garages SET subscription_status=$2 WHERE id=$1`, gid, ours)
		exec(`UPDATE subscriptions SET status=$2, plan_code='monthly', provider='razorpay',
		      provider_subscription_id='sub_c', updated_at=now()-interval '10 days' WHERE garage_id=$1`, gid, ours)
		mail.bodies = nil
		return
	}
	del := func(tok string) string {
		t.Helper()
		if code, data := doJSON(t, "DELETE", "/api/me", tok, "", map[string]string{
			"password": "password123", "confirm": "DELETE"}); code != 200 {
			t.Fatalf("delete: %d %s", code, data)
		}
		return mail.bodies[len(mail.bodies)-1]
	}
	due := func(uid string) {
		exec(`UPDATE users SET deletion_scheduled_at=now()-interval '1 minute' WHERE id=$1`, uid)
	}
	exists := func(gid string) bool {
		t.Helper()
		ok, err := apiStore.GarageExists(ctx, gid)
		if err != nil {
			t.Fatal(err)
		}
		return ok
	}
	event := func(id, gid, name, status string) {
		t.Helper()
		if code, data := postWebhookEvent(t, id, map[string]any{
			"event": name, "created_at": time.Now().Add(time.Minute).Unix(),
			"payload": map[string]any{"subscription": map[string]any{"entity": map[string]any{
				"id": "sub_c", "status": status, "current_end": end.Unix(),
				"notes": map[string]any{"garage_id": gid},
			}}},
		}); code != 200 {
			t.Errorf("%s: %d %s", id, code, data)
		}
	}

	// Charges stop on the request, not seven days later.
	tok, uid, gid := start("dela", "active", "active")
	if body := del(tok); fake.cancels != 1 || !strings.Contains(body, "will not be charged again") {
		t.Fatalf("cancels %d, mail %q", fake.cancels, body)
	}
	// Changing their mind keeps the account and the paid days.
	if code, _ := doJSON(t, "POST", "/api/me/deletion/cancel", tok, "", nil); code != 200 {
		t.Fatal("undo failed")
	}
	sub, _ := apiStore.SubscriptionByGarage(ctx, gid)
	if u := sub.PaidUntil(); u == nil || !u.Equal(end) {
		t.Errorf("paid days after undo: %v", u)
	}
	del(tok)
	due(uid)
	if n := srv.PurgeDueAccounts(ctx); n != 1 || exists(gid) || fake.cancels != 1 {
		t.Errorf("purged %d, cancels %d", n, fake.cancels)
	}
	// Razorpay's late notices about the deleted garage are accepted.
	event("evt_d1", gid, "subscription.cancelled", "cancelled")
	event("evt_d2", gid, "subscription.charged", "active")

	// Razorpay is down: deletion is still accepted, but waits for the stop.
	tok, uid, gid = start("delb", "past_due", "pending")
	fake.down = true
	if body := del(tok); !strings.Contains(body, "could not cancel") {
		t.Errorf("mail: %q", body)
	}
	due(uid)
	if n := srv.PurgeDueAccounts(ctx); n != 0 || !exists(gid) {
		t.Fatalf("deleted a garage that is still being charged")
	}
	fake.down = false
	if n := srv.PurgeDueAccounts(ctx); n != 1 || exists(gid) || fake.cancels != 1 {
		t.Errorf("retry: purged %d, cancels %d", n, fake.cancels)
	}

	// The retry does not wait for the deletion date.
	tok, _, gid = start("delc", "active", "active")
	fake.down = true
	del(tok)
	fake.down = false
	if n := srv.PurgeDueAccounts(ctx); n != 0 || fake.cancels != 1 || !exists(gid) {
		t.Errorf("early retry: purged %d, cancels %d", n, fake.cancels)
	}

	// Marked cancelled here by the old version while Razorpay kept charging.
	tok, _, _ = start("deld", "cancelled", "active")
	if del(tok); fake.cancels != 1 {
		t.Errorf("old cancellation: %d", fake.cancels)
	}

	// Another owner keeps the garage and its subscription.
	tok, uid, gid = start("dele", "active", "active")
	other := registerOwner(t, "delf")
	exec(`INSERT INTO memberships (garage_id, user_id, role) VALUES ($1,$2,'owner')`, gid, other.User.ID)
	del(tok)
	due(uid)
	if n := srv.PurgeDueAccounts(ctx); n != 1 || fake.cancels != 0 || !exists(gid) {
		t.Errorf("shared garage: purged %d, cancels %d", n, fake.cancels)
	}

	// A checkout that was never paid: the trial survives, a new one can start,
	// and a refusal from Razorpay does not block deletion.
	for i, refuse := range []bool{false, true} {
		tok, uid, gid = start([]string{"delg", "delh"}[i], "trialing", "created")
		fake.refuse = refuse
		if body := del(tok); strings.Contains(body, "subscription") {
			t.Errorf("mail mentions a subscription: %q", body)
		}
		event("evt_t"+gid, gid, "subscription.cancelled", "cancelled")
		sub, _ := apiStore.SubscriptionByGarage(ctx, gid)
		if sub.Status != "trialing" || sub.ProviderSubscription != "" {
			t.Errorf("unpaid checkout: %+v", sub)
		}
		due(uid)
		if n := srv.PurgeDueAccounts(ctx); n != 1 || exists(gid) {
			t.Errorf("unpaid checkout: purged %d", n)
		}
	}

	// App Store billing cannot be stopped here and does not block deletion.
	tok, uid, gid = start("deli", "active", "active")
	exec(`UPDATE subscriptions SET provider='apple' WHERE garage_id=$1`, gid)
	del(tok)
	due(uid)
	if n := srv.PurgeDueAccounts(ctx); n != 1 || fake.cancels != 0 || exists(gid) {
		t.Errorf("app store: purged %d, cancels %d", n, fake.cancels)
	}
}
