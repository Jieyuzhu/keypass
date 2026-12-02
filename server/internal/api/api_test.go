package api_test

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"vaultpass-server/internal/api"
	"vaultpass-server/internal/auth"
	"vaultpass-server/internal/config"
	"vaultpass-server/internal/store"
)

func setupTestServer(t *testing.T, maxAttempt int) (*httptest.Server, string) {
	t.Helper()
	dbPath := filepath.Join(t.TempDir(), "test.db")
	db, err := store.OpenDB(dbPath)
	if err != nil {
		t.Fatalf("open db: %v", err)
	}
	t.Cleanup(func() { _ = db.Close() })

	cfg := config.Config{
		JWTSecret:       []byte("test-secret-key-32-bytes-minimum!!"),
		TokenTTL:        time.Hour,
		MaxLoginAttempt: maxAttempt,
		LockoutBase:     5 * time.Second,
		MaxBodyBytes:    1024 * 1024,
	}
	repo := store.NewRepository(db)
	authSvc := auth.NewService(cfg.JWTSecret, cfg.TokenTTL)
	limiter := auth.NewLoginRateLimiter(cfg.MaxLoginAttempt, cfg.LockoutBase)
	router := api.NewRouter(repo, authSvc, limiter, cfg)

	ts := httptest.NewServer(router)
	t.Cleanup(ts.Close)
	return ts, dbPath
}

func doJSON(t *testing.T, method, url, token string, body any) *http.Response {
	t.Helper()
	var buf bytes.Buffer
	if body != nil {
		if err := json.NewEncoder(&buf).Encode(body); err != nil {
			t.Fatalf("encode body: %v", err)
		}
	}
	req, err := http.NewRequest(method, url, &buf)
	if err != nil {
		t.Fatalf("new request: %v", err)
	}
	req.Header.Set("Content-Type", "application/json")
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatalf("do request %s %s: %v", method, url, err)
	}
	return resp
}

func TestZeroKnowledgeAuthSyncAndConflicts(t *testing.T) {
	ts, dbPath := setupTestServer(t, 5)

	// 1. Query params for unknown user -> returns deterministic pseudo-params (200)
	resp := doJSON(t, http.MethodPost, ts.URL+"/api/v1/auth/params", "", map[string]any{
		"email": "alice@example.com",
	})
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 for unknown params, got %d", resp.StatusCode)
	}
	_ = resp.Body.Close()

	// 2. Register user
	regResp := doJSON(t, http.MethodPost, ts.URL+"/api/v1/auth/register", "", map[string]any{
		"email":               "alice@example.com",
		"kdf_algorithm":       "argon2id",
		"kdf_salt":            "c2FsdDEyMzQ1Njc4OTA=",
		"kdf_memory_kb":       65536,
		"kdf_iterations":      3,
		"kdf_parallelism":     1,
		"auth_key":            "client-derived-auth-key-32-chars",
		"encrypted_vault_key": "ZW5jcnlwdGVkX3ZhdWx0X2tleQ==",
		"vault_key_nonce":     "bm9uY2UxMjM0NTY=",
		"key_version":         1,
	})
	if regResp.StatusCode != http.StatusCreated {
		t.Fatalf("expected 201 on register, got %d", regResp.StatusCode)
	}
	var authOut struct {
		Token             string `json:"token"`
		UserID            string `json:"user_id"`
		EncryptedVaultKey string `json:"encrypted_vault_key"`
	}
	if err := json.NewDecoder(regResp.Body).Decode(&authOut); err != nil {
		t.Fatalf("decode register: %v", err)
	}
	_ = regResp.Body.Close()
	if authOut.Token == "" {
		t.Fatal("expected jwt token")
	}

	// 3. Params for registered user returns stored salt
	pResp := doJSON(t, http.MethodPost, ts.URL+"/api/v1/auth/params", "", map[string]any{
		"email": "alice@example.com",
	})
	var pOut struct {
		KDFSalt string `json:"kdf_salt"`
	}
	_ = json.NewDecoder(pResp.Body).Decode(&pOut)
	_ = pResp.Body.Close()
	if pOut.KDFSalt != "c2FsdDEyMzQ1Njc4OTA=" {
		t.Fatalf("unexpected salt: %s", pOut.KDFSalt)
	}

	// 4. Push ciphertext entry from Device A
	pushResp := doJSON(t, http.MethodPost, ts.URL+"/api/v1/sync/push", authOut.Token, map[string]any{
		"entries": []map[string]any{
			{
				"id":                "entry-1",
				"encrypted_payload": "CIPHER_GITHUB_BLOB_V1",
				"nonce":             "nonce-1",
				"key_version":       1,
				"base_revision":     0,
				"created_at":        1700000000000,
				"updated_at":        1700000000000,
				"deleted_at":        nil,
			},
		},
	})
	if pushResp.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 on push, got %d", pushResp.StatusCode)
	}
	var pushOut store.PushResult
	_ = json.NewDecoder(pushResp.Body).Decode(&pushOut)
	_ = pushResp.Body.Close()
	if len(pushOut.Accepted) != 1 || pushOut.Accepted[0].Revision != 1 || pushOut.LatestSeq != 1 {
		t.Fatalf("unexpected push result: %+v", pushOut)
	}

	// 5. Device B logs in and pulls since 0
	loginResp := doJSON(t, http.MethodPost, ts.URL+"/api/v1/auth/login", "", map[string]any{
		"email":    "alice@example.com",
		"auth_key": "client-derived-auth-key-32-chars",
	})
	if loginResp.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 on login, got %d", loginResp.StatusCode)
	}
	var loginOut struct {
		Token             string `json:"token"`
		EncryptedVaultKey string `json:"encrypted_vault_key"`
	}
	_ = json.NewDecoder(loginResp.Body).Decode(&loginOut)
	_ = loginResp.Body.Close()

	pullResp := doJSON(t, http.MethodGet, ts.URL+"/api/v1/sync?since=0", loginOut.Token, nil)
	if pullResp.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 on pull, got %d", pullResp.StatusCode)
	}
	var pullOut struct {
		Entries   []store.VaultEntry `json:"entries"`
		LatestSeq int64              `json:"latest_seq"`
	}
	_ = json.NewDecoder(pullResp.Body).Decode(&pullOut)
	_ = pullResp.Body.Close()
	if len(pullOut.Entries) != 1 || pullOut.Entries[0].EncryptedPayload != "CIPHER_GITHUB_BLOB_V1" {
		t.Fatalf("unexpected pull entries: %+v", pullOut)
	}

	// 6. Device A updates entry-1 -> revision becomes 2
	updResp := doJSON(t, http.MethodPost, ts.URL+"/api/v1/sync/push", authOut.Token, map[string]any{
		"entries": []map[string]any{
			{
				"id":                "entry-1",
				"encrypted_payload": "CIPHER_GITHUB_BLOB_V2",
				"nonce":             "nonce-2",
				"key_version":       1,
				"base_revision":     1,
				"created_at":        1700000000000,
				"updated_at":        1700000005000,
				"deleted_at":        nil,
			},
		},
	})
	_ = updResp.Body.Close()

	// 7. Device B pushes stale base_revision=1 -> gets conflict with server_entry rev=2
	conflictResp := doJSON(t, http.MethodPost, ts.URL+"/api/v1/sync/push", loginOut.Token, map[string]any{
		"entries": []map[string]any{
			{
				"id":                "entry-1",
				"encrypted_payload": "CIPHER_STALE_CONFLICT",
				"nonce":             "nonce-3",
				"key_version":       1,
				"base_revision":     1,
				"created_at":        1700000000000,
				"updated_at":        1700000006000,
				"deleted_at":        nil,
			},
		},
	})
	var conflictOut store.PushResult
	_ = json.NewDecoder(conflictResp.Body).Decode(&conflictOut)
	_ = conflictResp.Body.Close()
	if len(conflictOut.Conflicts) != 1 || conflictOut.Conflicts[0].ServerEntry.Revision != 2 {
		t.Fatalf("expected optimistic lock conflict, got: %+v", conflictOut)
	}

	// 8. Soft delete tombstone propagates
	delTS := int64(1700000010000)
	delResp := doJSON(t, http.MethodPost, ts.URL+"/api/v1/sync/push", authOut.Token, map[string]any{
		"entries": []map[string]any{
			{
				"id":                "entry-1",
				"encrypted_payload": "CIPHER_TOMBSTONE",
				"nonce":             "nonce-4",
				"key_version":       1,
				"base_revision":     2,
				"created_at":        1700000000000,
				"updated_at":        delTS,
				"deleted_at":        delTS,
			},
		},
	})
	var delOut store.PushResult
	_ = json.NewDecoder(delResp.Body).Decode(&delOut)
	_ = delResp.Body.Close()
	if len(delOut.Accepted) != 1 || delOut.Accepted[0].DeletedAt == nil {
		t.Fatalf("expected tombstone accepted, got: %+v", delOut)
	}

	// 9. Verify server SQLite does not contain auth_key in plaintext
	db, err := store.OpenDB(dbPath)
	if err != nil {
		t.Fatalf("reopen db: %v", err)
	}
	defer db.Close()
	var verifier string
	if err := db.QueryRow(`SELECT auth_verifier_hash FROM users WHERE email = 'alice@example.com'`).Scan(&verifier); err != nil {
		t.Fatalf("query verifier: %v", err)
	}
	if strings.Contains(verifier, "client-derived-auth-key") || !strings.HasPrefix(verifier, "$argon2id$") {
		t.Fatalf("expected argon2id verifier hash, got %s", verifier)
	}
}

func TestLoginRateLimiting(t *testing.T) {
	ts, _ := setupTestServer(t, 3)

	regResp := doJSON(t, http.MethodPost, ts.URL+"/api/v1/auth/register", "", map[string]any{
		"email":               "bob@example.com",
		"kdf_algorithm":       "argon2id",
		"kdf_salt":            "c2FsdDEyMzQ1Njc4OTA=",
		"kdf_memory_kb":       65536,
		"kdf_iterations":      3,
		"kdf_parallelism":     1,
		"auth_key":            "bob-valid-auth-key-32-chars",
		"encrypted_vault_key": "ZW5jcnlwdGVk",
		"vault_key_nonce":     "bm9uY2UxMjM0NTY=",
		"key_version":         1,
	})
	if regResp.StatusCode != http.StatusCreated {
		t.Fatalf("register failed: %d", regResp.StatusCode)
	}
	_ = regResp.Body.Close()

	for i := 1; i <= 2; i++ {
		resp := doJSON(t, http.MethodPost, ts.URL+"/api/v1/auth/login", "", map[string]any{
			"email":    "bob@example.com",
			"auth_key": "wrong-auth-key-attempt",
		})
		_ = resp.Body.Close()
		if resp.StatusCode != http.StatusUnauthorized {
			t.Fatalf("attempt %d expected 401, got %d", i, resp.StatusCode)
		}
	}

	// 3rd failure triggers lockout (429)
	resp3 := doJSON(t, http.MethodPost, ts.URL+"/api/v1/auth/login", "", map[string]any{
		"email":    "bob@example.com",
		"auth_key": "wrong-auth-key-attempt",
	})
	_ = resp3.Body.Close()
	if resp3.StatusCode != http.StatusTooManyRequests {
		t.Fatalf("3rd failure expected 429, got %d", resp3.StatusCode)
	}

	// Even valid password is blocked while locked out
	resp4 := doJSON(t, http.MethodPost, ts.URL+"/api/v1/auth/login", "", map[string]any{
		"email":    "bob@example.com",
		"auth_key": "bob-valid-auth-key-32-chars",
	})
	_ = resp4.Body.Close()
	if resp4.StatusCode != http.StatusTooManyRequests {
		t.Fatalf("expected 429 during lockout, got %d", resp4.StatusCode)
	}
}

func TestDeleteAccount(t *testing.T) {
	ts, _ := setupTestServer(t, 5)

	regResp := doJSON(t, http.MethodPost, ts.URL+"/api/v1/auth/register", "", map[string]any{
		"email":               "charlie@example.com",
		"kdf_algorithm":       "argon2id",
		"kdf_salt":            "c2FsdDEyMzQ1Njc4OTA=",
		"kdf_memory_kb":       65536,
		"kdf_iterations":      3,
		"kdf_parallelism":     1,
		"auth_key":            "charlie-valid-auth-key-32-chars",
		"encrypted_vault_key": "ZW5jcnlwdGVk",
		"vault_key_nonce":     "bm9uY2UxMjM0NTY=",
		"key_version":         1,
	})
	if regResp.StatusCode != http.StatusCreated {
		t.Fatalf("register failed: %d", regResp.StatusCode)
	}
	var regOut struct {
		Token string `json:"token"`
	}
	_ = json.NewDecoder(regResp.Body).Decode(&regOut)
	_ = regResp.Body.Close()

	// Push an encrypted entry
	pushResp := doJSON(t, http.MethodPost, ts.URL+"/api/v1/sync/push", regOut.Token, map[string]any{
		"entries": []map[string]any{
			{
				"id":                "entry-del-1",
				"encrypted_payload": "CIPHER_BLOB",
				"nonce":             "nonce-1",
				"key_version":       1,
				"base_revision":     0,
				"created_at":        1700000000000,
				"updated_at":        1700000000000,
			},
		},
	})
	_ = pushResp.Body.Close()

	// Wrong auth_key must be rejected
	badDel := doJSON(t, http.MethodDelete, ts.URL+"/api/v1/account", regOut.Token, map[string]any{
		"auth_key": "wrong-auth-key",
	})
	_ = badDel.Body.Close()
	if badDel.StatusCode != http.StatusUnauthorized {
		t.Fatalf("expected 401 for wrong auth_key, got %d", badDel.StatusCode)
	}

	// Valid auth_key deletes user and all entries
	okDel := doJSON(t, http.MethodDelete, ts.URL+"/api/v1/account", regOut.Token, map[string]any{
		"auth_key": "charlie-valid-auth-key-32-chars",
	})
	_ = okDel.Body.Close()
	if okDel.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 on delete account, got %d", okDel.StatusCode)
	}

	// Subsequent login must fail
	loginAfter := doJSON(t, http.MethodPost, ts.URL+"/api/v1/auth/login", "", map[string]any{
		"email":    "charlie@example.com",
		"auth_key": "charlie-valid-auth-key-32-chars",
	})
	_ = loginAfter.Body.Close()
	if loginAfter.StatusCode != http.StatusUnauthorized {
		t.Fatalf("expected 401 after account deletion, got %d", loginAfter.StatusCode)
	}
}
