package store

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"strings"
)

var ErrEmailExists = errors.New("email already registered")
var ErrUserNotFound = errors.New("user not found")

type User struct {
	ID                string
	Email             string
	KDFAlgorithm      string
	KDFSalt           string
	KDFMemoryKB       int
	KDFIterations     int
	KDFParallelism    int
	AuthVerifierHash  string
	EncryptedVaultKey string
	VaultKeyNonce     string
	KeyVersion        int
	CreatedAt         int64
}

type VaultEntry struct {
	ID               string `json:"id"`
	EncryptedPayload string `json:"encrypted_payload"`
	Nonce            string `json:"nonce"`
	KeyVersion       int    `json:"key_version"`
	Revision         int64  `json:"revision"`
	ServerSeq        int64  `json:"server_seq"`
	CreatedAt        int64  `json:"created_at"`
	UpdatedAt        int64  `json:"updated_at"`
	DeletedAt        *int64 `json:"deleted_at"`
}

type PushEntryInput struct {
	ID               string `json:"id"`
	EncryptedPayload string `json:"encrypted_payload"`
	Nonce            string `json:"nonce"`
	KeyVersion       int    `json:"key_version"`
	BaseRevision     int64  `json:"base_revision"`
	CreatedAt        int64  `json:"created_at"`
	UpdatedAt        int64  `json:"updated_at"`
	DeletedAt        *int64 `json:"deleted_at"`
}

type SyncConflict struct {
	ID          string     `json:"id"`
	Reason      string     `json:"reason"`
	ServerEntry VaultEntry `json:"server_entry"`
}

type PushResult struct {
	Accepted  []VaultEntry   `json:"accepted"`
	Conflicts []SyncConflict `json:"conflicts"`
	LatestSeq int64          `json:"latest_seq"`
}

type Repository struct {
	db *sql.DB
}

func NewRepository(db *sql.DB) *Repository {
	return &Repository{db: db}
}

func (r *Repository) CreateUser(ctx context.Context, u User) error {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return fmt.Errorf("begin tx: %w", err)
	}
	defer func() { _ = tx.Rollback() }()

	_, err = tx.ExecContext(ctx, `
		INSERT INTO users (
			id, email, kdf_algorithm, kdf_salt, kdf_memory_kb, kdf_iterations,
			kdf_parallelism, auth_verifier_hash, encrypted_vault_key, vault_key_nonce,
			key_version, created_at
		) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		u.ID, strings.ToLower(strings.TrimSpace(u.Email)), u.KDFAlgorithm, u.KDFSalt,
		u.KDFMemoryKB, u.KDFIterations, u.KDFParallelism, u.AuthVerifierHash,
		u.EncryptedVaultKey, u.VaultKeyNonce, u.KeyVersion, u.CreatedAt,
	)
	if err != nil {
		if strings.Contains(strings.ToLower(err.Error()), "unique") {
			return ErrEmailExists
		}
		return fmt.Errorf("insert user: %w", err)
	}

	if _, err := tx.ExecContext(ctx, `INSERT INTO sync_cursors (user_id, last_seq) VALUES (?, 0)`, u.ID); err != nil {
		return fmt.Errorf("init sync cursor: %w", err)
	}

	if err := tx.Commit(); err != nil {
		return fmt.Errorf("commit user: %w", err)
	}
	return nil
}

func (r *Repository) GetUserByEmail(ctx context.Context, email string) (User, error) {
	var u User
	row := r.db.QueryRowContext(ctx, `
		SELECT id, email, kdf_algorithm, kdf_salt, kdf_memory_kb, kdf_iterations,
		       kdf_parallelism, auth_verifier_hash, encrypted_vault_key, vault_key_nonce,
		       key_version, created_at
		FROM users
		WHERE email = ?`, strings.ToLower(strings.TrimSpace(email)),
	)
	err := row.Scan(
		&u.ID, &u.Email, &u.KDFAlgorithm, &u.KDFSalt, &u.KDFMemoryKB, &u.KDFIterations,
		&u.KDFParallelism, &u.AuthVerifierHash, &u.EncryptedVaultKey, &u.VaultKeyNonce,
		&u.KeyVersion, &u.CreatedAt,
	)
	if errors.Is(err, sql.ErrNoRows) {
		return User{}, ErrUserNotFound
	}
	if err != nil {
		return User{}, fmt.Errorf("scan user: %w", err)
	}
	return u, nil
}

func (r *Repository) GetUserByID(ctx context.Context, userID string) (User, error) {
	var u User
	row := r.db.QueryRowContext(ctx, `
		SELECT id, email, kdf_algorithm, kdf_salt, kdf_memory_kb, kdf_iterations,
		       kdf_parallelism, auth_verifier_hash, encrypted_vault_key, vault_key_nonce,
		       key_version, created_at
		FROM users
		WHERE id = ?`, userID,
	)
	err := row.Scan(
		&u.ID, &u.Email, &u.KDFAlgorithm, &u.KDFSalt, &u.KDFMemoryKB, &u.KDFIterations,
		&u.KDFParallelism, &u.AuthVerifierHash, &u.EncryptedVaultKey, &u.VaultKeyNonce,
		&u.KeyVersion, &u.CreatedAt,
	)
	if errors.Is(err, sql.ErrNoRows) {
		return User{}, ErrUserNotFound
	}
	if err != nil {
		return User{}, fmt.Errorf("scan user: %w", err)
	}
	return u, nil
}

func (r *Repository) DeleteUserAndData(ctx context.Context, userID string) error {
	res, err := r.db.ExecContext(ctx, `DELETE FROM users WHERE id = ?`, userID)
	if err != nil {
		return fmt.Errorf("delete user: %w", err)
	}
	affected, _ := res.RowsAffected()
	if affected == 0 {
		return ErrUserNotFound
	}
	return nil
}

func (r *Repository) ListChangesSince(ctx context.Context, userID string, sinceSeq int64) ([]VaultEntry, int64, error) {
	var latestSeq int64
	err := r.db.QueryRowContext(ctx, `SELECT last_seq FROM sync_cursors WHERE user_id = ?`, userID).Scan(&latestSeq)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, 0, ErrUserNotFound
	}
	if err != nil {
		return nil, 0, fmt.Errorf("query cursor: %w", err)
	}

	rows, err := r.db.QueryContext(ctx, `
		SELECT id, encrypted_payload, nonce, key_version, revision, server_seq, created_at, updated_at, deleted_at
		FROM vault_entries
		WHERE user_id = ? AND server_seq > ?
		ORDER BY server_seq ASC`, userID, sinceSeq,
	)
	if err != nil {
		return nil, 0, fmt.Errorf("query changes: %w", err)
	}
	defer rows.Close()

	entries := make([]VaultEntry, 0)
	for rows.Next() {
		var e VaultEntry
		var deletedAt sql.NullInt64
		if err := rows.Scan(
			&e.ID, &e.EncryptedPayload, &e.Nonce, &e.KeyVersion,
			&e.Revision, &e.ServerSeq, &e.CreatedAt, &e.UpdatedAt, &deletedAt,
		); err != nil {
			return nil, 0, fmt.Errorf("scan entry: %w", err)
		}
		if deletedAt.Valid {
			v := deletedAt.Int64
			e.DeletedAt = &v
		}
		entries = append(entries, e)
	}
	if err := rows.Err(); err != nil {
		return nil, 0, fmt.Errorf("rows err: %w", err)
	}
	return entries, latestSeq, nil
}

func (r *Repository) PushEntries(ctx context.Context, userID string, inputs []PushEntryInput) (PushResult, error) {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return PushResult{}, fmt.Errorf("begin tx: %w", err)
	}
	defer func() { _ = tx.Rollback() }()

	var currentSeq int64
	if err := tx.QueryRowContext(ctx, `SELECT last_seq FROM sync_cursors WHERE user_id = ?`, userID).Scan(&currentSeq); err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return PushResult{}, ErrUserNotFound
		}
		return PushResult{}, fmt.Errorf("read cursor: %w", err)
	}

	result := PushResult{
		Accepted:  make([]VaultEntry, 0, len(inputs)),
		Conflicts: make([]SyncConflict, 0),
		LatestSeq: currentSeq,
	}

	for _, in := range inputs {
		var existing VaultEntry
		var deletedAt sql.NullInt64
		err := tx.QueryRowContext(ctx, `
			SELECT id, encrypted_payload, nonce, key_version, revision, server_seq, created_at, updated_at, deleted_at
			FROM vault_entries
			WHERE user_id = ? AND id = ?`, userID, in.ID,
		).Scan(
			&existing.ID, &existing.EncryptedPayload, &existing.Nonce, &existing.KeyVersion,
			&existing.Revision, &existing.ServerSeq, &existing.CreatedAt, &existing.UpdatedAt, &deletedAt,
		)

		if errors.Is(err, sql.ErrNoRows) {
			if in.BaseRevision != 0 {
				// Client expected an existing record that does not exist (rare); reject or insert at rev=1
				result.Conflicts = append(result.Conflicts, SyncConflict{
					ID:     in.ID,
					Reason: "entry_missing_on_server",
				})
				continue
			}
			currentSeq++
			newEntry := VaultEntry{
				ID:               in.ID,
				EncryptedPayload: in.EncryptedPayload,
				Nonce:            in.Nonce,
				KeyVersion:       in.KeyVersion,
				Revision:         1,
				ServerSeq:        currentSeq,
				CreatedAt:        in.CreatedAt,
				UpdatedAt:        in.UpdatedAt,
				DeletedAt:        in.DeletedAt,
			}
			_, err := tx.ExecContext(ctx, `
				INSERT INTO vault_entries (
					user_id, id, encrypted_payload, nonce, key_version, revision,
					server_seq, created_at, updated_at, deleted_at
				) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
				userID, newEntry.ID, newEntry.EncryptedPayload, newEntry.Nonce,
				newEntry.KeyVersion, newEntry.Revision, newEntry.ServerSeq,
				newEntry.CreatedAt, newEntry.UpdatedAt, nullableInt64(newEntry.DeletedAt),
			)
			if err != nil {
				return PushResult{}, fmt.Errorf("insert entry %s: %w", in.ID, err)
			}
			result.Accepted = append(result.Accepted, newEntry)
			continue
		} else if err != nil {
			return PushResult{}, fmt.Errorf("query existing %s: %w", in.ID, err)
		}

		if deletedAt.Valid {
			v := deletedAt.Int64
			existing.DeletedAt = &v
		}

		if in.BaseRevision != existing.Revision {
			result.Conflicts = append(result.Conflicts, SyncConflict{
				ID:          in.ID,
				Reason:      "revision_mismatch",
				ServerEntry: existing,
			})
			continue
		}

		currentSeq++
		nextRevision := existing.Revision + 1
		updated := VaultEntry{
			ID:               in.ID,
			EncryptedPayload: in.EncryptedPayload,
			Nonce:            in.Nonce,
			KeyVersion:       in.KeyVersion,
			Revision:         nextRevision,
			ServerSeq:        currentSeq,
			CreatedAt:        existing.CreatedAt,
			UpdatedAt:        in.UpdatedAt,
			DeletedAt:        in.DeletedAt,
		}
		_, err = tx.ExecContext(ctx, `
			UPDATE vault_entries
			SET encrypted_payload = ?, nonce = ?, key_version = ?, revision = ?,
			    server_seq = ?, updated_at = ?, deleted_at = ?
			WHERE user_id = ? AND id = ?`,
			updated.EncryptedPayload, updated.Nonce, updated.KeyVersion, updated.Revision,
			updated.ServerSeq, updated.UpdatedAt, nullableInt64(updated.DeletedAt),
			userID, in.ID,
		)
		if err != nil {
			return PushResult{}, fmt.Errorf("update entry %s: %w", in.ID, err)
		}
		result.Accepted = append(result.Accepted, updated)
	}

	if currentSeq != result.LatestSeq {
		if _, err := tx.ExecContext(ctx, `UPDATE sync_cursors SET last_seq = ? WHERE user_id = ?`, currentSeq, userID); err != nil {
			return PushResult{}, fmt.Errorf("update cursor: %w", err)
		}
		result.LatestSeq = currentSeq
	}

	if err := tx.Commit(); err != nil {
		return PushResult{}, fmt.Errorf("commit push: %w", err)
	}
	return result, nil
}

func nullableInt64(v *int64) any {
	if v == nil {
		return nil
	}
	return *v
}
