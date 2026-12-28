package itest

import (
	"encoding/json"
	"fmt"
	"math"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
	"time"

	"garage-backend/internal/api"
	"garage-backend/internal/auth"
	"garage-backend/internal/config"
)

// razorpayAccount is a Razorpay account with any number of subscriptions.
type razorpayAccount struct {
	sync.Mutex
	status  map[string]string
	plan    map[string]string
	created int
	refuse  bool   // unpaid checkouts can't be cancelled
	onNew   func() // runs while a subscription is being created
}

func (a *razorpayAccount) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	parts := strings.Split(strings.TrimPrefix(r.URL.Path, "/v1/subscriptions"), "/")
	var id string
	if len(parts) == 1 {
		var body struct {
			PlanID string `json:"plan_id"`
		}
		_ = json.NewDecoder(r.Body).Decode(&body)
		if a.onNew != nil {
			hook := a.onNew
			a.onNew = nil
			hook()
		}
		a.Lock()
		defer a.Unlock()
		a.created++
		id = fmt.Sprintf("sub_%d", a.created)
		a.status[id], a.plan[id] = "created", body.PlanID
	} else {
		a.Lock()
		defer a.Unlock()
		id = parts[1]
		status, ok := a.status[id]
		if !ok {
			w.WriteHeader(400)
			_, _ = w.Write([]byte(`{"error":{"code":"BAD_REQUEST_ERROR","description":"The id provided does not exist"}}`))
			return
		}
		if len(parts) == 3 {
			if status == "cancelled" || (a.refuse && status == "created") {
				w.WriteHeader(400)
				return
			}
			a.status[id] = "cancelled"
		}
	}
	fmt.Fprintf(w, `{"id":%q,"plan_id":%q,"status":%q,"short_url":"https://rzp.io/%s"}`, id, a.plan[id], a.status[id], id)
}

func (a *razorpayAccount) live() (ids []string) {
	for id, status := range a.status {
		if status != "cancelled" {
			ids = append(ids, id)
		}
	}
	return ids
}

// useRazorpay points the test server at a new account.
func useRazorpay(t *testing.T, keyID string) (*api.Server, *razorpayAccount) {
	t.Helper()
	truncate(t)
	account := &razorpayAccount{status: map[string]string{}, plan: map[string]string{}}
	rzp := httptest.NewServer(account)
	srv := &api.Server{
		Store: apiStore, Issuer: auth.NewTokenIssuer("test-secret-16-chars"), Mail: &sentMail{},
		Config: config.Config{
			RazorpayKeyID: keyID, RazorpayKeySecret: "rzp_secret", RazorpayPlanMonthly: "plan_m",
			RazorpayPlanYearly: "plan_y", RazorpayWebhookSecret: webhookSecret, RazorpayAPIBase: rzp.URL,
		},
	}
	orig := ts
	ts = httptest.NewServer(api.NewRouter(srv))
	t.Cleanup(func() { ts.Close(); ts = orig; rzp.Close() })
	return srv, account
}

func mustExec(t *testing.T, q string, args ...any) {
	t.Helper()
	if _, err := pool.Exec(ctx, q, args...); err != nil {
		t.Fatal(err)
	}
}

func linkRazorpay(t *testing.T, gid, subID, status string) {
	t.Helper()
	mustExec(t, `UPDATE garages SET subscription_status=$2 WHERE id=$1`, gid, status)
	mustExec(t, `UPDATE subscriptions SET status=$2, plan_code='monthly', provider='razorpay',
		provider_subscription_id=$3, updated_at=now()-interval '10 days' WHERE garage_id=$1`, gid, status, subID)
}

func TestCoOwnersDeletedTogetherStopRazorpay(t *testing.T) {
	srv, account := useRazorpay(t, "rzp_live_x")
	a, b := registerOwner(t, "coa"), registerOwner(t, "cob")
	gid := a.Memberships[0].GarageID
	account.status["sub_co"] = "active"
	linkRazorpay(t, gid, "sub_co", "active")
	mustExec(t, `INSERT INTO memberships (garage_id, user_id, role) VALUES ($1,$2,'owner')`, gid, b.User.ID)
	mustExec(t, `UPDATE users SET deletion_scheduled_at=now()-interval '1 minute'`)

	if n := srv.PurgeDueAccounts(ctx); n != 2 {
		t.Fatalf("purged %d", n)
	}
	if ok, _ := apiStore.GarageExists(ctx, gid); ok || account.status["sub_co"] != "cancelled" {
		t.Errorf("garage left %v, razorpay %s", ok, account.status["sub_co"])
	}
}

func TestSubscriptionUnknownToRazorpay(t *testing.T) {
	for key, purged := range map[string]int{
		"rzp_live_x": 1,
		"rzp_test_x": 0, // a test key can't see live subscriptions
	} {
		srv, _ := useRazorpay(t, key)
		o := registerOwner(t, "unknown")
		gid := o.Memberships[0].GarageID
		linkRazorpay(t, gid, "sub_gone", "active")
		mustExec(t, `UPDATE users SET deletion_scheduled_at=now()-interval '1 minute'`)
		if n := srv.PurgeDueAccounts(ctx); n != purged {
			t.Errorf("%s: purged %d, want %d", key, n, purged)
		}
	}
	// Cancelling works again too.
	useRazorpay(t, "rzp_live_x")
	o := registerOwner(t, "unknown")
	gid := o.Memberships[0].GarageID
	linkRazorpay(t, gid, "sub_gone", "active")
	if code, data := doJSON(t, "POST", "/api/garages/"+gid+"/billing/cancel", o.AccessToken, gid, nil); code != 200 {
		t.Errorf("cancel: %d %s", code, data)
	}
}

func TestCheckoutCanBeRepeated(t *testing.T) {
	_, account := useRazorpay(t, "rzp_live_x")
	o := registerOwner(t, "again")
	tok, gid := o.AccessToken, o.Memberships[0].GarageID
	checkout := func(plan string) (int, string) {
		t.Helper()
		code, data := doJSON(t, "POST", "/api/garages/"+gid+"/billing/checkout", tok, gid, map[string]string{"plan": plan})
		var res struct {
			ID  string `json:"subscription_id"`
			URL string `json:"short_url"`
		}
		_ = json.Unmarshal(data, &res)
		if code == 200 && res.URL != "https://rzp.io/"+res.ID {
			t.Errorf("url %q for %q", res.URL, res.ID)
		}
		return code, res.ID
	}
	want := func(name string, code int, id string, wantCode int, wantID string) {
		t.Helper()
		if code != wantCode || id != wantID {
			t.Errorf("%s: %d %q, want %d %q", name, code, id, wantCode, wantID)
		}
	}
	for _, status := range []string{"trialing", "cancelled"} {
		linkRazorpay(t, gid, "", status)
		mustExec(t, `UPDATE subscriptions SET provider_subscription_id=NULL`)
		account.status, account.created = map[string]string{}, 0

		code, id := checkout("monthly")
		want(status+" first", code, id, 200, "sub_1")
		code, id = checkout("monthly")
		want(status+" abandoned", code, id, 200, "sub_1")
		code, id = checkout("yearly")
		want(status+" other plan", code, id, 200, "sub_2")
		if live := account.live(); len(live) != 1 || live[0] != "sub_2" {
			t.Errorf("%s: open checkouts %v", status, live)
		}
		account.status["sub_2"] = "cancelled"
		code, id = checkout("yearly")
		want(status+" closed at razorpay", code, id, 200, "sub_3")
		// Paid, and the webhook has not arrived.
		account.status["sub_3"] = "active"
		code, id = checkout("yearly")
		want(status+" already paid", code, id, 409, "")
		if account.created != 3 {
			t.Errorf("%s: %d created", status, account.created)
		}
	}
	// A plan in use can't be replaced, and nothing is left at Razorpay.
	linkRazorpay(t, gid, "sub_3", "active")
	code, id := checkout("monthly")
	want("active", code, id, 409, "")

	// Two taps at once: only the page that was recorded stays open.
	linkRazorpay(t, gid, "", "trialing")
	mustExec(t, `UPDATE subscriptions SET provider_subscription_id=NULL`)
	account.status, account.created = map[string]string{}, 0
	account.onNew = func() {
		code, id := checkout("monthly")
		want("other tap", code, id, 200, "sub_1")
	}
	code, id = checkout("monthly")
	want("slower tap", code, id, 409, "")
	if live := account.live(); len(live) != 1 || live[0] != "sub_1" {
		t.Errorf("open checkouts %v", live)
	}
}

func TestSecondPaidSubscriptionIsStopped(t *testing.T) {
	_, account := useRazorpay(t, "rzp_live_x")
	o := registerOwner(t, "twice")
	gid := o.Memberships[0].GarageID
	n := 0
	charged := func(id string, wantCode int) {
		t.Helper()
		n++
		if code, data := postWebhookEvent(t, fmt.Sprint("evt_two_", n), map[string]any{
			"event": "subscription.charged", "created_at": time.Now().Add(time.Minute).Unix(),
			"payload": map[string]any{"subscription": map[string]any{"entity": map[string]any{
				"id": id, "status": "active", "notes": map[string]any{"garage_id": gid},
			}}},
		}); code != wantCode {
			t.Errorf("charge %s: %d %s", id, code, data)
		}
	}
	linked := func(wantID, wantPlan, wantStatus string) {
		t.Helper()
		sub, err := apiStore.SubscriptionByGarage(ctx, gid)
		if err != nil || sub.ProviderSubscription != wantID || sub.PlanCode != wantPlan || sub.Status != wantStatus {
			t.Errorf("linked %+v %v", sub, err)
		}
	}
	reset := func(ours, linkedStatus, otherStatus string) {
		account.status = map[string]string{"sub_new": linkedStatus, "sub_old": otherStatus}
		account.plan = map[string]string{"sub_new": "plan_m", "sub_old": "plan_y"}
		linkRazorpay(t, gid, "sub_new", ours)
	}

	// Both pages paid: the linked plan stays, the other one ends.
	reset("active", "active", "active")
	charged("sub_old", 200)
	linked("sub_new", "monthly", "active")
	if account.status["sub_old"] != "cancelled" || account.status["sub_new"] != "active" {
		t.Errorf("both paid: %v", account.status)
	}
	// The same, before we heard that the linked one was paid.
	reset("cancelled", "active", "active")
	charged("sub_old", 200)
	charged("sub_new", 200)
	linked("sub_new", "monthly", "active")
	if account.status["sub_old"] != "cancelled" {
		t.Errorf("out of order: %v", account.status)
	}
	// Only the older page was paid: it becomes the plan, the open one closes.
	for _, refuse := range []bool{false, true} {
		reset("cancelled", "created", "active")
		account.refuse = refuse
		charged("sub_old", 200)
		linked("sub_old", "yearly", "active")
		if !refuse && account.status["sub_new"] != "cancelled" {
			t.Errorf("open page: %v", account.status)
		}
	}
	// Razorpay would not close it and it is paid later: ended then.
	account.status["sub_new"] = "active"
	charged("sub_new", 200)
	linked("sub_old", "yearly", "active")
	if account.status["sub_new"] != "cancelled" {
		t.Errorf("late second payment: %v", account.status)
	}
	// A late notice about a subscription that has ended changes nothing.
	reset("active", "active", "cancelled")
	charged("sub_old", 200)
	linked("sub_new", "monthly", "active")
	if account.status["sub_new"] != "active" {
		t.Errorf("late notice stopped the plan in use")
	}
}

func TestBillFromDiscountedEstimateKeepsTheApprovedTotal(t *testing.T) {
	truncate(t)
	o := registerOwner(t, "exact")
	tok, gid := o.AccessToken, o.Memberships[0].GarageID
	setProfile(t, tok, gid, map[string]any{"profile": map[string]any{"name": "G", "gstin": "27ABCDE1234F1Z5"}})
	_, _, c := createCustomer(t, tok, gid, customerBody("C"))
	v := createVehicleFor(t, tok, gid, c.ID)
	for i, tc := range []struct{ price, discount, total float64 }{
		{27000, 1000, 30680}, {61000, 2000, 69620}, {145000, 5000, 165200},
	} {
		// The percent goes through a job card, as in the app.
		job := jobCardBody(fmt.Sprint("JC-X", i), c.ID, v.ID)
		job["items"] = []map[string]any{{"name": "Work", "category": "sparePart", "unitPrice": tc.price,
			"quantity": 1.0, "taxPercent": 18.0, "discountPercent": 100 * tc.discount / tc.price}}
		if code, data, _ := createJobCard(t, tok, gid, job); code != 201 {
			t.Fatalf("job: %d %s", code, data)
		}
		var stored any
		for _, jc := range fetchJobCards(t, tok, gid) {
			if jc.JobCardNumber == job["jobCardNumber"] {
				stored = jc.Items
			}
		}
		body := gstBill(fmt.Sprint("X-", i), c.ID, v.ID)
		body["items"] = stored
		code, data, inv := createInvoice(t, tok, gid, body)
		if code != 201 {
			t.Fatalf("bill: %d %s", code, data)
		}
		saved, err := apiStore.InvoiceByID(ctx, gid, inv.ID)
		if err != nil || saved.Items[0].DiscountPercent != inv.Items[0].DiscountPercent {
			t.Errorf("response %v, stored %v", inv.Items[0].DiscountPercent, saved.Items[0].DiscountPercent)
		}
		m, err := apiStore.InvoiceMoneyFor(ctx, gid, inv.ID)
		if err != nil || math.Abs(m.Grand()-tc.total) > 1e-9 {
			t.Errorf("total %v, want %v", m.Grand(), tc.total)
		}
		if code, data := doJSON(t, "POST", "/api/invoices/"+inv.ID+"/payments", tok, gid,
			map[string]any{"amount": tc.total, "mode": "cash"}); code != 201 {
			t.Errorf("paying the approved amount: %d %s", code, data)
		}
	}
}

func TestIssuedBillKeepsItsDetails(t *testing.T) {
	truncate(t)
	o := registerOwner(t, "frozen")
	tok, gid := o.AccessToken, o.Memberships[0].GarageID
	garage := func(name, address, gstin, upi string, composition bool) {
		t.Helper()
		setProfile(t, tok, gid, map[string]any{"composition_scheme": composition, "profile": map[string]any{
			"name": name, "address_line": address, "city": "", "gstin": gstin, "upi_id": upi}})
	}
	page := func(token string, want, not []string) {
		t.Helper()
		_, _, html := getPage(t, "/bill/"+token)
		for _, s := range want {
			if !strings.Contains(html, s) {
				t.Errorf("page lacks %q", s)
			}
		}
		for _, s := range not {
			if strings.Contains(html, s) {
				t.Errorf("page has %q", s)
			}
		}
	}
	garage("Pune Motors", "", "27ABCDE1234F1Z5", "old@upi", false)
	body := customerBody("Asha Traders")
	body["gstin"] = "27AAAAA0000A1Z5"
	_, _, c := createCustomer(t, tok, gid, body)
	v := createVehicleFor(t, tok, gid, c.ID)
	bill := gstBill("F-1", c.ID, v.ID)
	bill["seller"] = map[string]any{"name": "Forged"} // not the client's to set
	code, data, inv := createInvoice(t, tok, gid, bill)
	if code != 201 || inv.Seller == nil || inv.Seller.Name != "Pune Motors" || inv.Buyer.GSTIN != "27AAAAA0000A1Z5" {
		t.Fatalf("create: %d %s", code, data)
	}

	body["name"], body["gstin"] = "Asha Bengaluru", "29AAAAA0000A1Z3"
	if code, data := doJSON(t, "PUT", "/api/customers/"+c.ID, tok, gid, body); code != 200 {
		t.Fatalf("customer: %d %s", code, data)
	}
	garage("New Name", "9 New Road", "", "new@upi", false)
	// Payments go to today's UPI ID, and the address that was missing is shown.
	page(inv.ShareToken, []string{"Tax invoice", "Pune Motors", "27ABCDE1234F1Z5", "Asha Traders", "27AAAAA0000A1Z5",
		"Maharashtra (27)", "new@upi", "9 New Road"}, []string{"29AAAAA0000A1Z3", "Asha Bengaluru", "old@upi"})

	// A plain bill does not turn into a tax invoice either.
	plain := gstBill("F-2", c.ID, v.ID)
	plain["items"] = []map[string]any{{"name": "Wiper", "category": "sparePart", "unitPrice": 100, "quantity": 1.0, "taxPercent": 0}}
	code, data, second := createInvoice(t, tok, gid, plain)
	if code != 201 {
		t.Fatalf("plain: %d %s", code, data)
	}
	garage("New Name", "10 Other Road", "27ABCDE1234F1Z5", "new@upi", true)
	page(second.ShareToken, []string{"9 New Road"}, []string{"Tax invoice", "Bill of supply", "27ABCDE1234F1Z5", "10 Other Road"})

	// Every way of loading a bill returns the frozen details.
	for _, path := range []string{"/api/invoices", "/api/invoices?limit=10&offset=0"} {
		if _, data := doJSON(t, "GET", path, tok, gid, nil); !strings.Contains(string(data), `"name":"Pune Motors"`) {
			t.Errorf("%s: %s", path, data)
		}
	}
}
