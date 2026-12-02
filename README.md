# keypass

Zero-Knowledge Personal Password Manager built with **Flutter** (Android / iOS / macOS / Web PWA) and **Go + SQLite** (optional cross-device sync backend).

## Security Highlights
- **Client-side Zero-Knowledge Encryption**: `Argon2id` + `HKDF-SHA256` domain separation (`KEK` vs `AuthKey`) + `AES-256-GCM` with `entryId:keyVersion` AAD.
- **Hardware Biometric Key Wrapping**:
  - Android: `AndroidKeyStore` + `BiometricPrompt.CryptoObject` (`BIOMETRIC_STRONG`, `setInvalidatedByBiometricEnrollment(true)`), `FLAG_SECURE`, `EXTRA_IS_SENSITIVE` clipboard.
  - iOS: Keychain + Secure Enclave (`.biometryCurrentSet`), `.localOnly` + expiring pasteboard, background privacy blur.
- **Features**: Lock-first gate, fuzzy search (`name`, `url`, `username`) with cyclic **Next** jump, password strength meter, CSPRNG generator, 15s auto-hide, 30s timed clipboard clear, and multi-language Settings (Simplified/Traditional Chinese, English, Japanese).

## Live Web PWA
- https://jieyuzhu.github.io/keypass/
