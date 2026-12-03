import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../core/crypto/kdf_service.dart';
import '../core/crypto/vault_crypto.dart';
import '../core/search/fuzzy_search.dart';
import '../core/security/auto_lock_manager.dart';
import '../core/security/hardware_keystore.dart';
import '../core/security/secure_clipboard.dart';
import '../data/local/vault_database.dart';
import '../data/models/vault_entry.dart';
import '../data/models/vault_meta.dart';
import '../data/sync/sync_client.dart';

enum VaultAuthState {
  loading,
  uninitialized,
  locked,
  unlocked,
}

class VaultController extends ChangeNotifier {
  final VaultStorage _db;
  final KdfService _kdf;
  final VaultCryptoEngine _crypto;
  final HardwareKeystore _keystore;
  final SyncClient _syncClient;
  final SecureClipboardHelper clipboard;
  final FuzzySearchController searchController = FuzzySearchController();
  late final AutoLockManager autoLockManager;

  final int kdfMemoryKb;
  final int kdfIterations;
  final Uuid _uuid = const Uuid();

  VaultAuthState _authState = VaultAuthState.loading;
  VaultMeta? _meta;
  Uint8List? _vaultKeyBytes;
  List<DecryptedVaultEntry> _entries = const [];
  bool _biometricHardwareAvailable = false;
  bool _isBusy = false;
  Future<void>? _syncFuture;
  bool _syncRequested = false;
  String? _statusMessage;
  String? _errorMessage;
  int _failedAttempts = 0;
  DateTime? _lockoutUntil;

  VaultController({
    required VaultStorage database,
    KdfService kdfService = const KdfService(),
    VaultCryptoEngine? cryptoEngine,
    HardwareKeystore? hardwareKeystore,
    SyncClient? syncClient,
    SecureClipboardHelper? clipboardHelper,
    Duration inactivityTimeout = const Duration(minutes: 2),
    this.kdfMemoryKb = 65536,
    this.kdfIterations = 3,
  })  : _db = database,
        _kdf = kdfService,
        _crypto = cryptoEngine ?? VaultCryptoEngine(),
        _keystore = hardwareKeystore ?? MethodChannelHardwareKeystore(),
        _syncClient = syncClient ?? SyncClient(),
        clipboard = clipboardHelper ?? SecureClipboardHelper() {
    autoLockManager = AutoLockManager(
      inactivityTimeout: inactivityTimeout,
      onLockTriggered: lock,
    );
  }

  VaultAuthState get authState => _authState;
  VaultMeta? get meta => _meta;
  List<DecryptedVaultEntry> get entries => _entries;
  bool get biometricHardwareAvailable => _biometricHardwareAvailable;
  bool get canUnlockWithBiometrics =>
      _biometricHardwareAvailable &&
      (_meta?.biometricEnabled ?? false) &&
      _meta?.bioWrappedVaultKey != null &&
      _meta?.bioNonce != null;
  bool get isBusy => _isBusy;
  bool get isSyncing => _syncFuture != null;
  bool get isRemoteSyncConfigured => (_meta?.serverUrl.isNotEmpty ?? false);
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;
  int get failedAttempts => _failedAttempts;
  DateTime? get lockoutUntil => _lockoutUntil;

  int get lockoutRemainingSeconds {
    if (_lockoutUntil == null) return 0;
    final diff = _lockoutUntil!.difference(DateTime.now()).inSeconds;
    return diff > 0 ? diff : 0;
  }

  Future<void> initialize() async {
    autoLockManager.attach();
    _biometricHardwareAvailable = await _keystore.isBiometricAvailable();
    _meta = await _db.getMeta();
    _authState =
        _meta == null ? VaultAuthState.uninitialized : VaultAuthState.locked;
    notifyListeners();
  }

  Future<void> createVault({
    String email = '',
    required String masterPassword,
    String serverUrl = '',
    bool enableBiometrics = false,
  }) async {
    await _runBusy(() async {
      _clearMessages();
      final trimmedEmail = email.trim().toLowerCase();
      final trimmedServer = serverUrl.trim();

      final kdfParams = KdfParams.generate(
        memoryKb: kdfMemoryKb,
        iterations: kdfIterations,
        parallelism: 1,
      );
      final derived = await _kdf.deriveMasterKeys(
        masterPassword: masterPassword,
        params: kdfParams,
      );

      final vaultKey = _crypto.generateVaultKey();

      try {
        final wrapped = await _crypto.wrapVaultKey(
          vaultKey: vaultKey,
          kek: derived.toKekSecretKey(),
          keyVersion: 1,
        );

        String vaultId = _uuid.v4();
        String? authToken;

        if (trimmedServer.isNotEmpty) {
          final session = await _syncClient.register(
            serverUrl: trimmedServer,
            email: trimmedEmail,
            kdfParams: kdfParams,
            authKey: derived.authKeyBase64,
            encryptedVaultKey: wrapped.ciphertextB64,
            vaultKeyNonce: wrapped.nonceB64,
            keyVersion: 1,
          );
          vaultId = session.userId;
          authToken = session.token;
        }

        String? bioWrapped;
        String? bioNonce;
        var bioEnabled = false;
        if (enableBiometrics && _biometricHardwareAvailable) {
          final hw = await _keystore.wrapVaultKeyWithBiometrics(vaultKey);
          bioWrapped = hw.wrappedKeyB64;
          bioNonce = hw.nonceB64;
          bioEnabled = true;
        }

        final meta = VaultMeta(
          vaultId: vaultId,
          email: trimmedEmail,
          serverUrl: trimmedServer,
          kdfParams: kdfParams,
          encryptedVaultKey: wrapped.ciphertextB64,
          vaultKeyNonce: wrapped.nonceB64,
          bioWrappedVaultKey: bioWrapped,
          bioNonce: bioNonce,
          biometricEnabled: bioEnabled,
          keyVersion: 1,
          lastSyncCursor: 0,
          authToken: authToken,
        );

        await _db.saveMeta(meta);
        _meta = meta;
        _vaultKeyBytes = Uint8List.fromList(vaultKey);
        _entries = const [];
        _authState = VaultAuthState.unlocked;
        autoLockManager.startSession();
      } finally {
        derived.zeroize();
        VaultCryptoEngine.zeroize(vaultKey);
      }
    });
  }

  Future<void> loginExistingAccount({
    required String email,
    required String masterPassword,
    required String serverUrl,
    bool enableBiometrics = false,
  }) async {
    await _runBusy(() async {
      _clearMessages();
      final trimmedEmail = email.trim().toLowerCase();
      final trimmedServer = serverUrl.trim();
      if (trimmedServer.isEmpty) {
        throw ArgumentError('登录已有跨设备账号需要填写同步服务器地址');
      }

      final kdfParams = await _syncClient.fetchAuthParams(
        trimmedServer,
        trimmedEmail,
      );
      final derived = await _kdf.deriveMasterKeys(
        masterPassword: masterPassword,
        params: kdfParams,
      );

      try {
        final session = await _syncClient.login(
          serverUrl: trimmedServer,
          email: trimmedEmail,
          authKey: derived.authKeyBase64,
        );

        final vaultKey = await _crypto.unwrapVaultKey(
          encryptedVaultKeyB64: session.encryptedVaultKey,
          nonceB64: session.vaultKeyNonce,
          kek: derived.toKekSecretKey(),
          keyVersion: session.keyVersion,
        );

        String? bioWrapped;
        String? bioNonce;
        var bioEnabled = false;
        if (enableBiometrics && _biometricHardwareAvailable) {
          final hw = await _keystore.wrapVaultKeyWithBiometrics(vaultKey);
          bioWrapped = hw.wrappedKeyB64;
          bioNonce = hw.nonceB64;
          bioEnabled = true;
        }

        final meta = VaultMeta(
          vaultId: session.userId,
          email: session.email,
          serverUrl: trimmedServer,
          kdfParams: kdfParams,
          encryptedVaultKey: session.encryptedVaultKey,
          vaultKeyNonce: session.vaultKeyNonce,
          bioWrappedVaultKey: bioWrapped,
          bioNonce: bioNonce,
          biometricEnabled: bioEnabled,
          keyVersion: session.keyVersion,
          lastSyncCursor: 0,
          authToken: session.token,
        );

        await _db.saveMeta(meta);
        _meta = meta;
        _vaultKeyBytes = vaultKey;
        _authState = VaultAuthState.unlocked;
        autoLockManager.startSession();
        await _pullAndMerge();
        await _reloadEntriesFromDb();
      } finally {
        derived.zeroize();
      }
    });
  }

  Future<bool> unlockWithMasterPassword(String masterPassword) async {
    final currentMeta = _meta;
    if (currentMeta == null) return false;

    if (lockoutRemainingSeconds > 0) {
      _errorMessage = '尝试次数过多，请等待 $lockoutRemainingSeconds 秒后再试';
      notifyListeners();
      return false;
    }

    return _runBusy(() async {
      _clearMessages();
      final derived = await _kdf.deriveMasterKeys(
        masterPassword: masterPassword,
        params: currentMeta.kdfParams,
      );

      try {
        final vaultKey = await _crypto.unwrapVaultKey(
          encryptedVaultKeyB64: currentMeta.encryptedVaultKey,
          nonceB64: currentMeta.vaultKeyNonce,
          kek: derived.toKekSecretKey(),
          keyVersion: currentMeta.keyVersion,
        );

        _failedAttempts = 0;
        _lockoutUntil = null;
        _vaultKeyBytes = vaultKey;
        _authState = VaultAuthState.unlocked;
        autoLockManager.startSession();

        // Refresh auth token silently if remote sync is enabled
        if (currentMeta.serverUrl.isNotEmpty) {
          try {
            final session = await _syncClient.login(
              serverUrl: currentMeta.serverUrl,
              email: currentMeta.email,
              authKey: derived.authKeyBase64,
            );
            final updatedMeta = currentMeta.copyWith(authToken: session.token);
            await _db.saveMeta(updatedMeta);
            _meta = updatedMeta;
          } catch (_) {
            // Allow offline unlock even if server is unreachable
          }
        }

        await _reloadEntriesFromDb();
        return true;
      } catch (_) {
        _failedAttempts++;
        if (_failedAttempts >= 3) {
          final exponent = min(_failedAttempts - 3, 5);
          final waitSec = 10 * (1 << exponent);
          _lockoutUntil = DateTime.now().add(Duration(seconds: waitSec));
          _errorMessage = '主密码错误，已触发防暴力破解保护，请 $waitSec 秒后再试';
        } else {
          _errorMessage = '主密码错误（剩余 ${3 - _failedAttempts} 次机会后将触发冷却）';
        }
        return false;
      } finally {
        derived.zeroize();
      }
    });
  }

  Future<bool> unlockWithBiometrics() async {
    final currentMeta = _meta;
    if (currentMeta == null ||
        !currentMeta.biometricEnabled ||
        currentMeta.bioWrappedVaultKey == null ||
        currentMeta.bioNonce == null) {
      _errorMessage = '当前未启用生物识别解锁';
      notifyListeners();
      return false;
    }

    return _runBusy(() async {
      _clearMessages();
      try {
        final vaultKey = await _keystore.unlockVaultKeyWithBiometrics(
          wrappedKeyB64: currentMeta.bioWrappedVaultKey!,
          nonceB64: currentMeta.bioNonce!,
        );
        _failedAttempts = 0;
        _lockoutUntil = null;
        _vaultKeyBytes = vaultKey;
        _authState = VaultAuthState.unlocked;
        autoLockManager.startSession();
        await _reloadEntriesFromDb();
        return true;
      } catch (e) {
        final msg = e.toString();
        if (msg.contains('KEY_INVALIDATED') ||
            msg.contains('permanently invalidated')) {
          final updated = currentMeta.copyWith(
            biometricEnabled: false,
            clearBioKeys: true,
          );
          await _db.saveMeta(updated);
          _meta = updated;
          _errorMessage = '检测到系统生物识别信息发生变更，生物识别密钥已自动作废，请使用主密码解锁';
        } else {
          _errorMessage = '生物识别验证未通过，请重试或改用主密码';
        }
        return false;
      }
    });
  }

  Future<void> setBiometricEnabled(bool enable) async {
    final currentMeta = _meta;
    final key = _vaultKeyBytes;
    if (currentMeta == null || key == null) return;

    await _runBusy(() async {
      _clearMessages();
      if (enable) {
        if (!_biometricHardwareAvailable) {
          throw StateError('当前设备不支持强生物识别硬件模块');
        }
        final hw = await _keystore.wrapVaultKeyWithBiometrics(key);
        final updated = currentMeta.copyWith(
          biometricEnabled: true,
          bioWrappedVaultKey: hw.wrappedKeyB64,
          bioNonce: hw.nonceB64,
        );
        await _db.saveMeta(updated);
        _meta = updated;
        _statusMessage = '已启用硬件级生物识别解锁';
      } else {
        await _keystore.clearBiometricKey();
        final updated = currentMeta.copyWith(
          biometricEnabled: false,
          clearBioKeys: true,
        );
        await _db.saveMeta(updated);
        _meta = updated;
        _statusMessage = '已关闭生物识别解锁';
      }
    });
  }

  Future<void> addEntry({
    required String name,
    required String url,
    required String username,
    required String password,
    required String notes,
  }) async {
    final key = _vaultKeyBytes;
    final currentMeta = _meta;
    if (key == null || currentMeta == null) {
      throw StateError('Vault is locked');
    }

    autoLockManager.recordInteraction();
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final id = _uuid.v4();
    final payload = {
      'schema_version': 1,
      'name': name.trim(),
      'url': url.trim(),
      'username': username.trim(),
      'password': password,
      'notes': notes.trim(),
      'password_updated_at': now,
    };

    final blob = await _crypto.encryptPayload(
      vaultKeyBytes: key,
      entryId: id,
      keyVersion: currentMeta.keyVersion,
      payload: payload,
    );

    final encrypted = EncryptedVaultEntry(
      id: id,
      encryptedPayload: blob.ciphertextB64,
      nonce: blob.nonceB64,
      keyVersion: currentMeta.keyVersion,
      revision: 0,
      syncStatus: 1,
      createdAt: now,
      updatedAt: now,
    );

    await _db.upsertEntry(encrypted);
    await _reloadEntriesFromDb();
    if (isRemoteSyncConfigured) {
      unawaited(syncNow());
    }
  }

  Future<void> updateEntry({
    required DecryptedVaultEntry existing,
    required String name,
    required String url,
    required String username,
    required String password,
    required String notes,
  }) async {
    final key = _vaultKeyBytes;
    final currentMeta = _meta;
    if (key == null || currentMeta == null) {
      throw StateError('Vault is locked');
    }

    autoLockManager.recordInteraction();
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final passwordChanged = existing.password != password;
    final payload = {
      'schema_version': 1,
      'name': name.trim(),
      'url': url.trim(),
      'username': username.trim(),
      'password': password,
      'notes': notes.trim(),
      'password_updated_at': passwordChanged ? now : existing.passwordUpdatedAt,
    };

    final blob = await _crypto.encryptPayload(
      vaultKeyBytes: key,
      entryId: existing.id,
      keyVersion: currentMeta.keyVersion,
      payload: payload,
    );

    final encrypted = EncryptedVaultEntry(
      id: existing.id,
      encryptedPayload: blob.ciphertextB64,
      nonce: blob.nonceB64,
      keyVersion: currentMeta.keyVersion,
      revision: existing.revision,
      syncStatus: 1,
      createdAt: existing.createdAt,
      updatedAt: now,
    );

    await _db.upsertEntry(encrypted);
    await _reloadEntriesFromDb();
    if (isRemoteSyncConfigured) {
      unawaited(syncNow());
    }
  }

  Future<void> deleteEntry(DecryptedVaultEntry existing) async {
    final key = _vaultKeyBytes;
    final currentMeta = _meta;
    if (key == null || currentMeta == null) {
      throw StateError('Vault is locked');
    }

    autoLockManager.recordInteraction();
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    // Encrypt a clean tombstone payload before marking deleted_at
    final blob = await _crypto.encryptPayload(
      vaultKeyBytes: key,
      entryId: existing.id,
      keyVersion: currentMeta.keyVersion,
      payload: {
        'schema_version': 1,
        'name': '',
        'url': '',
        'username': '',
        'password': '',
        'notes': '',
        'deleted': true,
      },
    );

    final tombstone = EncryptedVaultEntry(
      id: existing.id,
      encryptedPayload: blob.ciphertextB64,
      nonce: blob.nonceB64,
      keyVersion: currentMeta.keyVersion,
      revision: existing.revision,
      syncStatus: 1,
      createdAt: existing.createdAt,
      updatedAt: now,
      deletedAt: now,
    );

    await _db.upsertEntry(tombstone);
    await _reloadEntriesFromDb();
    if (isRemoteSyncConfigured) {
      unawaited(syncNow());
    }
  }

  Future<void> syncNow() async {
    if (!_canSync) return;
    _syncRequested = true;
    await (_syncFuture ??= Future<void>.microtask(_syncRequestedChanges));
  }

  bool get _canSync =>
      isRemoteSyncConfigured &&
      _meta?.authToken != null &&
      _vaultKeyBytes != null;

  Future<void> _syncRequestedChanges() async {
    notifyListeners();
    try {
      while (_syncRequested && _canSync) {
        _syncRequested = false;
        await _pullAndMerge();
        await _pushPending();
        await _reloadEntriesFromDb();
        _statusMessage = '跨设备同步完成';
        _errorMessage = null;
      }
    } catch (e) {
      _errorMessage = '同步失败：$e';
    } finally {
      _syncRequested = false;
      _syncFuture = null;
      notifyListeners();
    }
  }

  Future<void> _pullAndMerge() async {
    final currentMeta = _meta;
    if (currentMeta == null ||
        currentMeta.serverUrl.isEmpty ||
        currentMeta.authToken == null) {
      return;
    }
    final pullRes = await _syncClient.pull(
      serverUrl: currentMeta.serverUrl,
      token: currentMeta.authToken!,
      sinceSeq: currentMeta.lastSyncCursor,
    );

    for (final remote in pullRes.entries) {
      final local = await _db.getEntryById(remote.id);
      if (local == null || local.syncStatus == 0) {
        await _db.upsertEntry(remote);
      } else if (remote.updatedAt >= local.updatedAt) {
        // Preserve local dirty edit if local is newer; otherwise accept remote
        await _db.upsertEntry(remote);
      }
    }

    if (pullRes.latestSeq > currentMeta.lastSyncCursor) {
      final updated = currentMeta.copyWith(lastSyncCursor: pullRes.latestSeq);
      await _db.saveMeta(updated);
      _meta = updated;
    }
  }

  Future<void> _pushPending() async {
    final currentMeta = _meta;
    if (currentMeta == null ||
        currentMeta.serverUrl.isEmpty ||
        currentMeta.authToken == null) {
      return;
    }
    final pending = await _db.listPendingSyncEntries();
    if (pending.isEmpty) return;

    final pushRes = await _syncClient.push(
      serverUrl: currentMeta.serverUrl,
      token: currentMeta.authToken!,
      entries: pending,
    );

    for (final acc in pushRes.accepted) {
      await _db.upsertEntry(acc);
    }

    // Handle optimistic-lock conflicts without losing local edits:
    // keep server version under original ID, and duplicate local edit as a new conflict entry.
    for (final conflict in pushRes.conflicts) {
      final local = await _db.getEntryById(conflict.id);
      if (conflict.serverEntry != null) {
        await _db.upsertEntry(conflict.serverEntry!);
      }
      if (local != null && local.deletedAt == null && _vaultKeyBytes != null) {
        final localPayload = await _crypto.decryptPayload(
          vaultKeyBytes: _vaultKeyBytes!,
          entryId: local.id,
          keyVersion: local.keyVersion,
          ciphertextB64: local.encryptedPayload,
          nonceB64: local.nonce,
        );
        localPayload['name'] = '${localPayload['name']} (冲突副本)';
        final newId = _uuid.v4();
        final blob = await _crypto.encryptPayload(
          vaultKeyBytes: _vaultKeyBytes!,
          entryId: newId,
          keyVersion: currentMeta.keyVersion,
          payload: localPayload,
        );
        await _db.upsertEntry(
          EncryptedVaultEntry(
            id: newId,
            encryptedPayload: blob.ciphertextB64,
            nonce: blob.nonceB64,
            keyVersion: currentMeta.keyVersion,
            revision: 0,
            syncStatus: 1,
            createdAt: local.createdAt,
            updatedAt: local.updatedAt,
          ),
        );
      }
    }

    if (pushRes.latestSeq > (_meta?.lastSyncCursor ?? 0)) {
      final updated = (_meta ?? currentMeta).copyWith(
        lastSyncCursor: pushRes.latestSeq,
      );
      await _db.saveMeta(updated);
      _meta = updated;
    }
  }

  void runSearch(String query) {
    autoLockManager.recordInteraction();
    searchController.search(_entries, query);
    notifyListeners();
  }

  int? nextSearchMatch() {
    autoLockManager.recordInteraction();
    final idx = searchController.nextMatch();
    notifyListeners();
    return idx;
  }

  int? previousSearchMatch() {
    autoLockManager.recordInteraction();
    final idx = searchController.previousMatch();
    notifyListeners();
    return idx;
  }

  Future<void> copySecret(
    String secret, {
    Duration ttl = const Duration(seconds: 30),
  }) async {
    autoLockManager.recordInteraction();
    await clipboard.copySecret(secret, ttl: ttl);
  }

  String generatePassword({
    int length = 16,
    bool includeSymbols = true,
    bool excludeAmbiguous = true,
  }) {
    autoLockManager.recordInteraction();
    return _crypto.generateStrongPassword(
      length: length,
      includeSymbols: includeSymbols,
      excludeAmbiguous: excludeAmbiguous,
    );
  }

  Future<void> updateServerUrl(String serverUrl) async {
    final currentMeta = _meta;
    if (currentMeta == null) return;
    final updated = currentMeta.copyWith(serverUrl: serverUrl.trim());
    await _db.saveMeta(updated);
    _meta = updated;
    notifyListeners();
  }

  void lock() {
    if (_authState == VaultAuthState.uninitialized) return;
    autoLockManager.stopSession();
    VaultCryptoEngine.zeroize(_vaultKeyBytes);
    _vaultKeyBytes = null;
    _entries = const [];
    searchController.clear();
    _statusMessage = null;
    _authState = VaultAuthState.locked;
    notifyListeners();
  }

  Future<void> resetLocalVault() async {
    lock();
    await _keystore.clearBiometricKey();
    await _db.clearAll();
    _meta = null;
    _authState = VaultAuthState.uninitialized;
    notifyListeners();
  }

  Future<void> deleteCloudAccountAndReset(String masterPassword) async {
    final currentMeta = _meta;
    if (currentMeta == null) return;
    if (currentMeta.serverUrl.isEmpty || currentMeta.authToken == null) {
      await resetLocalVault();
      return;
    }

    await _runBusy(() async {
      final derived = await _kdf.deriveMasterKeys(
        masterPassword: masterPassword,
        params: currentMeta.kdfParams,
      );
      try {
        await _syncClient.deleteAccount(
          serverUrl: currentMeta.serverUrl,
          token: currentMeta.authToken!,
          authKey: derived.authKeyBase64,
        );
      } finally {
        derived.zeroize();
      }
      await resetLocalVault();
    });
  }

  Future<void> _reloadEntriesFromDb() async {
    final key = _vaultKeyBytes;
    if (key == null) {
      _entries = const [];
      notifyListeners();
      return;
    }
    final encryptedRows = await _db.listActiveEntries();
    final decrypted = <DecryptedVaultEntry>[];
    for (final row in encryptedRows) {
      final payload = await _crypto.decryptPayload(
        vaultKeyBytes: key,
        entryId: row.id,
        keyVersion: row.keyVersion,
        ciphertextB64: row.encryptedPayload,
        nonceB64: row.nonce,
      );
      decrypted.add(DecryptedVaultEntry.fromPayloadJson(
        meta: row,
        payload: payload,
      ));
    }
    _entries = decrypted;
    if (searchController.lastQuery.isNotEmpty) {
      searchController.search(_entries, searchController.lastQuery);
    }
    notifyListeners();
  }

  Future<T> _runBusy<T>(Future<T> Function() action) async {
    _isBusy = true;
    notifyListeners();
    try {
      return await action();
    } catch (e) {
      _errorMessage = e.toString();
      rethrow;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  void _clearMessages() {
    _errorMessage = null;
    _statusMessage = null;
  }

  @override
  void dispose() {
    VaultCryptoEngine.zeroize(_vaultKeyBytes);
    autoLockManager.dispose();
    clipboard.dispose();
    super.dispose();
  }
}
