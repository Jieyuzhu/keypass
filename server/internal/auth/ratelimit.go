package auth

import (
	"math"
	"sync"
	"time"
)

type attemptState struct {
	failures    int
	lockedUntil time.Time
	lastSeen    time.Time
}

// LoginRateLimiter tracks consecutive failed login attempts per key (IP and email)
// and applies exponential backoff lockouts after maxAttempts.
type LoginRateLimiter struct {
	mu          sync.Mutex
	maxAttempts int
	baseLockout time.Duration
	states      map[string]*attemptState
	nowFunc     func() time.Time
}

func NewLoginRateLimiter(maxAttempts int, baseLockout time.Duration) *LoginRateLimiter {
	if maxAttempts < 1 {
		maxAttempts = 5
	}
	if baseLockout <= 0 {
		baseLockout = 30 * time.Second
	}
	return &LoginRateLimiter{
		maxAttempts: maxAttempts,
		baseLockout: baseLockout,
		states:      make(map[string]*attemptState),
		nowFunc:     time.Now,
	}
}

func (l *LoginRateLimiter) CheckAllowed(keys ...string) (allowed bool, retryAfter time.Duration) {
	l.mu.Lock()
	defer l.mu.Unlock()

	now := l.nowFunc()
	var maxRemaining time.Duration
	for _, k := range keys {
		if k == "" {
			continue
		}
		st, ok := l.states[k]
		if !ok {
			continue
		}
		if now.Before(st.lockedUntil) {
			rem := st.lockedUntil.Sub(now)
			if rem > maxRemaining {
				maxRemaining = rem
			}
		}
	}
	if maxRemaining > 0 {
		return false, maxRemaining
	}
	return true, 0
}

func (l *LoginRateLimiter) RecordFailure(keys ...string) time.Duration {
	l.mu.Lock()
	defer l.mu.Unlock()

	now := l.nowFunc()
	var maxWait time.Duration
	for _, k := range keys {
		if k == "" {
			continue
		}
		st, ok := l.states[k]
		if !ok {
			st = &attemptState{}
			l.states[k] = st
		}
		st.failures++
		st.lastSeen = now
		if st.failures >= l.maxAttempts {
			exp := st.failures - l.maxAttempts
			if exp > 6 {
				exp = 6
			}
			wait := time.Duration(float64(l.baseLockout) * math.Pow(2, float64(exp)))
			st.lockedUntil = now.Add(wait)
			if wait > maxWait {
				maxWait = wait
			}
		}
	}
	return maxWait
}

func (l *LoginRateLimiter) RecordSuccess(keys ...string) {
	l.mu.Lock()
	defer l.mu.Unlock()
	for _, k := range keys {
		delete(l.states, k)
	}
}
