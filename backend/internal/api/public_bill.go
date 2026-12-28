package api

import (
	"bytes"
	"crypto/rand"
	"embed"
	"encoding/base64"
	"errors"
	"html/template"
	"log"
	"math"
	"net/http"
	"net/url"
	"sort"
	"strconv"
	"strings"
	"time"

	"github.com/go-chi/chi/v5"

	"garage-backend/internal/models"
	"garage-backend/internal/store"
)

//go:embed public_bill.html
var publicBillFS embed.FS

var publicBillTmpl = template.Must(template.ParseFS(publicBillFS, "public_bill.html"))

// Dates are printed in Indian time, like the app shows them on the garage's
// phone. A fixed zone needs no tzdata in the container.
var indiaTime = time.FixedZone("IST", 5*3600+1800)

type billLine struct{ Label, Value string }

type billItem struct{ Name, Detail, GST, Amount string }

// billPage is everything the public page shows. The customer's phone and
// address are left out on purpose: anyone the link is forwarded to can open it.
type billPage struct {
	Nonce         string
	DocType       string
	Number        string
	Date          string
	DueDate       string
	Status        string // paid, partial, pending or cancelled
	Garage        models.Profile
	Address       string
	Customer      string
	CustomerGSTIN string
	PlaceOfSupply string // set on tax invoices made under the current rules
	Vehicle       string
	VehicleName   string
	Km            string
	Items         []billItem
	Summary       []billLine
	Total         string
	Paid          string
	Due           string
	Owed          bool
	PayURL        template.URL // empty when there is nothing to pay by UPI
	Payments      []billLine
	Notes         string
	Terms         string
}

// GET /bill/{token} — public: the invoice page a garage sends its customer.
func (s *Server) publicBill(w http.ResponseWriter, r *http.Request) {
	h := w.Header()
	h.Set("Cache-Control", "private, no-store")
	h.Set("X-Robots-Tag", "noindex, nofollow")
	h.Set("Referrer-Policy", "no-referrer")
	h.Set("X-Content-Type-Options", "nosniff")

	token := chi.URLParam(r, "token")
	if _, err := parseID(token); err != nil {
		http.Error(w, "This invoice link is not valid.", http.StatusNotFound)
		return
	}
	page, err := s.loadBillPage(r, token)
	if errors.Is(err, store.ErrNotFound) {
		http.Error(w, "This invoice link is not valid.", http.StatusNotFound)
		return
	}
	var html bytes.Buffer
	if err == nil {
		err = publicBillTmpl.Execute(&html, page)
	}
	if err != nil {
		log.Printf("public bill: %v", err)
		http.Error(w, "Could not open the invoice. Please try again.", http.StatusInternalServerError)
		return
	}
	h.Set("Content-Type", "text/html; charset=utf-8")
	h.Set("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'; script-src 'nonce-"+
		page.Nonce+"'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'")
	_, _ = w.Write(html.Bytes())
}

func (s *Server) loadBillPage(r *http.Request, token string) (billPage, error) {
	ctx := r.Context()
	garageID, inv, err := s.Store.InvoiceByShareToken(ctx, token)
	if err != nil {
		return billPage{}, err
	}
	settings, err := s.Store.GetOrCreateSettings(ctx, garageID)
	if err != nil {
		return billPage{}, err
	}
	customer, err := s.Store.CustomerByID(ctx, garageID, inv.CustomerID)
	if err != nil {
		return billPage{}, err
	}
	vehicle, err := s.Store.VehicleByID(ctx, garageID, inv.VehicleID)
	if err != nil {
		return billPage{}, err
	}
	nonce := make([]byte, 16)
	if _, err := rand.Read(nonce); err != nil {
		return billPage{}, err
	}
	page := newBillPage(inv, settings, customer, vehicle)
	page.Nonce = base64.RawURLEncoding.EncodeToString(nonce)
	return page, nil
}

func newBillPage(inv models.Invoice, gs models.GarageSettings, customer models.Customer, vehicle models.Vehicle) billPage {
	upi := gs.Profile // money goes to where the garage takes it today
	gs, customer = inv.AsIssued(gs, customer)
	profile := gs.Profile
	money := models.InvoiceMoney{Discount: inv.DiscountAmount, TaxPercent: inv.TaxPercent, PerItemTax: inv.PerItemTax,
		GSTRules: inv.GSTRules, InterState: inv.InterState, ByRate: map[float64]float64{}}
	var parts, labour float64
	taxByRate := map[float64]float64{}
	p := billPage{
		DocType: billDocType(gs, inv), Number: inv.InvoiceNumber, Date: billDate(inv.InvoiceDate),
		Garage: profile, Customer: customer.Name, CustomerGSTIN: deref(customer.GSTIN),
		Vehicle: vehicle.RegistrationNumber, VehicleName: strings.TrimSpace(vehicle.Make + " " + vehicle.Model),
		Km: groupIndian(strconv.Itoa(inv.KmReading)), Notes: deref(inv.Notes), Terms: deref(inv.TermsAndConditions),
	}
	if name, ok := models.GSTStates[inv.PlaceOfSupply]; ok {
		p.PlaceOfSupply = name + " (" + inv.PlaceOfSupply + ")"
	}
	for _, part := range []string{profile.AddressLine, profile.City} {
		if part = strings.TrimSpace(part); part != "" {
			if p.Address != "" {
				p.Address += ", "
			}
			p.Address += part
		}
	}

	for _, it := range inv.Items {
		amount := it.UnitPrice * it.Quantity * (1 - it.DiscountPercent/100)
		if inv.GSTRules >= 1 {
			amount = float64(models.ToPaise(amount)) / 100
		}
		if it.IsLabour {
			labour += amount
		} else {
			parts += amount
		}
		rate := inv.TaxPercent
		if inv.PerItemTax {
			rate = it.TaxPercent
		}
		money.Gross += amount
		money.ByRate[it.TaxPercent] += amount
		money.TaxSum += amount * it.TaxPercent / 100
		if rate > 0 {
			taxByRate[rate] += amount * rate / 100
		}
		detail := number(it.Quantity) + " × " + rupees(it.UnitPrice)
		if it.DiscountPercent > 0.05 {
			detail += " · " + number(math.Round(it.DiscountPercent*10)/10) + "% off"
		}
		if code := deref(it.HSNCode); code != "" {
			kind := " · HSN "
			if it.IsLabour {
				kind = " · SAC "
			}
			detail += kind + code
		}
		gst := ""
		if rate > 0 {
			gst = "GST " + number(rate) + "%"
		}
		p.Items = append(p.Items, billItem{Name: it.Name, Detail: detail, GST: gst, Amount: rupees(amount)})
	}
	for _, pay := range inv.Payments {
		money.Paid += pay.Amount
		p.Payments = append(p.Payments, billLine{paymentModeLabel(pay.Mode) + " · " + billDate(pay.PaymentDate), rupees(pay.Amount)})
	}

	p.Summary = []billLine{{"Parts", rupees(parts)}, {"Labour", rupees(labour)}}
	if inv.DiscountAmount > 0 {
		p.Summary = append(p.Summary, billLine{"Discount", "- " + rupees(inv.DiscountAmount)})
	}
	if len(taxByRate) > 0 {
		p.Summary = append(p.Summary, billLine{"Taxable value", rupees(math.Max(money.Gross-money.Discount, 0))})
	}
	if inv.GSTRules >= 1 {
		for _, line := range money.TaxLines(inv.PlaceOfSupply) {
			p.Summary = append(p.Summary,
				billLine{line.Name + " (" + percent(line.Rate) + "%)", rupees(float64(line.Paise) / 100)})
		}
	} else {
		p.Summary = append(p.Summary, legacyTaxLines(taxByRate, money.Gross, money.Discount)...)
	}

	due := money.Due()
	switch {
	case inv.CancelledAt != nil:
		p.Status, due = "cancelled", 0
	case due <= 0.01:
		p.Status, due = "paid", 0
	case money.Paid > 0:
		p.Status = "partial"
	default:
		p.Status = "pending"
	}
	p.Total, p.Paid, p.Due, p.Owed = rupees(money.Grand()), rupees(money.Paid), rupees(due), due > 0
	if p.Owed {
		if inv.DueDate != nil {
			p.DueDate = billDate(*inv.DueDate)
		}
		p.PayURL = upiPayURL(upi, due)
	}
	return p
}

// upiPayURL mirrors upiPayLink in lib/utils/upi_link.dart.
func upiPayURL(profile models.Profile, due float64) template.URL {
	id := strings.TrimSpace(profile.UPIID)
	if id == "" {
		return ""
	}
	esc := func(v string) string { return strings.ReplaceAll(url.QueryEscape(v), "+", "%20") }
	return template.URL("upi://pay?pa=" + strings.ReplaceAll(esc(id), "%40", "@") +
		"&pn=" + esc(profile.Name) + "&am=" + strconv.FormatFloat(due, 'f', 2, 64) + "&cu=INR")
}

func deref(s *string) string {
	if s == nil {
		return ""
	}
	return strings.TrimSpace(*s)
}

func billDate(t time.Time) string { return t.In(indiaTime).Format("02 Jan 2006") }

func number(v float64) string { return strconv.FormatFloat(v, 'f', -1, 64) }

// rupees formats like CurrencyFormatter.formatBill in the app: ₹1,52,928.00.
func rupees(v float64) string {
	whole, paise, _ := strings.Cut(strconv.FormatFloat(math.Round(v*100)/100, 'f', 2, 64), ".")
	return "₹" + groupIndian(whole) + "." + paise
}

// groupIndian adds lakh-style separators to a whole number.
func groupIndian(digits string) string {
	if len(digits) <= 3 {
		return digits
	}
	head, tail := digits[:len(digits)-3], digits[len(digits)-3:]
	for len(head) > 2 {
		tail = head[len(head)-2:] + "," + tail
		head = head[:len(head)-2]
	}
	return head + "," + tail
}

func paymentModeLabel(mode string) string {
	switch mode {
	case "cash":
		return "Cash"
	case "upi":
		return "UPI"
	case "card":
		return "Card"
	case "bankTransfer":
		return "Bank Transfer"
	case "cheque":
		return "Cheque"
	}
	return "Other"
}

// legacyTaxLines splits the tax of bills on gst_rules 0 the way they were
// issued: each rate's tax rounded once, then halved in paise.
func legacyTaxLines(taxByRate map[float64]float64, gross, discount float64) []billLine {
	var lines []billLine
	// The document discount is spread pro-rata over the lines, as in Grand().
	factor := 0.0
	if gross > 0 {
		factor = math.Max(gross-discount, 0) / gross
	}
	rates := make([]float64, 0, len(taxByRate))
	for rate := range taxByRate {
		rates = append(rates, rate)
	}
	sort.Float64s(rates)
	for _, rate := range rates {
		// Halved in paise like gstLines in the app, so both add up to the tax.
		paise := int64(math.Round(taxByRate[rate] * factor * 100))
		half := percent(rate / 2)
		lines = append(lines,
			billLine{"CGST (" + half + "%)", rupees(float64(paise/2) / 100)},
			billLine{"SGST (" + half + "%)", rupees(float64(paise-paise/2) / 100)})
	}
	return lines
}

// percent prints a rate without trailing zeros: 9, 2.5, 0.125.
func percent(rate float64) string { return number(math.Round(rate*1000) / 1000) }

// billDocType mirrors billDocType in lib/utils/gst_rules.dart.
func billDocType(gs models.GarageSettings, inv models.Invoice) string {
	if strings.TrimSpace(gs.Profile.GSTIN) == "" {
		return "Bill"
	}
	taxed := !inv.PerItemTax && inv.TaxPercent > 0
	for _, it := range inv.Items {
		taxed = taxed || (inv.PerItemTax && it.TaxPercent > 0)
	}
	if gs.CompositionScheme && !taxed {
		return "Bill of supply"
	}
	return "Tax invoice"
}
