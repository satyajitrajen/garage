package models

import "time"

type Quotation struct {
	ID              string            `json:"id"`
	QuotationNumber string            `json:"quotationNumber"`
	CustomerID      string            `json:"customerId"`
	VehicleID       string            `json:"vehicleId"`
	KmReading       int               `json:"kmReading"`
	Items           []MaintenanceItem `json:"items"`
	OverallDiscount float64           `json:"overallDiscount"`
	TaxPercent      float64           `json:"taxPercent"`
	PerItemTax      bool              `json:"perItemTax"`
	ValidityDays    int               `json:"validityDays"`
	Status          string            `json:"status"`
	Notes           *string           `json:"notes"`
	CreatedAt       time.Time         `json:"createdAt"`
	ValidUntil      time.Time         `json:"validUntil"`
	// GSTRules picks the tax math, see GSTRulesCurrent. The other two are set
	// by the server from the garage's GSTIN and the customer.
	GSTRules      int    `json:"gstRules"`
	InterState    bool   `json:"interState"`
	PlaceOfSupply string `json:"placeOfSupply"`
}
