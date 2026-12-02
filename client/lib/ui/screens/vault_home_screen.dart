import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../data/models/vault_entry.dart';
import '../../state/settings_controller.dart';
import '../../state/vault_controller.dart';
import '../widgets/entry_card.dart';
import 'entry_editor_sheet.dart';
import 'settings_screen.dart';

class VaultHomeScreen extends StatefulWidget {
  final VaultController controller;
  final SettingsController settings;
  final Duration? autoHideDurationOverride;

  const VaultHomeScreen({
    super.key,
    required this.controller,
    required this.settings,
    this.autoHideDurationOverride,
  });

  @override
  State<VaultHomeScreen> createState() => _VaultHomeScreenState();
}

class _VaultHomeScreenState extends State<VaultHomeScreen> {
  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToActiveMatch() {
    final activeIdx = widget.controller.searchController.activeEntryIndex;
    if (activeIdx == null ||
        activeIdx < 0 ||
        activeIdx >= widget.controller.entries.length) {
      return;
    }
    final entry = widget.controller.entries[activeIdx];
    final key = GlobalObjectKey('entry_${entry.id}');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = key.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 220),
          alignment: 0.2,
        );
      }
    });
  }

  Future<void> _openEditor([DecryptedVaultEntry? existing]) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => EntryEditorSheet(
        controller: widget.controller,
        settings: widget.settings,
        existing: existing,
      ),
    );
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(
          vaultController: widget.controller,
          settingsController: widget.settings,
        ),
      ),
    );
  }

  Future<void> _confirmDelete(DecryptedVaultEntry entry, AppStrings s) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.deleteConfirmTitle),
        content: Text(s.deleteConfirmBody(entry.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(s.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(s.confirmDelete),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.controller.deleteEntry(entry);
    }
  }

  Future<void> _copySecret(
    String secret,
    String label,
    AppStrings s,
  ) async {
    final ttl = widget.settings.clipboardClearDuration;
    await widget.controller.copySecret(secret, ttl: ttl);
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(s.copiedWithAutoClear(label, ttl.inSeconds)),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final s = widget.settings.strings();
    final entries = ctrl.entries;
    final search = ctrl.searchController;
    final hasQuery = _searchCtrl.text.trim().isNotEmpty;
    final autoHideDuration = widget.autoHideDurationOverride ??
        widget.settings.passwordAutoHideDuration;

    return Listener(
      onPointerDown: (_) => ctrl.autoLockManager.recordInteraction(),
      child: Scaffold(
        appBar: AppBar(
          title: const Text(AppStrings.appName),
          actions: [
            if (ctrl.isRemoteSyncConfigured)
              IconButton(
                tooltip: s.syncNowTooltip,
                onPressed: ctrl.isSyncing ? null : ctrl.syncNow,
                icon: ctrl.isSyncing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.sync),
              ),
            if (ctrl.biometricHardwareAvailable)
              IconButton(
                tooltip: ctrl.meta?.biometricEnabled == true
                    ? s.biometricOnTooltip
                    : s.biometricOffTooltip,
                icon: Icon(
                  ctrl.meta?.biometricEnabled == true
                      ? Icons.fingerprint
                      : Icons.fingerprint_outlined,
                  color: ctrl.meta?.biometricEnabled == true
                      ? Theme.of(context).colorScheme.primary
                      : null,
                ),
                onPressed: () => ctrl.setBiometricEnabled(
                  !(ctrl.meta?.biometricEnabled ?? false),
                ),
              ),
            IconButton(
              key: const Key('open_settings_button'),
              tooltip: s.settings,
              icon: const Icon(Icons.settings_outlined),
              onPressed: _openSettings,
            ),
            IconButton(
              tooltip: s.lockNowTooltip,
              icon: const Icon(Icons.lock_outline),
              onPressed: ctrl.lock,
            ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('vault_search_field'),
                      controller: _searchCtrl,
                      onChanged: (q) {
                        ctrl.runSearch(q);
                        _scrollToActiveMatch();
                      },
                      onSubmitted: (_) {
                        ctrl.nextSearchMatch();
                        _scrollToActiveMatch();
                      },
                      decoration: InputDecoration(
                        hintText: s.searchHint,
                        prefixIcon: const Icon(Icons.search),
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        suffixIcon: hasQuery
                            ? IconButton(
                                tooltip: s.clearSearchTooltip,
                                icon: const Icon(Icons.close),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  ctrl.runSearch('');
                                },
                              )
                            : null,
                      ),
                    ),
                  ),
                  if (hasQuery) ...[
                    const SizedBox(width: 8),
                    Chip(
                      label: Text(
                        search.progressLabel,
                        key: const Key('search_progress_label'),
                      ),
                    ),
                    const SizedBox(width: 4),
                    FilledButton.tonal(
                      key: const Key('search_next_button'),
                      onPressed: search.matchedIndices.isEmpty
                          ? null
                          : () {
                              ctrl.nextSearchMatch();
                              _scrollToActiveMatch();
                            },
                      child: Text(s.nextMatchButton),
                    ),
                  ],
                ],
              ),
            ),
            if (ctrl.statusMessage != null || ctrl.errorMessage != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                child: Row(
                  children: [
                    Icon(
                      ctrl.errorMessage != null
                          ? Icons.warning_amber_rounded
                          : Icons.check_circle_outline,
                      size: 16,
                      color: ctrl.errorMessage != null
                          ? Theme.of(context).colorScheme.error
                          : Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        ctrl.errorMessage ?? ctrl.statusMessage!,
                        style: Theme.of(context).textTheme.bodySmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: entries.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.enhanced_encryption_outlined,
                            size: 56,
                            color: Theme.of(context).colorScheme.outline,
                          ),
                          const SizedBox(height: 12),
                          Text(s.emptyVaultHint),
                          const SizedBox(height: 8),
                          FilledButton.icon(
                            onPressed: () => _openEditor(),
                            icon: const Icon(Icons.add),
                            label: Text(s.addFirstEntry),
                          ),
                        ],
                      ),
                    )
                  : SingleChildScrollView(
                      controller: _scrollCtrl,
                      padding: const EdgeInsets.only(bottom: 88),
                      child: Column(
                        children: [
                          for (var i = 0; i < entries.length; i++)
                            KeyedSubtree(
                              key: GlobalObjectKey('entry_${entries[i].id}'),
                              child: EntryCard(
                                entry: entries[i],
                                strings: s,
                                isMatched: search.isMatched(i),
                                isActiveMatch: search.isActive(i),
                                autoHideDuration: autoHideDuration,
                                onCopyPassword: () => _copySecret(
                                  entries[i].password,
                                  s.passwordWord,
                                  s,
                                ),
                                onCopyUsername: () => _copySecret(
                                  entries[i].username,
                                  s.usernameWord,
                                  s,
                                ),
                                onEdit: () => _openEditor(entries[i]),
                                onDelete: () => _confirmDelete(entries[i], s),
                              ),
                            ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          key: const Key('add_entry_fab'),
          onPressed: () => _openEditor(),
          icon: const Icon(Icons.add),
          label: Text(s.addEntryFab),
        ),
      ),
    );
  }
}
