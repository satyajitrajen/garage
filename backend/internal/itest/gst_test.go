package itest

import (
	"strings"
	"testing"

	"garage-backend/internal/models"
)

func setProfile(t *testing.T, token, gid string, body map[string]any) {
	t.Helper()
	if status, data := doJSON(t, "PATCH", "/api/garages/"+gid+"/settings", token, gid, body); status != 200 {
		t.Fatalf("settings: %d %s", status, data)
	}
}

func gstBill(number, customerID, vehicleID string) map[string]any {
	return map[string]any{
		"invoiceNumber": number, "customerId": customerID, "vehicleId": vehicleID, "kmReading": 100,
		"perItemTax": true, "gstRules": 1,
		// The server decides these two; a client can't.
		"interState": true, "placeOfSupply": "99",
		"items": []map[string]any{
			{"name": "Wiper", "category": "sparePart", "unitPrice": 99.5, "quantity": 1.0, "taxPercent": 18.0, "hsnCode": " 851240 "},
		},
	}
}

func TestGSTBills(t *testing.T) {
	truncate(t)
	owner := registerOwner(t, "gst")
	tok, gid := owner.AccessToken, owner.Memberships[0].GarageID
	profile := map[string]any{"name": "Pune Motors", "gstin": "27ABCDE1234F1Z5", "upi_id": "p@upi"}
	_, _, local := createCustomer(t, tok, gid, customerBody("Local"))
	localCar := createVehicleFor(t, tok, gid, local.ID)

	// No GSTIN: tax is refused, an untaxed bill is fine.
	status, data, _ := createInvoice(t, tok, gid, gstBill("G-0", local.ID, localCar.ID))
	if status != 422 || !strings.Contains(string(data), "GSTIN") {
		t.Fatalf("no GSTIN: %d %s", status, data)
	}
	setProfile(t, tok, gid, map[string]any{"profile": profile})

	// Same state: equal halves, each rounded on its own (8.955 -> 8.96).
	status, data, inv := createInvoice(t, tok, gid, gstBill("G-1", local.ID, localCar.ID))
	if status != 201 || inv.InterState || inv.PlaceOfSupply != "27" || inv.GSTRules != 1 {
		t.Fatalf("local: %d %s", status, data)
	}
	if inv.Items[0].HSNCode == nil || *inv.Items[0].HSNCode != "851240" {
		t.Errorf("hsn: %v", inv.Items[0].HSNCode)
	}
	_, _, page := getPage(t, "/bill/"+inv.ShareToken)
	for _, want := range []string{"CGST (9%)", "SGST (9%)", "₹8.96", "₹117.42", "Taxable value", "HSN 851240",
		"Place of supply: Maharashtra (27)", "reverse charge: No", "Tax invoice"} {
		if !strings.Contains(page, want) {
			t.Errorf("local page lacks %q", want)
		}
	}
	// SQL money agrees with the page: the exact total settles the bill.
	if status, data := doJSON(t, "POST", "/api/invoices/"+inv.ID+"/payments", tok, gid,
		map[string]any{"amount": 117.45, "mode": "cash"}); status != 422 {
		t.Errorf("overpay: %d %s", status, data)
	}
	if status, data := doJSON(t, "POST", "/api/invoices/"+inv.ID+"/payments", tok, gid,
		map[string]any{"amount": 117.42, "mode": "cash"}); status != 201 {
		t.Errorf("pay: %d %s", status, data)
	}

	// Other state by recorded state, and by GSTIN.
	body := customerBody("Other")
	body["stateCode"] = "29"
	_, _, other := createCustomer(t, tok, gid, body)
	otherCar := createVehicleFor(t, tok, gid, other.ID)
	status, data, inter := createInvoice(t, tok, gid, gstBill("G-2", other.ID, otherCar.ID))
	if status != 201 || !inter.InterState || inter.PlaceOfSupply != "29" {
		t.Fatalf("inter: %d %s", status, data)
	}
	_, _, page = getPage(t, "/bill/"+inter.ShareToken)
	if !strings.Contains(page, "IGST (18%)") || !strings.Contains(page, "₹17.91") || strings.Contains(page, "CGST") ||
		!strings.Contains(page, "Karnataka (29)") {
		t.Error("inter page is wrong")
	}

	// Editing without hsnCode (older app) keeps the code and the rules.
	edit := gstBill("G-2", other.ID, otherCar.ID)
	delete(edit, "gstRules")
	edit["items"] = []map[string]any{{"id": inter.Items[0].ID, "name": "Wiper", "category": "sparePart",
		"unitPrice": 100.0, "quantity": 1.0, "taxPercent": 18.0}}
	status, data = doJSON(t, "PUT", "/api/invoices/"+inter.ID, tok, gid, edit)
	var edited models.Invoice
	mustUnmarshal(t, data, &edited)
	if status != 200 || edited.GSTRules != 1 || !edited.InterState || edited.Items[0].HSNCode == nil {
		t.Errorf("edit: %d %s", status, data)
	}

	// A bill from an older app is untouched by all of this.
	old := gstBill("G-3", other.ID, otherCar.ID)
	delete(old, "gstRules")
	_, _, legacy := createInvoice(t, tok, gid, old)
	if legacy.GSTRules != 0 || legacy.InterState || legacy.PlaceOfSupply != "" {
		t.Errorf("legacy: %+v", legacy)
	}
	_, _, page = getPage(t, "/bill/"+legacy.ShareToken)
	if !strings.Contains(page, "₹8.95") || !strings.Contains(page, "₹117.41") {
		t.Error("legacy bill changed")
	}

	// Composition: no tax, bill of supply. An app that doesn't know the
	// setting must not switch it off.
	setProfile(t, tok, gid, map[string]any{"composition_scheme": true})
	setProfile(t, tok, gid, map[string]any{"profile": profile})
	if status, _, _ := createInvoice(t, tok, gid, gstBill("G-4", local.ID, localCar.ID)); status != 422 {
		t.Errorf("composition with tax: %d", status)
	}
	untaxed := gstBill("G-5", local.ID, localCar.ID)
	untaxed["items"] = []map[string]any{{"name": "Wiper", "category": "sparePart", "unitPrice": 99.5, "quantity": 1.0}}
	status, data, supply := createInvoice(t, tok, gid, untaxed)
	if status != 201 {
		t.Fatalf("bill of supply: %d %s", status, data)
	}
	_, _, page = getPage(t, "/bill/"+supply.ShareToken)
	if !strings.Contains(page, "Bill of supply") || !strings.Contains(page, "not eligible to collect tax") {
		t.Error("bill of supply page is wrong")
	}
	_, _, page = getPage(t, "/bill/"+inv.ShareToken)
	if !strings.Contains(page, "Tax invoice") {
		t.Error("issued tax invoice was renamed")
	}
}

func TestGSTFieldValidation(t *testing.T) {
	truncate(t)
	owner := registerOwner(t, "gstv")
	tok, gid := owner.AccessToken, owner.Memberships[0].GarageID
	for field, bad := range map[string]string{"gstin": "27ABC", "stateCode": "88"} {
		body := customerBody("X")
		body[field] = bad
		if status, data, _ := createCustomer(t, tok, gid, body); status != 400 {
			t.Errorf("%s=%q: %d %s", field, bad, status, data)
		}
	}
	body := customerBody("Y")
	body["gstin"], body["stateCode"] = " 27abcde1234f1z5 ", "27"
	_, data, c := createCustomer(t, tok, gid, body)
	if c.GSTIN == nil || *c.GSTIN != "27ABCDE1234F1Z5" {
		t.Fatalf("clean: %s", data)
	}
	// A customer saved with a bad GSTIN before the check can still be edited,
	// and leaving stateCode out keeps it.
	if _, err := pool.Exec(ctx, `UPDATE customers SET gstin='OLD' WHERE id=$1`, c.ID); err != nil {
		t.Fatal(err)
	}
	put := customerBody("Y2")
	put["gstin"] = "OLD"
	status, data := doJSON(t, "PUT", "/api/customers/"+c.ID, tok, gid, put)
	var got models.Customer
	mustUnmarshal(t, data, &got)
	if status != 200 || got.StateCode == nil || *got.StateCode != "27" {
		t.Errorf("edit: %d %s", status, data)
	}
	for _, code := range []string{"870", "87O8"} {
		if status, _ := doJSON(t, "POST", "/api/catalog", tok, gid, map[string]any{
			"name": "P" + code, "category": "sparePart", "unitPrice": 1, "hsnCode": code}); status != 400 {
			t.Errorf("hsn %q: %d", code, status)
		}
	}
	status, data = doJSON(t, "GET", "/api/catalog", tok, gid, nil)
	if status != 200 || strings.Count(string(data), `"hsnCode":null`) != 0 {
		t.Errorf("starter parts without a code: %s", data)
	}
}
