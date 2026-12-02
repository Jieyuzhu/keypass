import '../models/vault_entry.dart';
import '../models/vault_meta.dart';

abstract class VaultStorage {
  Future<VaultMeta?> getMeta();
  Future<void> saveMeta(VaultMeta meta);
  Future<List<EncryptedVaultEntry>> listActiveEntries();
  Future<List<EncryptedVaultEntry>> listPendingSyncEntries();
  Future<EncryptedVaultEntry?> getEntryById(String id);
  Future<void> upsertEntry(EncryptedVaultEntry entry);
  Future<void> clearAll();
  Future<void> close();
}

class InMemoryVaultStorage implements VaultStorage {
  VaultMeta? _meta;
  final Map<String, EncryptedVaultEntry> _entries = {};

  @override
  Future<VaultMeta?> getMeta() async => _meta;

  @override
  Future<void> saveMeta(VaultMeta meta) async {
    _meta = meta;
  }

  @override
  Future<List<EncryptedVaultEntry>> listActiveEntries() async {
    final list = _entries.values.where((e) => e.deletedAt == null).toList();
    list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  @override
  Future<List<EncryptedVaultEntry>> listPendingSyncEntries() async {
    final list = _entries.values.where((e) => e.syncStatus != 0).toList();
    list.sort((a, b) => a.updatedAt.compareTo(b.updatedAt));
    return list;
  }

  @override
  Future<EncryptedVaultEntry?> getEntryById(String id) async => _entries[id];

  @override
  Future<void> upsertEntry(EncryptedVaultEntry entry) async {
    _entries[entry.id] = entry;
  }

  @override
  Future<void> clearAll() async {
    _entries.clear();
    _meta = null;
  }

  @override
  Future<void> close() async {}
}
