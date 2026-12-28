package models

import (
	"strings"
	"time"
)

type Invoice struct {
	ID                 string            `json:"id"`
	InvoiceNumber      string            `json:"invoiceNumber"`
	JobCardID          *string           `json:"jobCardId"`
	CustomerID         string            `json:"customerId"`
	VehicleID          string            `json:"vehicleId"`
	KmReading          int               `json:"kmReading"`
	Items              []MaintenanceItem `json:"items"`
	DiscountAmount     float64           `json:"discountAmount"`
	TaxPercent         float64           `json:"taxPercent"`
	PerItemTax         bool              `json:"perItemTax"`
	Payments           []Payment         `json:"payments"`
	InvoiceDate        time.Time         `json:"invoiceDate"`
	DueDate            *time.Time        `json:"dueDate"`
	CancelledAt        *time.Time        `json:"cancelledAt"`
	Notes              *string           `json:"notes"`
	TermsAndConditions *string           `json:"termsAndConditions"`
	CreatedAt          time.Time         `json:"createdAt"`
	// GSTRules picks the tax math, see GSTRulesCurrent. The other two are set
	// by the server from the garage's GSTIN and the customer.
	GSTRules      int    `json:"gstRules"`
	InterState    bool   `json:"interState"`
	PlaceOfSupply string `json:"placeOfSupply"`
	// ShareToken opens the public page /bill/{token}. Server-assigned; ignored
	// on writes.
	ShareToken string `json:"shareToken"`
	// Seller and Buyer are the legal details as they were when the bill was
	// issued. Set by the server; ignored on writes.
	Seller *BillSeller `json:"seller"`
	Buyer  *BillBuyer  `json:"buyer"`
}

type BillSeller struct {
	Name              string `json:"name"`
	AddressLine       string `json:"addressLine"`
	City              string `json:"city"`
	GSTIN             string `json:"gstin"`
	CompositionScheme bool   `json:"compositionScheme"`
}

type BillBuyer struct {
	Name    string `json:"name"`
	Address string `json:"address"`
	GSTIN   string `json:"gstin"`
}

// FreezeParties copies the details that must stay as issued onto the bill.
func (inv *Invoice) FreezeParties(gs GarageSettings, c Customer) {
	p := gs.Profile
	inv.Seller = &BillSeller{Name: p.Name, AddressLine: p.AddressLine, City: p.City,
		GSTIN: p.GSTIN, CompositionScheme: gs.CompositionScheme}
	inv.Buyer = &BillBuyer{Name: c.Name}
	if c.Address != nil {
		inv.Buyer.Address = *c.Address
	}
	if c.GSTIN != nil {
		inv.Buyer.GSTIN = *c.GSTIN
	}
}

// AsIssued returns gs and c with the details printed on the bill. An address
// that was blank is taken from today; a blank GSTIN stays blank, because it
// decides what kind of document this is. Mirrors lib/utils/bill_parties.dart.
func (inv Invoice) AsIssued(gs GarageSettings, c Customer) (GarageSettings, Customer) {
	if s := inv.Seller; s != nil {
		gs.Profile.Name, gs.Profile.GSTIN, gs.CompositionScheme = s.Name, s.GSTIN, s.CompositionScheme
		if strings.TrimSpace(s.AddressLine+s.City) != "" {
			gs.Profile.AddressLine, gs.Profile.City = s.AddressLine, s.City
		}
	}
	if b := inv.Buyer; b != nil {
		c.Name, c.GSTIN = b.Name, &b.GSTIN
		if strings.TrimSpace(b.Address) != "" {
			c.Address = &b.Address
		}
	}
	return gs, c
}
