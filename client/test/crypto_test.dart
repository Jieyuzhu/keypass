import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_pass/core/crypto/kdf_service.dart';
import 'package:vault_pass/core/crypto/password_strength.dart';
import 'package:vault_pass/core/crypto/vault_crypto.dart';

void main() {
  group('KdfService & VaultCryptoEngine', () {
    test('Argon2id + HKDF derives domain-separated KEK and AuthKey', () async {
      const kdf = KdfService();
      final params = KdfParams.generate(memoryKb: 1024, iterations: 1);
      final keys = await kdf.deriveMasterKeys(
        masterPassword: 'MyUltraSecretMasterPassword!99',
        params: params,
      );

      expect(keys.kekBytes.length, 32);
      expect(base64Encode(keys.kekBytes), isNot(equals(keys.authKeyBase64)));
      keys.zeroize();
      expect(keys.kekBytes.every((b) => b == 0), isTrue);
    });

    test('AES-256-GCM wrap/unwrap and AAD-bound payload encryption', () async {
      const kdf = KdfService();
      final crypto = VaultCryptoEngine();
      final params = KdfParams.generate(memoryKb: 1024, iterations: 1);
      final derived = await kdf.deriveMasterKeys(
        masterPassword: 'CorrectHorseBatteryStaple!42',
        params: params,
      );

      final vaultKey = crypto.generateVaultKey();
      final wrapped = await crypto.wrapVaultKey(
        vaultKey: vaultKey,
        kek: derived.toKekSecretKey(),
        keyVersion: 1,
      );
      final unwrapped = await crypto.unwrapVaultKey(
        encryptedVaultKeyB64: wrapped.ciphertextB64,
        nonceB64: wrapped.nonceB64,
        kek: derived.toKekSecretKey(),
        keyVersion: 1,
      );
      expect(unwrapped, equals(vaultKey));

      final payload = {
        'name': 'GitHub',
        'url': 'https://github.com',
        'username': 'alice@example.com',
        'password': 'S3cr3t!Password#99',
        'notes': '2FA enabled',
      };
      final encrypted = await crypto.encryptPayload(
        vaultKeyBytes: unwrapped,
        entryId: 'entry-A',
        keyVersion: 1,
        payload: payload,
      );

      final decrypted = await crypto.decryptPayload(
        vaultKeyBytes: unwrapped,
        entryId: 'entry-A',
        keyVersion: 1,
        ciphertextB64: encrypted.ciphertextB64,
        nonceB64: encrypted.nonceB64,
      );
      expect(decrypted['password'], equals('S3cr3t!Password#99'));

      // Moving ciphertext to entry-B must fail AAD authentication
      await expectLater(
        () => crypto.decryptPayload(
          vaultKeyBytes: unwrapped,
          entryId: 'entry-B',
          keyVersion: 1,
          ciphertextB64: encrypted.ciphertextB64,
          nonceB64: encrypted.nonceB64,
        ),
        throwsA(anything),
      );

      // Tampering ciphertext must fail MAC verification
      final raw = Uint8List.fromList(base64Decode(encrypted.ciphertextB64));
      raw[0] ^= 0xFF;
      await expectLater(
        () => crypto.decryptPayload(
          vaultKeyBytes: unwrapped,
          entryId: 'entry-A',
          keyVersion: 1,
          ciphertextB64: base64Encode(raw),
          nonceB64: encrypted.nonceB64,
        ),
        throwsA(anything),
      );
    });

    test('CSPRNG password generator produces strong diverse passwords', () {
      final crypto = VaultCryptoEngine();
      final pwd = crypto.generateStrongPassword(length: 20);
      expect(pwd.length, 20);
      final strength = PasswordStrengthEvaluator.evaluate(pwd);
      expect(strength.level, PasswordStrengthLevel.veryStrong);
    });
  });

  group('PasswordStrengthEvaluator', () {
    test('detects weak, common, and strong passwords', () {
      expect(
        PasswordStrengthEvaluator.evaluate('123456').level,
        PasswordStrengthLevel.weak,
      );
      expect(
        PasswordStrengthEvaluator.evaluate('qwerty123').level,
        PasswordStrengthLevel.weak,
      );
      expect(
        PasswordStrengthEvaluator.evaluate('G#9kL!2mP@7xQ4vR').level,
        PasswordStrengthLevel.veryStrong,
      );
    });
  });
}
