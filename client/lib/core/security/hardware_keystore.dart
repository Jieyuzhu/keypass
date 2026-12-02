import 'dart:convert';

import 'package:flutter/services.dart';

class BiometricWrappedKey {
  final String wrappedKeyB64;
  final String nonceB64;

  const BiometricWrappedKey({
    required this.wrappedKeyB64,
    required this.nonceB64,
  });
}

abstract class HardwareKeystore {
  Future<bool> isBiometricAvailable();
  Future<BiometricWrappedKey> wrapVaultKeyWithBiometrics(Uint8List vaultKey);
  Future<Uint8List> unlockVaultKeyWithBiometrics({
    required String wrappedKeyB64,
    required String nonceB64,
  });
  Future<void> clearBiometricKey();
}

class MethodChannelHardwareKeystore implements HardwareKeystore {
  static const MethodChannel _channel = MethodChannel('com.vaultpass/security');

  @override
  Future<bool> isBiometricAvailable() async {
    try {
      final res = await _channel.invokeMethod<bool>('isBiometricAvailable');
      return res ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<BiometricWrappedKey> wrapVaultKeyWithBiometrics(
    Uint8List vaultKey,
  ) async {
    final map = await _channel.invokeMapMethod<String, dynamic>(
      'wrapVaultKey',
      {'vaultKey': base64Encode(vaultKey)},
    );
    if (map == null ||
        map['wrappedKey'] == null ||
        map['nonce'] == null) {
      throw PlatformException(
        code: 'WRAP_FAILED',
        message: 'Hardware keystore failed to wrap vault key',
      );
    }
    return BiometricWrappedKey(
      wrappedKeyB64: map['wrappedKey'] as String,
      nonceB64: map['nonce'] as String,
    );
  }

  @override
  Future<Uint8List> unlockVaultKeyWithBiometrics({
    required String wrappedKeyB64,
    required String nonceB64,
  }) async {
    final vaultKeyB64 = await _channel.invokeMethod<String>(
      'unlockVaultKey',
      {
        'wrappedKey': wrappedKeyB64,
        'nonce': nonceB64,
      },
    );
    if (vaultKeyB64 == null || vaultKeyB64.isEmpty) {
      throw PlatformException(
        code: 'UNLOCK_FAILED',
        message: 'Biometric authentication did not yield vault key',
      );
    }
    return Uint8List.fromList(base64Decode(vaultKeyB64));
  }

  @override
  Future<void> clearBiometricKey() async {
    try {
      await _channel.invokeMethod<void>('clearBiometricKey');
    } on MissingPluginException {
      // Ignore on unsupported platforms
    }
  }
}
