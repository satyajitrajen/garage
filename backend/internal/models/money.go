package models

import (
	"encoding/json"
	"fmt"
	"strconv"
	"time"
)

// InvoiceMoney holds the raw money components of an invoice so handlers can
// reproduce the Dart-side math in lib/models/invoice.dart without loading
// full item and payment rows.
type InvoiceMoney struct {
	CancelledAt *time.Time
	Gross       float64 // sum of item taxable amounts (unit*qty net of item discount)
	Discount    float64 // document-level discount_amount
	TaxPercent  float64 // document-level rate (legacy invoices only)
	PerItemTax  bool    // true: each line is taxed at its own rate
	TaxSum      float64 // sum of item taxable * item rate / 100 (before discount)
	Paid        float64 // sum of payments
	GSTRules    int
	InterState  bool
	// ByRate sums the line amounts, each rounded to paise, per GST rate. Only
	// used from GSTRules 1 on.
	ByRate map[float64]float64
}

// Grand mirrors Invoice.grandTotal: taxable = max(gross - discount, 0).
// Legacy invoices tax taxable at the document rate. Per-item invoices spread
// the document discount pro-rata, so tax = TaxSum * taxable / gross.
func (m InvoiceMoney) Grand() float64 {
	if m.GSTRules >= 1 {
		gross, total := 0.0, int64(0)
		for _, amount := range m.ByRate {
			gross += amount
		}
		for _, line := range m.TaxLines("") {
			total += line.Paise
		}
		if gross > m.Discount {
			total += ToPaise(gross - m.Discount)
		}
		return float64(total) / 100
	}
	taxable := m.Gross - m.Discount
	if taxable < 0 {
		taxable = 0
	}
	if !m.PerItemTax {
		return taxable * (1 + m.TaxPercent/100)
	}
	if m.Gross <= 0 {
		return taxable
	}
	return taxable + m.TaxSum*taxable/m.Gross
}

// TaxLines lists the tax components of a document on GSTRules 1.
func (m InvoiceMoney) TaxLines(place string) []TaxLine {
	byRate := m.ByRate
	if !m.PerItemTax {
		gross := 0.0
		for _, amount := range m.ByRate {
			gross += amount
		}
		byRate = map[float64]float64{m.TaxPercent: gross}
	}
	return GSTLines(byRate, m.Discount, m.InterState, place)
}

// Due mirrors Invoice._rawBalanceDue: due = max(grand - paid, 0).
// Cancelled invoices keep their raw due here — callers decide whether the
// cancelled flag zeroes the balance (the Dart balanceDue getter does).
func (m InvoiceMoney) Due() float64 {
	due := m.Grand() - m.Paid
	if due < 0 {
		due = 0
	}
	return due
}

// InvoiceMoneySelect selects the InvoiceMoney columns for invoices aliased
// "i"; scan them with InvoiceMoney.ScanTargets. Callers append their own
// WHERE clause.
const InvoiceMoneySelect = `SELECT i.cancelled_at,
	        COALESCE(item_sums.gross, 0), i.discount_amount, i.tax_percent,
	        i.per_item_tax, COALESCE(item_sums.tax_sum, 0),
	        COALESCE(paid_sums.paid, 0), i.gst_rules, i.inter_state,
	        COALESCE(rate_sums.by_rate, '{}')
	 FROM invoices i
	 LEFT JOIN (SELECT invoice_id,
	                   SUM(unit_price * quantity * (1 - discount_percent / 100.0)) AS gross,
	                   SUM(unit_price * quantity * (1 - discount_percent / 100.0) * tax_percent / 100.0) AS tax_sum
	            FROM invoice_items GROUP BY invoice_id) item_sums
	            ON item_sums.invoice_id = i.id
	 LEFT JOIN (SELECT invoice_id, SUM(amount) AS paid
	            FROM payments GROUP BY invoice_id) paid_sums
	            ON paid_sums.invoice_id = i.id
	 LEFT JOIN (SELECT invoice_id, jsonb_object_agg(tax_percent::text, amount) AS by_rate
	            FROM (SELECT invoice_id, tax_percent,
	                         SUM(round(unit_price * quantity * (1 - discount_percent / 100.0), 2)) AS amount
	                  FROM invoice_items GROUP BY invoice_id, tax_percent) per_rate
	            GROUP BY invoice_id) rate_sums
	            ON rate_sums.invoice_id = i.id`

// ScanTargets returns pointers in InvoiceMoneySelect column order.
func (m *InvoiceMoney) ScanTargets() []any {
	return []any{&m.CancelledAt, &m.Gross, &m.Discount, &m.TaxPercent,
		&m.PerItemTax, &m.TaxSum, &m.Paid, &m.GSTRules, &m.InterState, (*rateSums)(&m.ByRate)}
}

// rateSums scans the {"18.00": 1700.00} object InvoiceMoneySelect builds.
type rateSums map[float64]float64

func (r *rateSums) Scan(src any) error {
	var raw []byte
	switch v := src.(type) {
	case string:
		raw = []byte(v)
	case []byte:
		raw = v
	default:
		return fmt.Errorf("rate sums: unexpected %T", src)
	}
	var byText map[string]float64
	if err := json.Unmarshal(raw, &byText); err != nil {
		return err
	}
	*r = make(rateSums, len(byText))
	for text, amount := range byText {
		rate, err := strconv.ParseFloat(text, 64)
		if err != nil {
			return err
		}
		(*r)[rate] += amount
	}
	return nil
}
