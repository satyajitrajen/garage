package store

import (
	"context"

	"github.com/jackc/pgx/v5/pgconn"
)

// catalogDefault is one common part seeded into every garage's price list.
// Prices are typical starting points; each garage edits them in the price list.
type catalogDefault struct {
	Name       string
	Category   string
	Unit       string
	PartNumber string
	UnitPrice  float64
	TaxPercent float64
	HSNCode    string
}

// defaultCatalog is the spare parts, oils and battery every workshop stocks.
// Labour rates are left out because they differ by garage.
var defaultCatalog = []catalogDefault{
	{"Synthetic Engine Oil (5W-30 / 5W-40)", "fluids", "Can (3.5L)", "OIL-SYN-5W30", 2850, 18, "271019"},
	{"Mineral Engine Oil (15W-40 / 20W-50)", "fluids", "Can (3.5L)", "OIL-MIN-15W40", 1450, 18, "271019"},
	{"Radiator Coolant (Premixed Concentrate)", "fluids", "Ltr", "CLNT-PRE-1L", 380, 18, "382000"},
	{"Brake Fluid DOT 4", "fluids", "Bottle (500ml)", "BRK-DOT4-500", 280, 18, "381900"},
	{"Gear Oil / Transmission Fluid 80W-90", "fluids", "Ltr", "GEAR-80W90-1L", 750, 18, "271019"},
	{"Engine Oil Filter (OEM)", "sparePart", "Pcs", "FLTR-OIL-OEM", 320, 18, "842123"},
	{"Engine Air Filter Element", "sparePart", "Pcs", "FLTR-AIR-STD", 480, 18, "842131"},
	{"Cabin AC Filter (Carbon Treated)", "sparePart", "Pcs", "FLTR-AC-CARB", 550, 18, "842139"},
	{"Front Disc Brake Pads (Set of 4)", "sparePart", "Set", "BRK-PAD-FRT", 1850, 18, "870830"},
	{"Rear Brake Shoe Set", "sparePart", "Set", "BRK-SHOE-RR", 1200, 18, "870830"},
	{"Spark Plugs (Iridium Set of 4)", "sparePart", "Set", "SPK-PLUG-IRID", 1400, 18, "851110"},
	{"Silicone Wiper Blade Pair (Frameless)", "sparePart", "Pair", "WIP-BLD-PR", 650, 18, "851240"},
	{"Car Battery 12V 45Ah (With Old Battery Buyback)", "tyresBattery", "Pcs", "BAT-12V45AH", 4200, 18, "850710"},
}

// DefaultCatalogCount is how many common parts a new garage receives.
func DefaultCatalogCount() int { return len(defaultCatalog) }

type sqlExec interface {
	Exec(ctx context.Context, sql string, arguments ...any) (pgconn.CommandTag, error)
}

// SeedUnseededCatalogs inserts the common parts for every garage that has
// not been seeded yet. A garage that already removed an item is left alone.
func (s *Store) SeedUnseededCatalogs(ctx context.Context) error {
	return applyDefaultCatalog(ctx, s.Pool, "")
}

func applyDefaultCatalog(ctx context.Context, ex sqlExec, garageID string) error {
	names := make([]string, len(defaultCatalog))
	categories := make([]string, len(defaultCatalog))
	prices := make([]float64, len(defaultCatalog))
	units := make([]string, len(defaultCatalog))
	partNumbers := make([]string, len(defaultCatalog))
	taxes := make([]float64, len(defaultCatalog))
	hsnCodes := make([]string, len(defaultCatalog))
	for i, item := range defaultCatalog {
		names[i] = item.Name
		categories[i] = item.Category
		prices[i] = item.UnitPrice
		units[i] = item.Unit
		partNumbers[i] = item.PartNumber
		taxes[i] = item.TaxPercent
		hsnCodes[i] = item.HSNCode
	}
	var only *string
	if garageID != "" {
		only = &garageID
	}
	if _, err := ex.Exec(ctx, `
		INSERT INTO catalog_items (garage_id, name, category, unit_price, unit, is_labour, part_number, tax_percent, hsn_code)
		SELECT g.id, v.name, v.category, v.unit_price, v.unit, false, v.part_number, v.tax_percent, v.hsn_code
		FROM garages g
		CROSS JOIN (
			SELECT * FROM unnest($1::text[], $2::text[], $3::float8[], $4::text[], $5::text[], $6::float8[], $8::text[])
				AS t(name, category, unit_price, unit, part_number, tax_percent, hsn_code)
		) v
		WHERE g.catalog_seeded_at IS NULL
		  AND ($7::uuid IS NULL OR g.id = $7::uuid)
		  AND NOT EXISTS (
			SELECT 1 FROM catalog_items c
			WHERE c.garage_id = g.id AND lower(c.name) = lower(v.name)
		  )`, names, categories, prices, units, partNumbers, taxes, only, hsnCodes); err != nil {
		return err
	}
	_, err := ex.Exec(ctx, `
		UPDATE garages SET catalog_seeded_at = now()
		WHERE catalog_seeded_at IS NULL
		  AND ($1::uuid IS NULL OR id = $1::uuid)`, only)
	return err
}
