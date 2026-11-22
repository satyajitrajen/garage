package itest

import (
	"testing"

	"garage-backend/internal/models"
	"garage-backend/internal/store"
)

func TestCatalogList(t *testing.T) {
	truncate(t)
	owner := registerOwner(t, "cat1")
	garageID := owner.Memberships[0].GarageID

	status, data := doJSON(t, "GET", "/api/catalog", owner.AccessToken, garageID, nil)
	if status != 200 {
		t.Fatalf("empty catalog: status %d body %s", status, data)
	}
	var list struct {
		Items []models.CatalogItem `json:"items"`
	}
	mustUnmarshal(t, data, &list)
	if len(list.Items) != store.DefaultCatalogCount() {
		t.Fatalf("catalog defaults: got %d want %d (%+v)", len(list.Items), store.DefaultCatalogCount(), list.Items)
	}
	var oilFilter *models.CatalogItem
	for i := range list.Items {
		if list.Items[i].Name == "Engine Oil Filter (OEM)" {
			oilFilter = &list.Items[i]
			break
		}
	}
	if oilFilter == nil || oilFilter.Category != "sparePart" || oilFilter.UnitPrice != 320 || oilFilter.TaxPercent != 18 {
		t.Fatalf("oil filter default: %+v", oilFilter)
	}

	if _, err := pool.Exec(ctx,
		`INSERT INTO catalog_items (garage_id, name, category, unit_price)
		 VALUES ($1,'Engine Oil 5W-40','fluids',450)`, garageID); err != nil {
		t.Fatal(err)
	}
	status, data = doJSON(t, "GET", "/api/catalog", owner.AccessToken, garageID, nil)
	if status != 200 {
		t.Fatalf("catalog: status %d body %s", status, data)
	}
	mustUnmarshal(t, data, &list)
	if len(list.Items) != store.DefaultCatalogCount()+1 {
		t.Fatalf("catalog = %d items, want %d", len(list.Items), store.DefaultCatalogCount()+1)
	}
	found := false
	for _, item := range list.Items {
		if item.Name == "Engine Oil 5W-40" && item.UnitPrice == 450 {
			found = true
		}
	}
	if !found {
		t.Fatalf("added oil missing: %+v", list.Items)
	}
}

func TestDefaultCatalogSeedsExistingGarageOnce(t *testing.T) {
	truncate(t)
	var garageID string
	if err := pool.QueryRow(ctx, `INSERT INTO garages (name) VALUES ('Old Garage') RETURNING id`).Scan(&garageID); err != nil {
		t.Fatal(err)
	}
	if _, err := pool.Exec(ctx,
		`INSERT INTO catalog_items (garage_id, name, category, unit_price, unit, tax_percent)
		 VALUES ($1, 'Engine Oil Filter (OEM)', 'sparePart', 999, 'Pcs', 18)`, garageID); err != nil {
		t.Fatal(err)
	}
	st := store.New(pool)
	if err := st.SeedUnseededCatalogs(ctx); err != nil {
		t.Fatal(err)
	}
	var n int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM catalog_items WHERE garage_id = $1`, garageID).Scan(&n); err != nil {
		t.Fatal(err)
	}
	if n != store.DefaultCatalogCount() {
		t.Fatalf("seeded count %d, want %d", n, store.DefaultCatalogCount())
	}
	var price float64
	if err := pool.QueryRow(ctx,
		`SELECT unit_price FROM catalog_items WHERE garage_id = $1 AND name = 'Engine Oil Filter (OEM)'`,
		garageID).Scan(&price); err != nil {
		t.Fatal(err)
	}
	if price != 999 {
		t.Fatalf("existing oil filter price overwritten: %v", price)
	}
	if _, err := pool.Exec(ctx,
		`DELETE FROM catalog_items WHERE garage_id = $1 AND part_number = 'FLTR-AIR-STD'`, garageID); err != nil {
		t.Fatal(err)
	}
	if err := st.SeedUnseededCatalogs(ctx); err != nil {
		t.Fatal(err)
	}
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM catalog_items WHERE garage_id = $1`, garageID).Scan(&n); err != nil {
		t.Fatal(err)
	}
	if n != store.DefaultCatalogCount()-1 {
		t.Fatalf("removed part came back, count %d", n)
	}
}
