package api

import (
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"strings"
	"time"

	"github.com/google/uuid"
	"vaultpass-server/internal/store"
)

type authParamsRequest struct {
	Email string `json:"email"`
}

type authParamsResponse struct {
	KDFAlgorithm   string `json:"kdf_algorithm"`
	KDFSalt        string `json:"kdf_salt"`
	KDFMemoryKB    int    `json:"kdf_memory_kb"`
	KDFIterations  int    `json:"kdf_iterations"`
	KDFParallelism int    `json:"kdf_parallelism"`
}

type registerRequest struct {
	Email             string `json:"email"`
	KDFAlgorithm      string `json:"kdf_algorithm"`
	KDFSalt           string `json:"kdf_salt"`
	KDFMemoryKB       int    `json:"kdf_memory_kb"`
	KDFIterations     int    `json:"kdf_iterations"`
	KDFParallelism    int    `json:"kdf_parallelism"`
	AuthKey           string `json:"auth_key"`
	EncryptedVaultKey string `json:"encrypted_vault_key"`
	VaultKeyNonce     string `json:"vault_key_nonce"`
	KeyVersion        int    `json:"key_version"`
}

type loginRequest struct {
	Email   string `json:"email"`
	AuthKey string `json:"auth_key"`
}

type authSuccessResponse struct {
	Token             string `json:"token"`
	UserID            string `json:"user_id"`
	Email             string `json:"email"`
	EncryptedVaultKey string `json:"encrypted_vault_key"`
	VaultKeyNonce     string `json:"vault_key_nonce"`
	KeyVersion        int    `json:"key_version"`
}

func (s *Server) handleAuthParams(w http.ResponseWriter, r *http.Request) {
	var req authParamsRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeError(w, http.StatusBadRequest, "invalid json body")
		return
	}
	email := strings.ToLower(strings.TrimSpace(req.Email))
	if !strings.Contains(email, "@") {
		writeError(w, http.StatusBadRequest, "invalid email")
		return
	}

	user, err := s.repo.GetUserByEmail(r.Context(), email)
	if errors.Is(err, store.ErrUserNotFound) {
		// Return deterministic pseudo-params to avoid leaking email registration status.
		writeJSON(w, http.StatusOK, authParamsResponse{
			KDFAlgorithm:   "argon2id",
			KDFSalt:        s.authSvc.PseudoSaltForUnknownEmail(email),
			KDFMemoryKB:    65536,
			KDFIterations:  3,
			KDFParallelism: 1,
		})
		return
	}
	if err != nil {
		writeError(w, http.StatusInternalServerError, "failed to load params")
		return
	}

	writeJSON(w, http.StatusOK, authParamsResponse{
		KDFAlgorithm:   user.KDFAlgorithm,
		KDFSalt:        user.KDFSalt,
		KDFMemoryKB:    user.KDFMemoryKB,
		KDFIterations:  user.KDFIterations,
		KDFParallelism: user.KDFParallelism,
	})
}

func (s *Server) handleRegister(w http.ResponseWriter, r *http.Request) {
	var req registerRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeError(w, http.StatusBadRequest, "invalid json body")
		return
	}

	email := strings.ToLower(strings.TrimSpace(req.Email))
	if !strings.Contains(email, "@") || len(email) > 254 {
		writeError(w, http.StatusBadRequest, "invalid email")
		return
	}
	if req.KDFAlgorithm != "argon2id" || req.KDFSalt == "" || req.EncryptedVaultKey == "" || req.VaultKeyNonce == "" {
		writeError(w, http.StatusBadRequest, "missing required cryptographic parameters")
		return
	}
	if req.KDFMemoryKB < 1024 || req.KDFIterations < 1 || req.KDFParallelism < 1 {
		writeError(w, http.StatusBadRequest, "invalid kdf parameters")
		return
	}
	if req.KeyVersion < 1 {
		req.KeyVersion = 1
	}

	verifierHash, err := s.authSvc.HashAuthKey(req.AuthKey)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid auth_key")
		return
	}

	user := store.User{
		ID:                uuid.NewString(),
		Email:             email,
		KDFAlgorithm:      req.KDFAlgorithm,
		KDFSalt:           req.KDFSalt,
		KDFMemoryKB:       req.KDFMemoryKB,
		KDFIterations:     req.KDFIterations,
		KDFParallelism:    req.KDFParallelism,
		AuthVerifierHash:  verifierHash,
		EncryptedVaultKey: req.EncryptedVaultKey,
		VaultKeyNonce:     req.VaultKeyNonce,
		KeyVersion:        req.KeyVersion,
		CreatedAt:         time.Now().UTC().UnixMilli(),
	}

	if err := s.repo.CreateUser(r.Context(), user); err != nil {
		if errors.Is(err, store.ErrEmailExists) {
			writeError(w, http.StatusConflict, "email already registered")
			return
		}
		writeError(w, http.StatusInternalServerError, "failed to create user")
		return
	}

	token, err := s.authSvc.IssueToken(user.ID, user.Email)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "failed to issue token")
		return
	}

	writeJSON(w, http.StatusCreated, authSuccessResponse{
		Token:             token,
		UserID:            user.ID,
		Email:             user.Email,
		EncryptedVaultKey: user.EncryptedVaultKey,
		VaultKeyNonce:     user.VaultKeyNonce,
		KeyVersion:        user.KeyVersion,
	})
}

func (s *Server) handleLogin(w http.ResponseWriter, r *http.Request) {
	var req loginRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeError(w, http.StatusBadRequest, "invalid json body")
		return
	}

	email := strings.ToLower(strings.TrimSpace(req.Email))
	if email == "" || req.AuthKey == "" {
		writeError(w, http.StatusBadRequest, "email and auth_key are required")
		return
	}

	ipKey := "ip:" + clientIP(r)
	emailKey := "email:" + email
	if allowed, retryAfter := s.limiter.CheckAllowed(ipKey, emailKey); !allowed {
		sec := int(retryAfter.Seconds()) + 1
		w.Header().Set("Retry-After", fmt.Sprintf("%d", sec))
		writeJSON(w, http.StatusTooManyRequests, map[string]any{
			"error":               "too many failed login attempts",
			"retry_after_seconds": sec,
		})
		return
	}

	user, err := s.repo.GetUserByEmail(r.Context(), email)
	if err != nil || !s.authSvc.VerifyAuthKey(req.AuthKey, user.AuthVerifierHash) {
		wait := s.limiter.RecordFailure(ipKey, emailKey)
		if wait > 0 {
			sec := int(wait.Seconds())
			w.Header().Set("Retry-After", fmt.Sprintf("%d", sec))
			writeJSON(w, http.StatusTooManyRequests, map[string]any{
				"error":               "too many failed login attempts",
				"retry_after_seconds": sec,
			})
			return
		}
		writeError(w, http.StatusUnauthorized, "invalid email or master password")
		return
	}

	s.limiter.RecordSuccess(ipKey, emailKey)

	token, err := s.authSvc.IssueToken(user.ID, user.Email)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "failed to issue token")
		return
	}

	writeJSON(w, http.StatusOK, authSuccessResponse{
		Token:             token,
		UserID:            user.ID,
		Email:             user.Email,
		EncryptedVaultKey: user.EncryptedVaultKey,
		VaultKeyNonce:     user.VaultKeyNonce,
		KeyVersion:        user.KeyVersion,
	})
}

type deleteAccountRequest struct {
	AuthKey string `json:"auth_key"`
}

func (s *Server) handleDeleteAccount(w http.ResponseWriter, r *http.Request) {
	claims := claimsFromContext(r.Context())
	if claims == nil {
		writeError(w, http.StatusUnauthorized, "unauthorized")
		return
	}

	var req deleteAccountRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeError(w, http.StatusBadRequest, "invalid json body")
		return
	}
	if req.AuthKey == "" {
		writeError(w, http.StatusBadRequest, "auth_key is required")
		return
	}

	user, err := s.repo.GetUserByID(r.Context(), claims.UserID)
	if errors.Is(err, store.ErrUserNotFound) {
		writeError(w, http.StatusNotFound, "account not found")
		return
	}
	if err != nil {
		writeError(w, http.StatusInternalServerError, "failed to load account")
		return
	}

	if !s.authSvc.VerifyAuthKey(req.AuthKey, user.AuthVerifierHash) {
		writeError(w, http.StatusUnauthorized, "invalid master password")
		return
	}

	if err := s.repo.DeleteUserAndData(r.Context(), claims.UserID); err != nil {
		writeError(w, http.StatusInternalServerError, "failed to delete account")
		return
	}

	writeJSON(w, http.StatusOK, map[string]string{"status": "deleted"})
}
