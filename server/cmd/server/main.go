package main

import (
	"context"
	"errors"
	"log"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"vaultpass-server/internal/api"
	"vaultpass-server/internal/auth"
	"vaultpass-server/internal/config"
	"vaultpass-server/internal/store"
)

func main() {
	cfg := config.Load()

	db, err := store.OpenDB(cfg.DBPath)
	if err != nil {
		log.Fatalf("open db: %v", err)
	}
	defer func() { _ = db.Close() }()

	repo := store.NewRepository(db)
	authSvc := auth.NewService(cfg.JWTSecret, cfg.TokenTTL)
	limiter := auth.NewLoginRateLimiter(cfg.MaxLoginAttempt, cfg.LockoutBase)
	router := api.NewRouter(repo, authSvc, limiter, cfg)

	srv := &http.Server{
		Addr:              cfg.Addr,
		Handler:           router,
		ReadHeaderTimeout: 10 * time.Second,
		ReadTimeout:       30 * time.Second,
		WriteTimeout:      30 * time.Second,
	}

	go func() {
		log.Printf("VaultPass zero-knowledge sync server listening on %s", cfg.Addr)
		if err := srv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			log.Fatalf("listen: %v", err)
		}
	}()

	stop := make(chan os.Signal, 1)
	signal.Notify(stop, syscall.SIGINT, syscall.SIGTERM)
	<-stop

	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	if err := srv.Shutdown(ctx); err != nil {
		log.Printf("graceful shutdown error: %v", err)
	}
}
