package config

import "testing"

func TestFreeUntil(t *testing.T) {
	t.Setenv("DATABASE_URL", "x")
	t.Setenv("JWT_SECRET", "0123456789abcdef")
	t.Setenv("FREE_UNTIL", "2027-03-31")
	cfg, err := Load()
	if err != nil || cfg.Free.End() == nil {
		t.Fatalf("set: %+v %v", cfg.Free, err)
	}
	t.Setenv("FREE_UNTIL", "31/03/2027")
	if _, err = Load(); err == nil {
		t.Fatal("a wrong date must stop the server from starting")
	}
}
