package store

import (
	"database/sql"
	"fmt"

	_ "modernc.org/sqlite"
)

func OpenDB(dsn string) (*sql.DB, error) {
	db, err := sql.Open("sqlite", dsn)
	if err != nil {
		return nil, fmt.Errorf("open sqlite: %w", err)
	}
	db.SetMaxOpenConns(1)

	pragmas := []string{
		"PRAGMA journal_mode = WAL;",
		"PRAGMA foreign_keys = ON;",
		"PRAGMA busy_timeout = 5000;",
	}
	for _, p := range pragmas {
		if _, err := db.Exec(p); err != nil {
			_ = db.Close()
			return nil, fmt.Errorf("exec pragma %q: %w", p, err)
		}
	}

	if err := migrate(db); err != nil {
		_ = db.Close()
		return nil, fmt.Errorf("migrate: %w", err)
	}
	return db, nil
}

func migrate(db *sql.DB) error {
	schema := `
CREATE TABLE IF NOT EXISTS users (
	id                  TEXT PRIMARY KEY,
	email               TEXT NOT NULL UNIQUE,
	kdf_algorithm       TEXT NOT NULL,
	kdf_salt            TEXT NOT NULL,
	kdf_memory_kb       INTEGER NOT NULL,
	kdf_iterations      INTEGER NOT NULL,
	kdf_parallelism     INTEGER NOT NULL,
	auth_verifier_hash  TEXT NOT NULL,
	encrypted_vault_key TEXT NOT NULL,
	vault_key_nonce     TEXT NOT NULL,
	key_version         INTEGER NOT NULL DEFAULT 1,
	created_at          INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS sync_cursors (
	user_id  TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
	last_seq INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS vault_entries (
	user_id           TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
	id                TEXT NOT NULL,
	encrypted_payload TEXT NOT NULL,
	nonce             TEXT NOT NULL,
	key_version       INTEGER NOT NULL DEFAULT 1,
	revision          INTEGER NOT NULL DEFAULT 1,
	server_seq        INTEGER NOT NULL,
	created_at        INTEGER NOT NULL,
	updated_at        INTEGER NOT NULL,
	deleted_at        INTEGER,
	PRIMARY KEY (user_id, id)
);

CREATE INDEX IF NOT EXISTS idx_vault_entries_seq ON vault_entries(user_id, server_seq);
`
	_, err := db.Exec(schema)
	return err
}
