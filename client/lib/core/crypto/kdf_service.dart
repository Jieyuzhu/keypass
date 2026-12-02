import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'kdf_runner_web.dart' if (dart.library.io) 'kdf_runner_io.dart';

class KdfParams {
  final String algorithm;
  final Uint8List salt;
  final int memoryKb;
  final int iterations;
  final int parallelism;

  const KdfParams({
    this.algorithm = 'argon2id',
    required this.salt,
    this.memoryKb = 65536,
    this.iterations = 3,
    this.parallelism = 1,
  });

  factory KdfParams.generate({
    int memoryKb = 65536,
    int iterations = 3,
    int parallelism = 1,
  }) {
    final rng = Random.secure();
    final salt = Uint8List.fromList(
      List<int>.generate(16, (_) => rng.nextInt(256)),
    );
    return KdfParams(
      salt: salt,
      memoryKb: memoryKb,
      iterations: iterations,
      parallelism: parallelism,
    );
  }

  Map<String, dynamic> toJson() => {
        'kdf_algorithm': algorithm,
        'kdf_salt': base64Encode(salt),
        'kdf_memory_kb': memoryKb,
        'kdf_iterations': iterations,
        'kdf_parallelism': parallelism,
      };

  factory KdfParams.fromJson(Map<String, dynamic> json) => KdfParams(
        algorithm: (json['kdf_algorithm'] as String?) ?? 'argon2id',
        salt: base64Decode(json['kdf_salt'] as String),
        memoryKb: (json['kdf_memory_kb'] as num).toInt(),
        iterations: (json['kdf_iterations'] as num).toInt(),
        parallelism: (json['kdf_parallelism'] as num).toInt(),
      );
}

class DerivedMasterKeys {
  final Uint8List kekBytes;
  final String authKeyBase64;

  DerivedMasterKeys({
    required this.kekBytes,
    required this.authKeyBase64,
  });

  SecretKey toKekSecretKey() => SecretKey(kekBytes);

  void zeroize() {
    kekBytes.fillRange(0, kekBytes.length, 0);
  }
}

class KdfService {
  final bool useIsolate;

  const KdfService({this.useIsolate = true});

  static Future<({Uint8List kekBytes, String authKeyB64})> _deriveImpl({
    required String masterPassword,
    required Uint8List salt,
    required int memoryKb,
    required int iterations,
    required int parallelism,
  }) async {
    final argon2 = Argon2id(
      parallelism: parallelism,
      memory: memoryKb,
      iterations: iterations,
      hashLength: 32,
    );
    final masterSecret = await argon2.deriveKeyFromPassword(
      password: masterPassword,
      nonce: salt,
    );

    final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
    final kekKey = await hkdf.deriveKey(
      secretKey: masterSecret,
      nonce: const [],
      info: utf8.encode('vaultpass-kek-v1'),
    );
    final authKey = await hkdf.deriveKey(
      secretKey: masterSecret,
      nonce: const [],
      info: utf8.encode('vaultpass-auth-v1'),
    );

    final kekBytes = Uint8List.fromList(await kekKey.extractBytes());
    final authBytes = await authKey.extractBytes();
    return (kekBytes: kekBytes, authKeyB64: base64Encode(authBytes));
  }

  /// Derives domain-separated KEK and AuthKey (uses background Isolate on native platforms).
  Future<DerivedMasterKeys> deriveMasterKeys({
    required String masterPassword,
    required KdfParams params,
  }) async {
    final saltCopy = Uint8List.fromList(params.salt);
    final mem = params.memoryKb;
    final iter = params.iterations;
    final par = params.parallelism;

    final result = await runKdfComputation(
      () => _deriveImpl(
        masterPassword: masterPassword,
        salt: saltCopy,
        memoryKb: mem,
        iterations: iter,
        parallelism: par,
      ),
      useIsolate,
    );

    return DerivedMasterKeys(
      kekBytes: result.kekBytes,
      authKeyBase64: result.authKeyB64,
    );
  }

  /// Generates a human-readable 24-character recovery key (e.g., XXXX-XXXX-XXXX-XXXX-XXXX-XXXX).
  String generateRecoveryKey() {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rng = Random.secure();
    final groups = <String>[];
    for (var g = 0; g < 6; g++) {
      final chars = List<String>.generate(
        4,
        (_) => alphabet[rng.nextInt(alphabet.length)],
      );
      groups.add(chars.join());
    }
    return groups.join('-');
  }
}
