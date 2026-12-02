import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/crypto/kdf_service.dart';
import '../models/vault_entry.dart';

class SyncApiException implements Exception {
  final int statusCode;
  final String message;
  final int? retryAfterSeconds;

  SyncApiException(
    this.statusCode,
    this.message, {
    this.retryAfterSeconds,
  });

  @override
  String toString() => 'SyncApiException($statusCode): $message';
}

class AuthSessionResult {
  final String token;
  final String userId;
  final String email;
  final String encryptedVaultKey;
  final String vaultKeyNonce;
  final int keyVersion;

  const AuthSessionResult({
    required this.token,
    required this.userId,
    required this.email,
    required this.encryptedVaultKey,
    required this.vaultKeyNonce,
    required this.keyVersion,
  });

  factory AuthSessionResult.fromJson(Map<String, dynamic> json) {
    return AuthSessionResult(
      token: json['token'] as String,
      userId: json['user_id'] as String,
      email: json['email'] as String,
      encryptedVaultKey: json['encrypted_vault_key'] as String,
      vaultKeyNonce: json['vault_key_nonce'] as String,
      keyVersion: (json['key_version'] as num).toInt(),
    );
  }
}

class SyncPullResult {
  final List<EncryptedVaultEntry> entries;
  final int latestSeq;

  const SyncPullResult({
    required this.entries,
    required this.latestSeq,
  });
}

class SyncConflictItem {
  final String id;
  final String reason;
  final EncryptedVaultEntry? serverEntry;

  const SyncConflictItem({
    required this.id,
    required this.reason,
    this.serverEntry,
  });
}

class SyncPushResult {
  final List<EncryptedVaultEntry> accepted;
  final List<SyncConflictItem> conflicts;
  final int latestSeq;

  const SyncPushResult({
    required this.accepted,
    required this.conflicts,
    required this.latestSeq,
  });
}

class SyncClient {
  final http.Client _http;

  SyncClient({http.Client? httpClient}) : _http = httpClient ?? http.Client();

  String _normalizeBase(String serverUrl) {
    var trimmed = serverUrl.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  Future<KdfParams> fetchAuthParams(String serverUrl, String email) async {
    final uri = Uri.parse('${_normalizeBase(serverUrl)}/api/v1/auth/params');
    final resp = await _http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email}),
    );
    _ensureSuccess(resp);
    return KdfParams.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
  }

  Future<AuthSessionResult> register({
    required String serverUrl,
    required String email,
    required KdfParams kdfParams,
    required String authKey,
    required String encryptedVaultKey,
    required String vaultKeyNonce,
    int keyVersion = 1,
  }) async {
    final uri = Uri.parse('${_normalizeBase(serverUrl)}/api/v1/auth/register');
    final body = {
      'email': email,
      ...kdfParams.toJson(),
      'auth_key': authKey,
      'encrypted_vault_key': encryptedVaultKey,
      'vault_key_nonce': vaultKeyNonce,
      'key_version': keyVersion,
    };
    final resp = await _http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(body),
    );
    _ensureSuccess(resp);
    return AuthSessionResult.fromJson(
      jsonDecode(resp.body) as Map<String, dynamic>,
    );
  }

  Future<AuthSessionResult> login({
    required String serverUrl,
    required String email,
    required String authKey,
  }) async {
    final uri = Uri.parse('${_normalizeBase(serverUrl)}/api/v1/auth/login');
    final resp = await _http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'auth_key': authKey}),
    );
    _ensureSuccess(resp);
    return AuthSessionResult.fromJson(
      jsonDecode(resp.body) as Map<String, dynamic>,
    );
  }

  Future<SyncPullResult> pull({
    required String serverUrl,
    required String token,
    required int sinceSeq,
  }) async {
    final uri = Uri.parse(
      '${_normalizeBase(serverUrl)}/api/v1/sync?since=$sinceSeq',
    );
    final resp = await _http.get(
      uri,
      headers: {'Authorization': 'Bearer $token'},
    );
    _ensureSuccess(resp);
    final json = jsonDecode(resp.body) as Map<String, dynamic>;
    final rawEntries = (json['entries'] as List<dynamic>? ?? const []);
    return SyncPullResult(
      entries: rawEntries
          .map((e) => EncryptedVaultEntry.fromServerJson(e as Map<String, dynamic>))
          .toList(),
      latestSeq: (json['latest_seq'] as num).toInt(),
    );
  }

  Future<SyncPushResult> push({
    required String serverUrl,
    required String token,
    required List<EncryptedVaultEntry> entries,
  }) async {
    final uri = Uri.parse('${_normalizeBase(serverUrl)}/api/v1/sync/push');
    final resp = await _http.post(
      uri,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({
        'entries': entries.map((e) => e.toPushJson()).toList(),
      }),
    );
    _ensureSuccess(resp);
    final json = jsonDecode(resp.body) as Map<String, dynamic>;
    final acceptedRaw = (json['accepted'] as List<dynamic>? ?? const []);
    final conflictsRaw = (json['conflicts'] as List<dynamic>? ?? const []);

    return SyncPushResult(
      accepted: acceptedRaw
          .map((e) => EncryptedVaultEntry.fromServerJson(e as Map<String, dynamic>))
          .toList(),
      conflicts: conflictsRaw.map((c) {
        final map = c as Map<String, dynamic>;
        final serverEntryJson = map['server_entry'] as Map<String, dynamic>?;
        return SyncConflictItem(
          id: map['id'] as String,
          reason: map['reason'] as String,
          serverEntry: serverEntryJson != null
              ? EncryptedVaultEntry.fromServerJson(serverEntryJson)
              : null,
        );
      }).toList(),
      latestSeq: (json['latest_seq'] as num).toInt(),
    );
  }

  Future<void> deleteAccount({
    required String serverUrl,
    required String token,
    required String authKey,
  }) async {
    final uri = Uri.parse('${_normalizeBase(serverUrl)}/api/v1/account');
    final resp = await _http.delete(
      uri,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({'auth_key': authKey}),
    );
    _ensureSuccess(resp);
  }

  void _ensureSuccess(http.Response resp) {
    if (resp.statusCode >= 200 && resp.statusCode < 300) return;
    String msg = 'HTTP ${resp.statusCode}';
    int? retryAfter;
    try {
      final decoded = jsonDecode(resp.body);
      if (decoded is Map<String, dynamic>) {
        if (decoded['error'] is String) {
          msg = decoded['error'] as String;
        }
        if (decoded['retry_after_seconds'] is num) {
          retryAfter = (decoded['retry_after_seconds'] as num).toInt();
        }
      }
    } catch (_) {
      // ignore non-json error body
    }
    throw SyncApiException(
      resp.statusCode,
      msg,
      retryAfterSeconds: retryAfter,
    );
  }
}
