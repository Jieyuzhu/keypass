package api

import (
	"encoding/json"
	"net/http"
	"strconv"

	"vaultpass-server/internal/store"
)

type pushRequest struct {
	Entries []store.PushEntryInput `json:"entries"`
}

func (s *Server) handleSyncPull(w http.ResponseWriter, r *http.Request) {
	claims := claimsFromContext(r.Context())
	if claims == nil {
		writeError(w, http.StatusUnauthorized, "unauthorized")
		return
	}

	var sinceSeq int64
	if raw := r.URL.Query().Get("since"); raw != "" {
		parsed, err := strconv.ParseInt(raw, 10, 64)
		if err != nil || parsed < 0 {
			writeError(w, http.StatusBadRequest, "invalid since cursor")
			return
		}
		sinceSeq = parsed
	}

	entries, latestSeq, err := s.repo.ListChangesSince(r.Context(), claims.UserID, sinceSeq)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "failed to list changes")
		return
	}

	writeJSON(w, http.StatusOK, map[string]any{
		"entries":    entries,
		"latest_seq": latestSeq,
	})
}

func (s *Server) handleSyncPush(w http.ResponseWriter, r *http.Request) {
	claims := claimsFromContext(r.Context())
	if claims == nil {
		writeError(w, http.StatusUnauthorized, "unauthorized")
		return
	}

	var req pushRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeError(w, http.StatusBadRequest, "invalid json body")
		return
	}

	for _, e := range req.Entries {
		if e.ID == "" || e.EncryptedPayload == "" || e.Nonce == "" {
			writeError(w, http.StatusBadRequest, "each entry requires id, encrypted_payload, and nonce")
			return
		}
		if e.KeyVersion < 1 {
			writeError(w, http.StatusBadRequest, "invalid key_version")
			return
		}
	}

	res, err := s.repo.PushEntries(r.Context(), claims.UserID, req.Entries)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "failed to push entries")
		return
	}

	writeJSON(w, http.StatusOK, res)
}
