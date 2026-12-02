package config

import (
	"crypto/rand"
	"encoding/hex"
	"os"
	"strconv"
	"time"
)

type Config struct {
	Addr            string
	DBPath          string
	WebDir          string
	JWTSecret       []byte
	TokenTTL        time.Duration
	MaxLoginAttempt int
	LockoutBase     time.Duration
	MaxBodyBytes    int64
}

func Load() Config {
	addr := envOrDefault("VAULTPASS_ADDR", ":8080")
	dbPath := envOrDefault("VAULTPASS_DB_PATH", "vaultpass_server.db")
	webDir := os.Getenv("VAULTPASS_WEB_DIR")

	jwtSecretStr := os.Getenv("VAULTPASS_JWT_SECRET")
	var jwtSecret []byte
	if jwtSecretStr != "" {
		jwtSecret = []byte(jwtSecretStr)
	} else {
		buf := make([]byte, 32)
		_, _ = rand.Read(buf)
		jwtSecret = []byte(hex.EncodeToString(buf))
	}

	ttlMinutes := envIntOrDefault("VAULTPASS_TOKEN_TTL_MINUTES", 60*24)
	maxAttempt := envIntOrDefault("VAULTPASS_MAX_LOGIN_ATTEMPTS", 5)
	lockoutSec := envIntOrDefault("VAULTPASS_LOCKOUT_BASE_SECONDS", 30)

	return Config{
		Addr:            addr,
		DBPath:          dbPath,
		WebDir:          webDir,
		JWTSecret:       jwtSecret,
		TokenTTL:        time.Duration(ttlMinutes) * time.Minute,
		MaxLoginAttempt: maxAttempt,
		LockoutBase:     time.Duration(lockoutSec) * time.Second,
		MaxBodyBytes:    2 * 1024 * 1024, // 2MB max request body
	}
}

func envOrDefault(key, fallback string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return fallback
}

func envIntOrDefault(key string, fallback int) int {
	if v := os.Getenv(key); v != "" {
		if parsed, err := strconv.Atoi(v); err == nil && parsed > 0 {
			return parsed
		}
	}
	return fallback
}
