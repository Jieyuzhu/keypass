import '../../core/search/fuzzy_search.dart';

class EncryptedVaultEntry {
  final String id;
  final String encryptedPayload;
  final String nonce;
  final int keyVersion;
  final int revision;
  final int syncStatus; // 0 = synced, 1 = pending push, 2 = conflict
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;

  const EncryptedVaultEntry({
    required this.id,
    required this.encryptedPayload,
    required this.nonce,
    required this.keyVersion,
    required this.revision,
    required this.syncStatus,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  Map<String, dynamic> toPushJson() => {
        'id': id,
        'encrypted_payload': encryptedPayload,
        'nonce': nonce,
        'key_version': keyVersion,
        'base_revision': revision,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };

  factory EncryptedVaultEntry.fromServerJson(Map<String, dynamic> json) {
    return EncryptedVaultEntry(
      id: json['id'] as String,
      encryptedPayload: json['encrypted_payload'] as String,
      nonce: json['nonce'] as String,
      keyVersion: (json['key_version'] as num).toInt(),
      revision: (json['revision'] as num).toInt(),
      syncStatus: 0,
      createdAt: (json['created_at'] as num).toInt(),
      updatedAt: (json['updated_at'] as num).toInt(),
      deletedAt: (json['deleted_at'] as num?)?.toInt(),
    );
  }
}

class DecryptedVaultEntry implements SearchableEntry {
  @override
  final String id;
  @override
  final String name;
  @override
  final String url;
  @override
  final String username;
  final String password;
  final String notes;
  final int revision;
  final int keyVersion;
  final int syncStatus;
  final int createdAt;
  final int updatedAt;
  final int passwordUpdatedAt;

  const DecryptedVaultEntry({
    required this.id,
    required this.name,
    required this.url,
    required this.username,
    required this.password,
    required this.notes,
    required this.revision,
    required this.keyVersion,
    required this.syncStatus,
    required this.createdAt,
    required this.updatedAt,
    required this.passwordUpdatedAt,
  });

  Map<String, dynamic> toPayloadJson() => {
        'schema_version': 1,
        'name': name,
        'url': url,
        'username': username,
        'password': password,
        'notes': notes,
        'password_updated_at': passwordUpdatedAt,
      };

  factory DecryptedVaultEntry.fromPayloadJson({
    required EncryptedVaultEntry meta,
    required Map<String, dynamic> payload,
  }) {
    return DecryptedVaultEntry(
      id: meta.id,
      name: (payload['name'] as String?) ?? '',
      url: (payload['url'] as String?) ?? '',
      username: (payload['username'] as String?) ?? '',
      password: (payload['password'] as String?) ?? '',
      notes: (payload['notes'] as String?) ?? '',
      revision: meta.revision,
      keyVersion: meta.keyVersion,
      syncStatus: meta.syncStatus,
      createdAt: meta.createdAt,
      updatedAt: meta.updatedAt,
      passwordUpdatedAt:
          (payload['password_updated_at'] as num?)?.toInt() ?? meta.updatedAt,
    );
  }
}
