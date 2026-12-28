package api

import (
	"context"
	"strings"

	"garage-backend/internal/models"
)

// cleanHSN trims the code in place and checks it; nil and "" are fine.
func cleanHSN(code *string) string {
	if code == nil {
		return ""
	}
	*code = strings.TrimSpace(*code)
	if *code != "" && !models.ValidHSN(*code) {
		return "hsnCode must be 4, 6 or 8 digits"
	}
	return ""
}

// validateCustomerTax cleans and checks the GSTIN and state. stored is the
// GSTIN on file: one saved before this check existed may stay as it is, so the
// rest of that customer can still be edited.
func validateCustomerTax(c *models.Customer, stored *string) string {
	if c.StateCode != nil {
		*c.StateCode = strings.TrimSpace(*c.StateCode)
		if _, ok := models.GSTStates[*c.StateCode]; !ok && *c.StateCode != "" {
			return "stateCode must be a GST state code"
		}
	}
	if c.GSTIN == nil || (stored != nil && *stored == *c.GSTIN) {
		return ""
	}
	*c.GSTIN = strings.ToUpper(strings.TrimSpace(*c.GSTIN))
	if *c.GSTIN == "" {
		c.GSTIN = nil
		return ""
	}
	if _, ok := models.GSTStates[models.StateOfGSTIN(*c.GSTIN)]; !ok {
		return "gstin must be a valid 15-character GSTIN"
	}
	return ""
}

// gstDocument is what bills and estimates share for tax.
type gstDocument struct {
	rules       *int
	interState  *bool
	place       *string
	customerID  string
	items       []models.MaintenanceItem
	perItemTax  bool
	documentTax float64
}

// applyGST sets the server-owned tax fields. Documents on the old rules keep
// the old behaviour, because the apps that make them can't show anything else.
func (s *Server) applyGST(ctx context.Context, garageID string, d gstDocument) refCheck {
	*d.interState, *d.place = false, ""
	if *d.rules < 0 || *d.rules > models.GSTRulesCurrent {
		return refCheck{400, "invalid_request", "unknown gstRules"}
	}
	if *d.rules == 0 {
		return refCheck{}
	}
	settings, err := s.Store.GetOrCreateSettings(ctx, garageID)
	if err != nil {
		return refCheck{500, "internal", "could not load settings"}
	}
	if !settings.ChargesGST() {
		taxed := !d.perItemTax && d.documentTax > 0
		for _, it := range d.items {
			taxed = taxed || (d.perItemTax && it.TaxPercent > 0)
		}
		if taxed {
			return refCheck{422, "unprocessable", "This garage can't charge GST. Set GST to 0%, or check the GSTIN and composition scheme in Garage settings."}
		}
		return refCheck{}
	}
	customer, err := s.Store.CustomerByID(ctx, garageID, d.customerID)
	if err != nil {
		return refCheck{500, "internal", "could not load customer"}
	}
	*d.place, *d.interState = models.PlaceOfSupply(settings, customer)
	return refCheck{}
}

// applyInvoiceGST sets the tax fields and the seller and buyer details.
func (s *Server) applyInvoiceGST(ctx context.Context, garageID string, inv *models.Invoice) refCheck {
	settings, err := s.Store.GetOrCreateSettings(ctx, garageID)
	if err != nil {
		return refCheck{500, "internal", "could not load settings"}
	}
	customer, err := s.Store.CustomerByID(ctx, garageID, inv.CustomerID)
	if err != nil {
		return refCheck{500, "internal", "could not load customer"}
	}
	inv.FreezeParties(settings, customer)
	return s.applyGST(ctx, garageID, gstDocument{rules: &inv.GSTRules, interState: &inv.InterState,
		place: &inv.PlaceOfSupply, customerID: inv.CustomerID, items: inv.Items,
		perItemTax: inv.PerItemTax, documentTax: inv.TaxPercent})
}

func (s *Server) applyQuotationGST(ctx context.Context, garageID string, q *models.Quotation) refCheck {
	return s.applyGST(ctx, garageID, gstDocument{rules: &q.GSTRules, interState: &q.InterState,
		place: &q.PlaceOfSupply, customerID: q.CustomerID, items: q.Items,
		perItemTax: q.PerItemTax, documentTax: q.TaxPercent})
}
