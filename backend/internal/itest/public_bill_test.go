package itest

import (
	"io"
	"net/http"
	"strings"
	"testing"

	"github.com/google/uuid"
)

func getPage(t *testing.T, path string) (int, http.Header, string) {
	t.Helper()
	resp, err := http.Get(ts.URL + path)
	if err != nil {
		t.Fatal(err)
	}
	defer resp.Body.Close()
	b, err := io.ReadAll(resp.Body)
	if err != nil {
		t.Fatal(err)
	}
	return resp.StatusCode, resp.Header, string(b)
}

func TestPublicBill(t *testing.T) {
	truncate(t)
	owner := registerOwner(t, "pub")
	gid := owner.Memberships[0].GarageID
	if status, data := doJSON(t, "PATCH", "/api/garages/"+gid+"/settings", owner.AccessToken, gid,
		map[string]any{"profile": map[string]any{"name": "Sharma & Sons", "upi_id": "sharma@upi"}}); status != 200 {
		t.Fatalf("settings: %d %s", status, data)
	}
	custBody := customerBody("<script>alert(1)</script>")
	custBody["phone"] = "9812345678"
	custBody["address"] = "Secret Lane 5"
	_, _, customer := createCustomer(t, owner.AccessToken, gid, custBody)
	vehicle := createVehicleFor(t, owner.AccessToken, gid, customer.ID)
	status, data, inv := createInvoice(t, owner.AccessToken, gid, invoiceBody("INV-PUB-1", customer.ID, vehicle.ID))
	if status != 201 || inv.ShareToken == "" || inv.ShareToken == inv.ID {
		t.Fatalf("create: %d token %q body %s", status, inv.ShareToken, data)
	}
	path := "/bill/" + inv.ShareToken

	want := func(body string, parts ...string) {
		t.Helper()
		for _, p := range parts {
			if !strings.Contains(body, p) {
				t.Errorf("page lacks %q", p)
			}
		}
	}
	reject := func(body string, parts ...string) {
		t.Helper()
		for _, p := range parts {
			if strings.Contains(body, p) {
				t.Errorf("page must not contain %q", p)
			}
		}
	}

	// (1800 - 100) * 1.18 = 2006
	code, header, body := getPage(t, path)
	if code != 200 {
		t.Fatalf("page: %d %s", code, body)
	}
	want(body, "INV-PUB-1", "Sharma &amp; Sons", "₹2,006.00", "Payment due", "CGST (9%)", "₹153.00",
		"upi://pay?pa=sharma@upi&amp;pn=Sharma%20%26%20Sons&amp;am=2006.00&amp;cu=INR", "&lt;script&gt;alert(1)")
	reject(body, "<script>alert(1)", "9812345678", "Secret Lane", inv.ID, customer.ID)
	if header.Get("Cache-Control") != "private, no-store" || !strings.Contains(header.Get("X-Robots-Tag"), "noindex") ||
		!strings.Contains(header.Get("Content-Security-Policy"), "default-src 'none'") {
		t.Errorf("headers: %v", header)
	}

	// The same link follows the bill as it is paid.
	pay := func(amount float64) {
		t.Helper()
		if status, data := doJSON(t, "POST", "/api/invoices/"+inv.ID+"/payments", owner.AccessToken, gid,
			map[string]any{"amount": amount, "mode": "upi", "transactionRef": "UTR-SECRET"}); status != 201 {
			t.Fatalf("pay: %d %s", status, data)
		}
	}
	pay(1000)
	_, _, body = getPage(t, path)
	want(body, "Partly paid", "am=1006.00", "₹1,000.00")
	reject(body, "UTR-SECRET")
	pay(1006)
	_, _, body = getPage(t, path)
	want(body, "Paid in full")
	reject(body, "upi://")

	// Cancelled bills ask for nothing.
	_, _, second := createInvoice(t, owner.AccessToken, gid, invoiceBody("INV-PUB-2", customer.ID, vehicle.ID))
	if second.ShareToken == inv.ShareToken {
		t.Fatal("tokens must differ")
	}
	if status, data := doJSON(t, "POST", "/api/invoices/"+second.ID+"/cancel", owner.AccessToken, gid, nil); status != 200 {
		t.Fatalf("cancel: %d %s", status, data)
	}
	_, _, body = getPage(t, "/bill/"+second.ShareToken)
	want(body, "Cancelled")
	reject(body, "upi://", "Balance due")

	// Nothing but the token opens it: not the invoice id, not a guess.
	for _, bad := range []string{inv.ID, uuid.NewString(), "x"} {
		if code, _, _ := getPage(t, "/bill/"+bad); code != 404 {
			t.Errorf("/bill/%s: %d, want 404", bad, code)
		}
	}

	// A client cannot choose or change the token.
	body2 := invoiceBody("INV-PUB-3", customer.ID, vehicle.ID)
	body2["shareToken"] = inv.ShareToken
	if status, _, third := createInvoice(t, owner.AccessToken, gid, body2); status != 201 || third.ShareToken == inv.ShareToken {
		t.Errorf("client-sent token used: %d", status)
	}
}
