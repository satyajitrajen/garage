package models

import (
	"math"
	"regexp"
	"sort"
)

// GSTRulesCurrent is the gst_rules value of documents made by current apps.
// Older documents, and apps that don't send the field, stay on 0. The math and
// the lists below mirror lib/utils/gst_rules.dart.
const GSTRulesCurrent = 1

var gstinPattern = regexp.MustCompile(`^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$`)

// ValidGSTIN checks the 15-character format of a regular taxpayer's GSTIN.
func ValidGSTIN(v string) bool { return gstinPattern.MatchString(v) }

var hsnPattern = regexp.MustCompile(`^([0-9]{4}|[0-9]{6}|[0-9]{8})$`)

// ValidHSN reports whether v is a 4, 6 or 8 digit HSN/SAC code.
func ValidHSN(v string) bool { return hsnPattern.MatchString(v) }

// GSTStates maps the two-digit GST state code to its name.
var GSTStates = map[string]string{
	"01": "Jammu and Kashmir", "02": "Himachal Pradesh", "03": "Punjab",
	"04": "Chandigarh", "05": "Uttarakhand", "06": "Haryana", "07": "Delhi",
	"08": "Rajasthan", "09": "Uttar Pradesh", "10": "Bihar", "11": "Sikkim",
	"12": "Arunachal Pradesh", "13": "Nagaland", "14": "Manipur", "15": "Mizoram",
	"16": "Tripura", "17": "Meghalaya", "18": "Assam", "19": "West Bengal",
	"20": "Jharkhand", "21": "Odisha", "22": "Chhattisgarh", "23": "Madhya Pradesh",
	"24": "Gujarat", "26": "Dadra and Nagar Haveli and Daman and Diu",
	"27": "Maharashtra", "29": "Karnataka", "30": "Goa", "31": "Lakshadweep",
	"32": "Kerala", "33": "Tamil Nadu", "34": "Puducherry",
	"35": "Andaman and Nicobar Islands", "36": "Telangana", "37": "Andhra Pradesh",
	"38": "Ladakh", "97": "Other Territory",
}

// Union territories without their own legislature charge UTGST, not SGST.
var utgstStates = map[string]bool{"04": true, "26": true, "31": true, "35": true, "38": true}

// StateOfGSTIN is the state code a valid GSTIN starts with, else "". Codes
// retired by a merger or split map to the state's present code.
func StateOfGSTIN(gstin string) string {
	if !ValidGSTIN(gstin) {
		return ""
	}
	switch code := gstin[:2]; code {
	case "25":
		return "26"
	case "28":
		return "37"
	default:
		return code
	}
}

// ChargesGST reports whether the garage may collect GST: registered, and not
// under the composition scheme.
func (gs GarageSettings) ChargesGST() bool {
	return gs.Profile.GSTIN != "" && !gs.CompositionScheme
}

// PlaceOfSupply returns the state a bill is supplied to and whether that makes
// it inter-state. A customer without a recorded state counts as local.
func PlaceOfSupply(gs GarageSettings, c Customer) (code string, interState bool) {
	seller := StateOfGSTIN(gs.Profile.GSTIN)
	if !gs.ChargesGST() || seller == "" {
		return "", false
	}
	buyer := ""
	if c.GSTIN != nil {
		buyer = StateOfGSTIN(*c.GSTIN)
	}
	if buyer == "" && c.StateCode != nil {
		buyer = *c.StateCode
	}
	if buyer == "" {
		buyer = seller
	}
	return buyer, buyer != seller
}

// ToPaise rounds rupees to whole paise, halves up. The nudge keeps an exact
// half (8.955) from falling just below it as a binary fraction.
func ToPaise(v float64) int64 { return int64(math.Floor(v*100 + 0.5 + 1e-6)) }

// TaxLine is one tax component of a bill, e.g. CGST at 9%.
type TaxLine struct {
	Name  string
	Rate  float64
	Paise int64
}

// GSTLines works out the tax components under the current rules. byRate holds
// the line amounts (each rounded to paise) summed per GST rate; the document
// discount is spread pro-rata over them. CGST and SGST are each rounded on
// their own, so they are always equal.
func GSTLines(byRate map[float64]float64, discount float64, interState bool, place string) []TaxLine {
	gross := 0.0
	rates := make([]float64, 0, len(byRate))
	for rate, amount := range byRate {
		gross += amount
		if rate > 0 {
			rates = append(rates, rate)
		}
	}
	if gross <= 0 {
		return nil
	}
	sort.Float64s(rates)
	factor := math.Max(gross-discount, 0) / gross
	local := "SGST"
	if utgstStates[place] {
		local = "UTGST"
	}
	var lines []TaxLine
	for _, rate := range rates {
		base := byRate[rate] * factor
		if interState {
			lines = append(lines, TaxLine{"IGST", rate, ToPaise(base * rate / 100)})
			continue
		}
		half := ToPaise(base * rate / 200)
		lines = append(lines, TaxLine{"CGST", rate / 2, half}, TaxLine{local, rate / 2, half})
	}
	return lines
}
