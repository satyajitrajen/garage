package config

import "testing"

func TestFreeUntil(t *testing.T) {
	t.Setenv("DATABASE_URL", "x")
	t.Setenv("JWT_SECRET", "0123456789abcdef")
	cfg, err := Load()
	if err != nil || !cfg.FreeUntil.IsZero() {
		t.Fatalf("unset: %v %v", cfg.FreeUntil, err)
	}
	t.Setenv("FREE_UNTIL", "2027-03-31")
	cfg, err = Load()
	if err != nil || cfg.FreeUntil.UTC().Format("2006-01-02 15:04:05") != "2027-03-31 18:29:59" {
		t.Fatalf("set: %v %v", cfg.FreeUntil, err)
	}
	t.Setenv("FREE_UNTIL", "open")
	if cfg, err = Load(); err != nil || !cfg.FreeOpen || !cfg.FreeUntil.IsZero() {
		t.Fatalf("open: %+v %v", cfg, err)
	}
	t.Setenv("FREE_UNTIL", "31/03/2027")
	if _, err = Load(); err == nil {
		t.Fatal("a wrong date must stop the server from starting")
	}
}
