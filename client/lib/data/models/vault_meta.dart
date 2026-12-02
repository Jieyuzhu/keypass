import '../../core/crypto/kdf_service.dart';

class VaultMeta {
  final String vaultId;
  final String email;
  final String serverUrl;
  final KdfParams kdfParams;
  final String encryptedVaultKey;
  final String vaultKeyNonce;
  final String? bioWrappedVaultKey;
  final String? bioNonce;
  final bool biometricEnabled;
  final int keyVersion;
  final int lastSyncCursor;
  final String? authToken;

  const VaultMeta({
    required this.vaultId,
    required this.email,
    required this.serverUrl,
    required this.kdfParams,
    required this.encryptedVaultKey,
    required this.vaultKeyNonce,
    this.bioWrappedVaultKey,
    this.bioNonce,
    this.biometricEnabled = false,
    this.keyVersion = 1,
    this.lastSyncCursor = 0,
    this.authToken,
  });

  VaultMeta copyWith({
    String? vaultId,
    String? email,
    String? serverUrl,
    KdfParams? kdfParams,
    String? encryptedVaultKey,
    String? vaultKeyNonce,
    String? bioWrappedVaultKey,
    String? bioNonce,
    bool clearBioKeys = false,
    bool? biometricEnabled,
    int? keyVersion,
    int? lastSyncCursor,
    String? authToken,
  }) {
    return VaultMeta(
      vaultId: vaultId ?? this.vaultId,
      email: email ?? this.email,
      serverUrl: serverUrl ?? this.serverUrl,
      kdfParams: kdfParams ?? this.kdfParams,
      encryptedVaultKey: encryptedVaultKey ?? this.encryptedVaultKey,
      vaultKeyNonce: vaultKeyNonce ?? this.vaultKeyNonce,
      bioWrappedVaultKey:
          clearBioKeys ? null : (bioWrappedVaultKey ?? this.bioWrappedVaultKey),
      bioNonce: clearBioKeys ? null : (bioNonce ?? this.bioNonce),
      biometricEnabled: biometricEnabled ?? this.biometricEnabled,
      keyVersion: keyVersion ?? this.keyVersion,
      lastSyncCursor: lastSyncCursor ?? this.lastSyncCursor,
      authToken: authToken ?? this.authToken,
    );
  }
}
