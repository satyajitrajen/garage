package api

import (
	"context"
	"errors"
	"net/http"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/google/uuid"

	"garage-backend/internal/auth"
	"garage-backend/internal/httputil"
	"garage-backend/internal/models"
	"garage-backend/internal/store"
)

func validateInvoice(inv models.Invoice) (string, int) {
	if inv.InvoiceNumber == "" {
		return "invoiceNumber is required", 400
	}
	if inv.DiscountAmount < 0 {
		return "discountAmount cannot be negative", 400
	}
	if inv.TaxPercent < 0 || inv.TaxPercent > 100 {
		return "taxPercent must be between 0 and 100", 400
	}
	if inv.KmReading < 0 {
		return "kmReading cannot be negative", 400
	}
	return "", 0
}

// normalizeInvoice fills the Dart constructor defaults: invoiceDate now and
// a non-nil items slice.
func normalizeInvoice(inv *models.Invoice) {
	if inv.InvoiceDate.IsZero() {
		inv.InvoiceDate = time.Now().UTC()
	}
	if inv.Items == nil {
		inv.Items = []models.MaintenanceItem{}
	}
}

func (s *Server) checkInvoiceRefs(ctx context.Context, garageID string, inv models.Invoice) refCheck {
	if rc := s.checkRefs(ctx, garageID, inv.CustomerID, inv.VehicleID, nil); rc.status != 0 {
		return rc
	}
	if inv.JobCardID != nil && *inv.JobCardID != "" {
		if _, err := uuid.Parse(*inv.JobCardID); err != nil {
			return refCheck{400, "invalid_request", "invalid jobCardId"}
		}
		ok, err := s.Store.JobCardBelongs(ctx, garageID, *inv.JobCardID)
		if err != nil {
			return refCheck{500, "internal", "could not check job card"}
		}
		if !ok {
			return refCheck{404, "not_found", "job card not found"}
		}
	}
	return refCheck{}
}

func (s *Server) listInvoices(w http.ResponseWriter, r *http.Request) {
	if limit, offset, ok := pageParams(r); ok {
		items, total, err := s.Store.ListInvoicesPage(r.Context(), auth.GarageID(r.Context()), limit, offset)
		if err != nil {
			httputil.Error(w, 500, "internal", "could not list invoices")
			return
		}
		httputil.JSON(w, 200, map[string]any{"items": items, "total": total, "limit": limit, "offset": offset})
		return
	}
	items, err := s.Store.ListInvoices(r.Context(), auth.GarageID(r.Context()))
	if err != nil {
		httputil.Error(w, 500, "internal", "could not list invoices")
		return
	}
	httputil.JSON(w, 200, map[string]any{"items": items})
}

func (s *Server) createInvoice(w http.ResponseWriter, r *http.Request) {
	var inv models.Invoice
	if !httputil.Decode(w, r, &inv) {
		return
	}
	normalizeInvoice(&inv)
	garageID := auth.GarageID(r.Context())
	if inv.InvoiceNumber == "" {
		num, err := s.Store.NextDocNumber(r.Context(), garageID, "invoice")
		if err != nil {
			httputil.Error(w, 500, "internal", "could not assign invoice number")
			return
		}
		inv.InvoiceNumber = num
	}
	if msg, status := validateInvoice(inv); msg != "" {
		httputil.Error(w, status, "invalid_request", msg)
		return
	}
	if msg, status := validateItems(inv.Items); msg != "" {
		httputil.Error(w, status, "invalid_request", msg)
		return
	}
	if inv.DiscountAmount > itemsGross(inv.Items)+0.001 {
		httputil.Error(w, 400, "invalid_request", "discountAmount cannot exceed the item total")
		return
	}
	if err := s.Store.AssertPlanLimit(r.Context(), garageID, "invoices_per_month"); errors.Is(err, store.ErrLocked) {
		httputil.Error(w, 422, "unprocessable", "plan limit reached")
		return
	} else if err != nil {
		httputil.Error(w, 500, "internal", "could not check plan limit")
		return
	}
	if rc := s.checkInvoiceRefs(r.Context(), garageID, inv); rc.status != 0 {
		httputil.Error(w, rc.status, rc.code, rc.message)
		return
	}
	for _, it := range inv.Items {
		if rc := s.checkItemStaffRef(r.Context(), garageID, it); rc.status != 0 {
			httputil.Error(w, rc.status, rc.code, rc.message)
			return
		}
	}
	if rc := s.applyInvoiceGST(r.Context(), garageID, &inv); rc.status != 0 {
		httputil.Error(w, rc.status, rc.code, rc.message)
		return
	}
	created, err := s.Store.CreateInvoice(r.Context(), garageID, inv)
	if errors.Is(err, store.ErrDuplicate) {
		httputil.Error(w, 409, "conflict", "bill number already exists, please save again")
		return
	}
	if err != nil {
		httputil.Error(w, 500, "internal", "could not create invoice")
		return
	}
	httputil.JSON(w, 201, created)
}

// cancelGuard enforces spec §8 on both cancel paths: not already cancelled
// and totalPaid ≤ 0 (mirroring cancelInvoice's `totalPaidAmount > 0` throw).
func (s *Server) cancelGuard(ctx context.Context, garageID, invoiceID string) refCheck {
	m, err := s.Store.InvoiceMoneyFor(ctx, garageID, invoiceID)
	if errors.Is(err, store.ErrNotFound) {
		return refCheck{404, "not_found", "invoice not found"}
	}
	if err != nil {
		return refCheck{500, "internal", "could not load invoice money"}
	}
	if m.CancelledAt != nil {
		return refCheck{422, "unprocessable", "invoice is already cancelled"}
	}
	if m.Paid > 0 {
		return refCheck{422, "unprocessable", "invoice has payments and cannot be cancelled"}
	}
	return refCheck{}
}

func (s *Server) updateInvoice(w http.ResponseWriter, r *http.Request) {
	var inv models.Invoice
	if !httputil.Decode(w, r, &inv) {
		return
	}
	inv.ID = chi.URLParam(r, "invoiceId")
	if _, err := parseID(inv.ID); err != nil {
		httputil.Error(w, 404, "not_found", "invoice not found")
		return
	}
	normalizeInvoice(&inv)
	if msg, status := validateInvoice(inv); msg != "" {
		httputil.Error(w, status, "invalid_request", msg)
		return
	}
	if msg, status := validateItems(inv.Items); msg != "" {
		httputil.Error(w, status, "invalid_request", msg)
		return
	}
	garageID := auth.GarageID(r.Context())
	if rc := s.checkInvoiceRefs(r.Context(), garageID, inv); rc.status != 0 {
		httputil.Error(w, rc.status, rc.code, rc.message)
		return
	}
	for _, it := range inv.Items {
		if rc := s.checkItemStaffRef(r.Context(), garageID, it); rc.status != 0 {
			httputil.Error(w, rc.status, rc.code, rc.message)
			return
		}
	}
	if inv.DiscountAmount > itemsGross(inv.Items)+0.001 {
		httputil.Error(w, 400, "invalid_request", "discountAmount cannot exceed the item total")
		return
	}
	// An issued bill keeps the tax rules it was made with.
	stored, err := s.Store.InvoiceByID(r.Context(), garageID, inv.ID)
	if errors.Is(err, store.ErrNotFound) {
		httputil.Error(w, 404, "not_found", "invoice not found")
		return
	}
	if err != nil {
		httputil.Error(w, 500, "internal", "could not load invoice")
		return
	}
	inv.GSTRules = stored.GSTRules
	if rc := s.applyInvoiceGST(r.Context(), garageID, &inv); rc.status != 0 {
		httputil.Error(w, rc.status, rc.code, rc.message)
		return
	}
	updated, err := s.Store.UpdateInvoice(r.Context(), garageID, inv)
	if errors.Is(err, store.ErrNotFound) {
		httputil.Error(w, 404, "not_found", "invoice not found")
		return
	}
	if errors.Is(err, store.ErrLocked) {
		httputil.Error(w, 422, "unprocessable", "paid or cancelled invoices cannot be edited")
		return
	}
	if err != nil {
		httputil.Error(w, 500, "internal", "could not update invoice")
		return
	}
	httputil.JSON(w, 200, updated)
}

func (s *Server) cancelInvoice(w http.ResponseWriter, r *http.Request) {
	invoiceID := chi.URLParam(r, "invoiceId")
	if _, err := parseID(invoiceID); err != nil {
		httputil.Error(w, 404, "not_found", "invoice not found")
		return
	}
	garageID := auth.GarageID(r.Context())
	if _, err := s.Store.InvoiceByID(r.Context(), garageID, invoiceID); err != nil {
		if errors.Is(err, store.ErrNotFound) {
			httputil.Error(w, 404, "not_found", "invoice not found")
			return
		}
		httputil.Error(w, 500, "internal", "could not load invoice")
		return
	}
	if rc := s.cancelGuard(r.Context(), garageID, invoiceID); rc.status != 0 {
		httputil.Error(w, rc.status, rc.code, rc.message)
		return
	}
	cancelled, err := s.Store.MarkInvoiceCancelled(r.Context(), garageID, invoiceID)
	if errors.Is(err, store.ErrNotFound) {
		httputil.Error(w, 404, "not_found", "invoice not found")
		return
	}
	if errors.Is(err, store.ErrLocked) {
		httputil.Error(w, 422, "unprocessable", "invoice has payments and cannot be cancelled")
		return
	}
	if err != nil {
		httputil.Error(w, 500, "internal", "could not cancel invoice")
		return
	}
	httputil.JSON(w, 200, cancelled)
}
