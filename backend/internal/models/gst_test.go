package models

import (
	"encoding/json"
	"os"
	"testing"
)

type gstCase struct {
	Items      [][4]float64 `json:"items"` // price, quantity, discount %, GST %
	Discount   float64      `json:"discount"`
	InterState bool         `json:"interState"`
	TaxLines   [][3]any     `json:"taxLines"` // name, rate, paise
	TotalPaise int64        `json:"totalPaise"`
}

// The expected values were worked out with exact fractions. The app runs the
// same file in test/gst_rules_test.dart.
func TestGSTCases(t *testing.T) {
	raw, err := os.ReadFile("testdata/gst_cases.json")
	if err != nil {
		t.Fatal(err)
	}
	var cases []gstCase
	if err := json.Unmarshal(raw, &cases); err != nil {
		t.Fatal(err)
	}
	for i, c := range cases {
		m := InvoiceMoney{Discount: c.Discount, PerItemTax: true, GSTRules: 1,
			InterState: c.InterState, ByRate: map[float64]float64{}}
		for _, it := range c.Items {
			m.ByRate[it[3]] += float64(ToPaise(it[0]*it[1]*(1-it[2]/100))) / 100
		}
		lines := m.TaxLines("27")
		if len(lines) != len(c.TaxLines) {
			t.Fatalf("case %d: %v, want %v", i, lines, c.TaxLines)
		}
		for j, want := range c.TaxLines {
			got := lines[j]
			if got.Name != want[0] || got.Rate != want[1] || float64(got.Paise) != want[2] {
				t.Errorf("case %d line %d: %v, want %v", i, j, got, want)
			}
		}
		if got := ToPaise(m.Grand()); got != c.TotalPaise {
			t.Errorf("case %d total: %d, want %d", i, got, c.TotalPaise)
		}
	}
}

func TestPlaceOfSupply(t *testing.T) {
	p := func(s string) *string { return &s }
	gs := GarageSettings{Profile: Profile{GSTIN: "27ABCDE1234F1Z5"}}
	cases := []struct {
		name  string
		gs    GarageSettings
		c     Customer
		code  string
		inter bool
	}{
		{"nothing recorded is local", gs, Customer{}, "27", false},
		{"same state", gs, Customer{StateCode: p("27")}, "27", false},
		{"other state", gs, Customer{StateCode: p("29")}, "29", true},
		{"GSTIN wins over the state", gs, Customer{GSTIN: p("24ABCDE1234F1Z5"), StateCode: p("27")}, "24", true},
		{"old bad GSTIN is ignored", gs, Customer{GSTIN: p("24ABC")}, "27", false},
		{"garage without GSTIN", GarageSettings{}, Customer{StateCode: p("29")}, "", false},
		{"composition garage", GarageSettings{Profile: gs.Profile, CompositionScheme: true}, Customer{StateCode: p("29")}, "", false},
	}
	for _, tc := range cases {
		if code, inter := PlaceOfSupply(tc.gs, tc.c); code != tc.code || inter != tc.inter {
			t.Errorf("%s: %q %v, want %q %v", tc.name, code, inter, tc.code, tc.inter)
		}
	}
	if l := GSTLines(map[float64]float64{18: 100}, 0, false, "04"); l[1].Name != "UTGST" {
		t.Errorf("Chandigarh: %v", l)
	}
}

func TestValidHSN(t *testing.T) {
	for v, want := range map[string]bool{"8708": true, "870830": true, "87083000": true,
		"": false, "870": false, "87083": false, "87O8": false, "870830000": false, "८७०८": false} {
		if ValidHSN(v) != want {
			t.Errorf("ValidHSN(%q) = %v", v, !want)
		}
	}
}
