import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

class EncryptedBlob {
  final String ciphertextB64;
  final String nonceB64;

  const EncryptedBlob({
    required this.ciphertextB64,
    required this.nonceB64,
  });
}

class VaultCryptoEngine {
  VaultCryptoEngine();

  final AesGcm _aesGcm = AesGcm.with256bits();
  final Random _secureRandom = Random.secure();

  Uint8List generateRandomBytes(int length) {
    return Uint8List.fromList(
      List<int>.generate(length, (_) => _secureRandom.nextInt(256)),
    );
  }

  Uint8List generateVaultKey() => generateRandomBytes(32);

  Future<EncryptedBlob> wrapVaultKey({
    required Uint8List vaultKey,
    required SecretKey kek,
    required int keyVersion,
  }) async {
    final nonce = _aesGcm.newNonce();
    final aad = utf8.encode('vault-key:$keyVersion');
    final box = await _aesGcm.encrypt(
      vaultKey,
      secretKey: kek,
      nonce: nonce,
      aad: aad,
    );
    final combined = Uint8List.fromList([...box.cipherText, ...box.mac.bytes]);
    return EncryptedBlob(
      ciphertextB64: base64Encode(combined),
      nonceB64: base64Encode(nonce),
    );
  }

  Future<Uint8List> unwrapVaultKey({
    required String encryptedVaultKeyB64,
    required String nonceB64,
    required SecretKey kek,
    required int keyVersion,
  }) async {
    final combined = base64Decode(encryptedVaultKeyB64);
    if (combined.length < 16) {
      throw ArgumentError('Invalid wrapped vault key length');
    }
    final cipherText = combined.sublist(0, combined.length - 16);
    final mac = Mac(combined.sublist(combined.length - 16));
    final nonce = base64Decode(nonceB64);
    final aad = utf8.encode('vault-key:$keyVersion');

    final plain = await _aesGcm.decrypt(
      SecretBox(cipherText, nonce: nonce, mac: mac),
      secretKey: kek,
      aad: aad,
    );
    return Uint8List.fromList(plain);
  }

  Future<EncryptedBlob> encryptPayload({
    required Uint8List vaultKeyBytes,
    required String entryId,
    required int keyVersion,
    required Map<String, dynamic> payload,
  }) async {
    final nonce = _aesGcm.newNonce();
    final aad = utf8.encode('$entryId:$keyVersion');
    final plaintext = utf8.encode(jsonEncode(payload));
    final secretKey = SecretKey(vaultKeyBytes);

    final box = await _aesGcm.encrypt(
      plaintext,
      secretKey: secretKey,
      nonce: nonce,
      aad: aad,
    );

    final combined = Uint8List.fromList([...box.cipherText, ...box.mac.bytes]);
    return EncryptedBlob(
      ciphertextB64: base64Encode(combined),
      nonceB64: base64Encode(nonce),
    );
  }

  Future<Map<String, dynamic>> decryptPayload({
    required Uint8List vaultKeyBytes,
    required String entryId,
    required int keyVersion,
    required String ciphertextB64,
    required String nonceB64,
  }) async {
    final combined = base64Decode(ciphertextB64);
    if (combined.length < 16) {
      throw ArgumentError('Invalid ciphertext payload');
    }
    final cipherText = combined.sublist(0, combined.length - 16);
    final mac = Mac(combined.sublist(combined.length - 16));
    final nonce = base64Decode(nonceB64);
    final aad = utf8.encode('$entryId:$keyVersion');
    final secretKey = SecretKey(vaultKeyBytes);

    final plaintext = await _aesGcm.decrypt(
      SecretBox(cipherText, nonce: nonce, mac: mac),
      secretKey: secretKey,
      aad: aad,
    );
    return jsonDecode(utf8.decode(plaintext)) as Map<String, dynamic>;
  }

  String generateStrongPassword({
    int length = 16,
    bool includeUpper = true,
    bool includeLower = true,
    bool includeDigits = true,
    bool includeSymbols = true,
    bool excludeAmbiguous = true,
  }) {
    var lower = 'abcdefghijkmnopqrstuvwxyz';
    var upper = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
    var digits = '23456789';
    const symbols = '!@#\$%^&*()-_=+[]{}';
    if (!excludeAmbiguous) {
      lower = 'abcdefghijklmnopqrstuvwxyz';
      upper = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
      digits = '0123456789';
    }

    final pools = <String>[];
    if (includeLower) pools.add(lower);
    if (includeUpper) pools.add(upper);
    if (includeDigits) pools.add(digits);
    if (includeSymbols) pools.add(symbols);
    if (pools.isEmpty) pools.add(lower);

    final effectiveLength = max(length, pools.length);
    final chars = <String>[];
    for (final p in pools) {
      chars.add(p[_secureRandom.nextInt(p.length)]);
    }
    final allChars = pools.join();
    while (chars.length < effectiveLength) {
      chars.add(allChars[_secureRandom.nextInt(allChars.length)]);
    }
    // Fisher-Yates shuffle using CSPRNG
    for (var i = chars.length - 1; i > 0; i--) {
      final j = _secureRandom.nextInt(i + 1);
      final tmp = chars[i];
      chars[i] = chars[j];
      chars[j] = tmp;
    }
    return chars.join();
  }

  static void zeroize(Uint8List? bytes) {
    if (bytes == null) return;
    bytes.fillRange(0, bytes.length, 0);
  }
}
