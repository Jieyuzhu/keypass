import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/crypto/kdf_service.dart';
import '../models/vault_entry.dart';
import '../models/vault_meta.dart';
import 'vault_storage.dart';

/// Web implementation of [VaultStorage] backed by browser SharedPreferences (localStorage).
/// Only ciphertext blobs and key-wrapping metadata are stored—zero plaintext secrets.
class VaultDatabase implements VaultStorage {
  static const _metaKey = 'keypass_web_vault_meta_v1';
  static const _entriesKey = 'keypass_web_vault_entries_v1';

  final SharedPreferences _prefs;

  VaultDatabase._(this._prefs);

  static Future<VaultDatabase> open({String? dbPath}) async {
    final prefs = await SharedPreferences.getInstance();
    return VaultDatabase._(prefs);
  }

  Map<String, EncryptedVaultEntry> _loadEntriesMap() {
    final raw = _prefs.getString(_entriesKey);
    if (raw == null || raw.isEmpty) return {};
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return decoded.map((id, value) {
      final m = value as Map<String, dynamic>;
      return MapEntry(
        id,
        EncryptedVaultEntry(
          id: m['id'] as String,
          encryptedPayload: m['encrypted_payload'] as String,
          nonce: m['nonce'] as String,
          keyVersion: (m['key_version'] as num).toInt(),
          revision: (m['revision'] as num).toInt(),
          syncStatus: (m['sync_status'] as num).toInt(),
          createdAt: (m['created_at'] as num).toInt(),
          updatedAt: (m['updated_at'] as num).toInt(),
          deletedAt: (m['deleted_at'] as num?)?.toInt(),
        ),
      );
    });
  }

  Future<void> _saveEntriesMap(Map<String, EncryptedVaultEntry> map) async {
    final encoded = map.map((id, e) => MapEntry(id, {
          'id': e.id,
          'encrypted_payload': e.encryptedPayload,
          'nonce': e.nonce,
          'key_version': e.keyVersion,
          'revision': e.revision,
          'sync_status': e.syncStatus,
          'created_at': e.createdAt,
          'updated_at': e.updatedAt,
          'deleted_at': e.deletedAt,
        }));
    await _prefs.setString(_entriesKey, jsonEncode(encoded));
  }

  @override
  Future<VaultMeta?> getMeta() async {
    final raw = _prefs.getString(_metaKey);
    if (raw == null || raw.isEmpty) return null;
    final m = jsonDecode(raw) as Map<String, dynamic>;
    return VaultMeta(
      vaultId: m['vault_id'] as String,
      email: m['email'] as String,
      serverUrl: m['server_url'] as String,
      kdfParams: KdfParams.fromJson(m),
      encryptedVaultKey: m['encrypted_vault_key'] as String,
      vaultKeyNonce: m['vault_key_nonce'] as String,
      bioWrappedVaultKey: m['bio_wrapped_vault_key'] as String?,
      bioNonce: m['bio_nonce'] as String?,
      biometricEnabled: (m['biometric_enabled'] as bool?) ?? false,
      keyVersion: (m['key_version'] as num).toInt(),
      lastSyncCursor: (m['last_sync_cursor'] as num).toInt(),
      authToken: m['auth_token'] as String?,
    );
  }

  @override
  Future<void> saveMeta(VaultMeta meta) async {
    final m = {
      'vault_id': meta.vaultId,
      'email': meta.email,
      'server_url': meta.serverUrl,
      ...meta.kdfParams.toJson(),
      'encrypted_vault_key': meta.encryptedVaultKey,
      'vault_key_nonce': meta.vaultKeyNonce,
      'bio_wrapped_vault_key': meta.bioWrappedVaultKey,
      'bio_nonce': meta.bioNonce,
      'biometric_enabled': meta.biometricEnabled,
      'key_version': meta.keyVersion,
      'last_sync_cursor': meta.lastSyncCursor,
      'auth_token': meta.authToken,
    };
    await _prefs.setString(_metaKey, jsonEncode(m));
  }

  @override
  Future<List<EncryptedVaultEntry>> listActiveEntries() async {
    final map = _loadEntriesMap();
    final list = map.values.where((e) => e.deletedAt == null).toList();
    list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  @override
  Future<List<EncryptedVaultEntry>> listPendingSyncEntries() async {
    final map = _loadEntriesMap();
    final list = map.values.where((e) => e.syncStatus != 0).toList();
    list.sort((a, b) => a.updatedAt.compareTo(b.updatedAt));
    return list;
  }

  @override
  Future<EncryptedVaultEntry?> getEntryById(String id) async {
    return _loadEntriesMap()[id];
  }

  @override
  Future<void> upsertEntry(EncryptedVaultEntry entry) async {
    final map = _loadEntriesMap();
    map[entry.id] = entry;
    await _saveEntriesMap(map);
  }

  @override
  Future<void> clearAll() async {
    await _prefs.remove(_entriesKey);
    await _prefs.remove(_metaKey);
  }

  @override
  Future<void> close() async {}
}
