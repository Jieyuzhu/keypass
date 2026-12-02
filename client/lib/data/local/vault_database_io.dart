import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../core/crypto/kdf_service.dart';
import '../models/vault_entry.dart';
import '../models/vault_meta.dart';
import 'vault_storage.dart';

class VaultDatabase implements VaultStorage {
  final Database _db;

  VaultDatabase._(this._db);

  static bool _ffiInitialized = false;

  static Future<DatabaseFactory> _resolveFactory() async {
    if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) {
      if (!_ffiInitialized) {
        sqfliteFfiInit();
        _ffiInitialized = true;
      }
      return databaseFactoryFfi;
    }
    return databaseFactory;
  }

  static Future<VaultDatabase> open({String? dbPath}) async {
    final factory = await _resolveFactory();
    final String resolvedPath;
    if (dbPath != null) {
      resolvedPath = dbPath;
    } else {
      final dir = await getApplicationSupportDirectory();
      resolvedPath = p.join(dir.path, 'vaultpass_client.db');
    }

    final db = await factory.openDatabase(
      resolvedPath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE vault_meta (
              vault_id              TEXT PRIMARY KEY,
              email                 TEXT NOT NULL,
              server_url            TEXT NOT NULL,
              kdf_algorithm         TEXT NOT NULL,
              kdf_salt              TEXT NOT NULL,
              kdf_memory_kb         INTEGER NOT NULL,
              kdf_iterations        INTEGER NOT NULL,
              kdf_parallelism       INTEGER NOT NULL,
              encrypted_vault_key   TEXT NOT NULL,
              vault_key_nonce       TEXT NOT NULL,
              bio_wrapped_vault_key TEXT,
              bio_nonce             TEXT,
              biometric_enabled     INTEGER NOT NULL DEFAULT 0,
              key_version           INTEGER NOT NULL DEFAULT 1,
              last_sync_cursor      INTEGER NOT NULL DEFAULT 0,
              auth_token            TEXT
            )
          ''');
          await db.execute('''
            CREATE TABLE vault_entries (
              id                TEXT PRIMARY KEY,
              encrypted_payload TEXT NOT NULL,
              nonce             TEXT NOT NULL,
              key_version       INTEGER NOT NULL DEFAULT 1,
              revision          INTEGER NOT NULL DEFAULT 0,
              sync_status       INTEGER NOT NULL DEFAULT 1,
              created_at        INTEGER NOT NULL,
              updated_at        INTEGER NOT NULL,
              deleted_at        INTEGER
            )
          ''');
          await db.execute(
            'CREATE INDEX idx_entries_sync ON vault_entries(sync_status, updated_at)',
          );
        },
      ),
    );
    return VaultDatabase._(db);
  }

  @override
  Future<VaultMeta?> getMeta() async {
    final rows = await _db.query('vault_meta', limit: 1);
    if (rows.isEmpty) return null;
    final row = rows.first;
    return VaultMeta(
      vaultId: row['vault_id'] as String,
      email: row['email'] as String,
      serverUrl: row['server_url'] as String,
      kdfParams: KdfParams(
        algorithm: row['kdf_algorithm'] as String,
        salt: base64Decode(row['kdf_salt'] as String),
        memoryKb: row['kdf_memory_kb'] as int,
        iterations: row['kdf_iterations'] as int,
        parallelism: row['kdf_parallelism'] as int,
      ),
      encryptedVaultKey: row['encrypted_vault_key'] as String,
      vaultKeyNonce: row['vault_key_nonce'] as String,
      bioWrappedVaultKey: row['bio_wrapped_vault_key'] as String?,
      bioNonce: row['bio_nonce'] as String?,
      biometricEnabled: (row['biometric_enabled'] as int) == 1,
      keyVersion: row['key_version'] as int,
      lastSyncCursor: row['last_sync_cursor'] as int,
      authToken: row['auth_token'] as String?,
    );
  }

  @override
  Future<void> saveMeta(VaultMeta meta) async {
    await _db.transaction((txn) async {
      await txn.delete('vault_meta');
      await txn.insert('vault_meta', {
        'vault_id': meta.vaultId,
        'email': meta.email,
        'server_url': meta.serverUrl,
        'kdf_algorithm': meta.kdfParams.algorithm,
        'kdf_salt': base64Encode(meta.kdfParams.salt),
        'kdf_memory_kb': meta.kdfParams.memoryKb,
        'kdf_iterations': meta.kdfParams.iterations,
        'kdf_parallelism': meta.kdfParams.parallelism,
        'encrypted_vault_key': meta.encryptedVaultKey,
        'vault_key_nonce': meta.vaultKeyNonce,
        'bio_wrapped_vault_key': meta.bioWrappedVaultKey,
        'bio_nonce': meta.bioNonce,
        'biometric_enabled': meta.biometricEnabled ? 1 : 0,
        'key_version': meta.keyVersion,
        'last_sync_cursor': meta.lastSyncCursor,
        'auth_token': meta.authToken,
      });
    });
  }

  @override
  Future<List<EncryptedVaultEntry>> listActiveEntries() async {
    final rows = await _db.query(
      'vault_entries',
      where: 'deleted_at IS NULL',
      orderBy: 'updated_at DESC',
    );
    return rows.map(_mapEntry).toList();
  }

  @override
  Future<List<EncryptedVaultEntry>> listPendingSyncEntries() async {
    final rows = await _db.query(
      'vault_entries',
      where: 'sync_status != 0',
      orderBy: 'updated_at ASC',
    );
    return rows.map(_mapEntry).toList();
  }

  @override
  Future<EncryptedVaultEntry?> getEntryById(String id) async {
    final rows = await _db.query(
      'vault_entries',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _mapEntry(rows.first);
  }

  @override
  Future<void> upsertEntry(EncryptedVaultEntry entry) async {
    await _db.insert(
      'vault_entries',
      {
        'id': entry.id,
        'encrypted_payload': entry.encryptedPayload,
        'nonce': entry.nonce,
        'key_version': entry.keyVersion,
        'revision': entry.revision,
        'sync_status': entry.syncStatus,
        'created_at': entry.createdAt,
        'updated_at': entry.updatedAt,
        'deleted_at': entry.deletedAt,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> clearAll() async {
    await _db.transaction((txn) async {
      await txn.delete('vault_entries');
      await txn.delete('vault_meta');
    });
  }

  @override
  Future<void> close() => _db.close();

  static EncryptedVaultEntry _mapEntry(Map<String, Object?> row) {
    return EncryptedVaultEntry(
      id: row['id'] as String,
      encryptedPayload: row['encrypted_payload'] as String,
      nonce: row['nonce'] as String,
      keyVersion: row['key_version'] as int,
      revision: row['revision'] as int,
      syncStatus: row['sync_status'] as int,
      createdAt: row['created_at'] as int,
      updatedAt: row['updated_at'] as int,
      deletedAt: row['deleted_at'] as int?,
    );
  }
}
