package itest

import (
	"bytes"
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"database/sql"
	"encoding/hex"
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"testing"

	embeddedpostgres "github.com/fergusstrange/embedded-postgres"
	"github.com/jackc/pgx/v5/pgxpool"
	_ "github.com/jackc/pgx/v5/stdlib"
	"github.com/pressly/goose/v3"

	"garage-backend/internal/api"
	"garage-backend/internal/auth"
	"garage-backend/internal/config"
	"garage-backend/internal/models"
	"garage-backend/internal/store"
	"garage-backend/migrations"
)

const testDBPort = 54329
const testDBURL = "postgres://postgres:postgres@localhost:54329/garage_test?sslmode=disable"

// webhookSecret is the shared server's RAZORPAY_WEBHOOK_SECRET: the endpoint
// fails closed without one, so tests sign payloads with postWebhook.
const webhookSecret = "test-razorpay-webhook-secret"

var ctx = context.Background()
var pool *pgxpool.Pool

// apiStore is the store the test server uses.
var apiStore *store.Store
var ts *httptest.Server

func TestMain(m *testing.M) {
	os.Exit(runTests(m))
}

func runTests(m *testing.M) int {
	// BinariesPath points at a stable pre-extracted dir: Start() wipes the
	// runtime path every run and its pg_ctl existence check misses the
	// Windows .exe, which would otherwise force a full re-extract (flaky
	// file locks) on every invocation. Seed the dir once from the cached
	// .embedded-pg archive; it is gitignored and never wiped.
	binaries, err := filepath.Abs(filepath.Join("..", ".embedded-pg-bin"))
	if err != nil {
		panic("binaries path: " + err.Error())
	}
	pg := embeddedpostgres.NewDatabase(
		embeddedpostgres.DefaultConfig().
			Port(testDBPort).
			Database("garage_test").
			RuntimePath(filepath.Join("..", ".embedded-pg")).
			BinariesPath(binaries),
	)
	if err := pg.Start(); err != nil {
		panic("start embedded postgres: " + err.Error())
	}
	defer pg.Stop()

	sqlDB, err := sql.Open("pgx", testDBURL)
	if err != nil {
		panic("open migrations db: " + err.Error())
	}
	defer sqlDB.Close()
	goose.SetBaseFS(migrations.FS)
	if err := goose.SetDialect("postgres"); err != nil {
		panic("goose dialect: " + err.Error())
	}
	if err := goose.UpContext(ctx, sqlDB, "."); err != nil {
		panic("goose up: " + err.Error())
	}

	pool, err = pgxpool.New(ctx, testDBURL)
	if err != nil {
		panic("connect pool: " + err.Error())
	}
	defer pool.Close()

	apiStore = store.New(pool)
	ts = httptest.NewServer(api.NewRouter(&api.Server{
		Store:  apiStore,
		Issuer: auth.NewTokenIssuer("test-secret-16-chars"),
		Config: config.Config{RazorpayWebhookSecret: webhookSecret},
	}))
	defer ts.Close()

	return m.Run()
}

func truncate(t *testing.T) {
	t.Helper()
	if _, err := pool.Exec(ctx,
		`TRUNCATE users, garages, memberships, refresh_tokens, garage_settings,
		customers, vehicles, staff_members, attendance_records, salary_advances,
		job_cards, job_card_items, quotations, quotation_items, invoices,
		invoice_items, payments, expenses, catalog_items,
		email_verifications, password_resets, garage_invites, doc_sequences,
		audit_log, subscriptions, subscription_events CASCADE`); err != nil {
		t.Fatalf("truncate: %v", err)
	}
}

// seedPayment inserts a payment row directly (used to set up paid invoices
// before the payments endpoint exists in test order).
func seedPayment(t *testing.T, invoiceID string, amount float64) {
	t.Helper()
	if _, err := pool.Exec(ctx,
		`INSERT INTO payments (invoice_id, amount, mode, payment_date)
		 VALUES ($1,$2,'cash',now())`, invoiceID, amount); err != nil {
		t.Fatalf("seed payment: %v", err)
	}
}

func boolPtr(b bool) *bool { return &b }

func mustUnmarshal(t *testing.T, data []byte, dst any) {
	t.Helper()
	if err := json.Unmarshal(data, dst); err != nil {
		t.Fatalf("decode response %s: %v", data, err)
	}
}

func decodeError(t *testing.T, data []byte) (code, message string) {
	t.Helper()
	var e struct {
		Error struct {
			Code    string `json:"code"`
			Message string `json:"message"`
		} `json:"error"`
	}
	mustUnmarshal(t, data, &e)
	return e.Error.Code, e.Error.Message
}

// doJSON performs a request against the test server. Empty token or garageID
// skips that header.
func doJSON(t *testing.T, method, path, token, garageID string, body any) (int, []byte) {
	t.Helper()
	var buf bytes.Buffer
	if body != nil {
		if err := json.NewEncoder(&buf).Encode(body); err != nil {
			t.Fatal(err)
		}
	}
	req, err := http.NewRequest(method, ts.URL+path, &buf)
	if err != nil {
		t.Fatal(err)
	}
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	if garageID != "" {
		req.Header.Set("X-Garage-Id", garageID)
	}
	if body != nil {
		req.Header.Set("Content-Type", "application/json")
	}
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatal(err)
	}
	defer resp.Body.Close()
	data, err := io.ReadAll(resp.Body)
	if err != nil {
		t.Fatal(err)
	}
	return resp.StatusCode, data
}

type authResponse struct {
	AccessToken  string              `json:"access_token"`
	RefreshToken string              `json:"refresh_token"`
	User         models.User         `json:"user"`
	Memberships  []models.Membership `json:"memberships"`
}

// postWebhook posts a Razorpay webhook payload to the shared test server,
// signing the exact bytes sent with webhookSecret (HMAC-SHA256 hex, matching
// the handler's verification).
func postWebhook(t *testing.T, body any) (int, []byte) {
	t.Helper()
	return postWebhookEvent(t, "", body)
}

// postWebhookEvent is postWebhook with the event ID in X-Razorpay-Event-Id,
// which is where Razorpay really sends it.
func postWebhookEvent(t *testing.T, eventID string, body any) (int, []byte) {
	t.Helper()
	raw, err := json.Marshal(body)
	if err != nil {
		t.Fatal(err)
	}
	mac := hmac.New(sha256.New, []byte(webhookSecret))
	mac.Write(raw)
	req, err := http.NewRequest("POST", ts.URL+"/api/billing/webhooks/razorpay", bytes.NewReader(raw))
	if err != nil {
		t.Fatal(err)
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("X-Razorpay-Signature", hex.EncodeToString(mac.Sum(nil)))
	if eventID != "" {
		req.Header.Set("X-Razorpay-Event-Id", eventID)
	}
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatal(err)
	}
	defer resp.Body.Close()
	data, err := io.ReadAll(resp.Body)
	if err != nil {
		t.Fatal(err)
	}
	return resp.StatusCode, data
}

func registerOwner(t *testing.T, suffix string) authResponse {
	t.Helper()
	status, data := doJSON(t, "POST", "/api/auth/register", "", "", map[string]string{
		"name":       "Owner " + suffix,
		"email":      "owner-" + suffix + "@test.dev",
		"password":   "password123",
		"garageName": "Garage " + suffix,
	})
	if status != 201 {
		t.Fatalf("register: status %d body %s", status, data)
	}
	var resp authResponse
	mustUnmarshal(t, data, &resp)
	return resp
}

// createStaffSession creates a staff member with the given permission keys
// and logs them in, returning their auth response.
func createStaffSession(t *testing.T, owner authResponse, garageID, suffix string, perms []string) authResponse {
	t.Helper()
	status, data := doJSON(t, "POST", membersURL(garageID), owner.AccessToken, garageID, map[string]any{
		"name": "Staff " + suffix, "email": "staff-" + suffix + "@test.dev",
		"password": "password123", "permissions": perms,
	})
	if status != 201 {
		t.Fatalf("create staff: status %d body %s", status, data)
	}
	status, data = doJSON(t, "POST", "/api/auth/login", "", "", map[string]string{
		"email": "staff-" + suffix + "@test.dev", "password": "password123",
	})
	if status != 200 {
		t.Fatalf("staff login: status %d body %s", status, data)
	}
	var login authResponse
	mustUnmarshal(t, data, &login)
	return login
}
