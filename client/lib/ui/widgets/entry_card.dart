import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../data/models/vault_entry.dart';

class EntryCard extends StatefulWidget {
  final DecryptedVaultEntry entry;
  final AppStrings strings;
  final bool isMatched;
  final bool isActiveMatch;
  final Duration autoHideDuration;
  final VoidCallback onCopyPassword;
  final VoidCallback onCopyUsername;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const EntryCard({
    super.key,
    required this.entry,
    required this.strings,
    required this.isMatched,
    required this.isActiveMatch,
    this.autoHideDuration = const Duration(seconds: 15),
    required this.onCopyPassword,
    required this.onCopyUsername,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<EntryCard> createState() => _EntryCardState();
}

class _EntryCardState extends State<EntryCard> {
  bool _showPassword = false;
  int _remainingSeconds = 0;
  Timer? _hideTimer;

  void _togglePasswordVisibility() {
    _hideTimer?.cancel();
    if (_showPassword) {
      setState(() {
        _showPassword = false;
        _remainingSeconds = 0;
      });
      return;
    }

    final totalSec = widget.autoHideDuration.inSeconds.clamp(1, 300);
    setState(() {
      _showPassword = true;
      _remainingSeconds = totalSec;
    });

    _hideTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_remainingSeconds <= 1) {
        timer.cancel();
        setState(() {
          _showPassword = false;
          _remainingSeconds = 0;
        });
      } else {
        setState(() {
          _remainingSeconds--;
        });
      }
    });
  }

  @override
  void didUpdateWidget(covariant EntryCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entry.id != widget.entry.id) {
      _hideTimer?.cancel();
      _showPassword = false;
      _remainingSeconds = 0;
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final e = widget.entry;
    final s = widget.strings;

    final BorderSide borderSide;
    final Color cardColor;
    if (widget.isActiveMatch) {
      borderSide = BorderSide(color: scheme.primary, width: 2.2);
      cardColor = scheme.primaryContainer.withValues(alpha: 0.35);
    } else if (widget.isMatched) {
      borderSide = BorderSide(color: scheme.secondary, width: 1.2);
      cardColor = scheme.secondaryContainer.withValues(alpha: 0.2);
    } else {
      borderSide = BorderSide(color: scheme.outlineVariant);
      cardColor = scheme.surface;
    }

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      color: cardColor,
      elevation: widget.isActiveMatch ? 2 : 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: borderSide,
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: scheme.primaryContainer,
                  child: Text(
                    e.name.isEmpty ? '?' : e.name[0].toUpperCase(),
                    style: TextStyle(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              e.name,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (widget.isActiveMatch) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.primary,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                s.activeMatchBadge,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(color: scheme.onPrimary),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (e.url.isNotEmpty)
                        Text(
                          e.url,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: s.edit,
                  icon: const Icon(Icons.edit_outlined, size: 20),
                  onPressed: widget.onEdit,
                ),
                IconButton(
                  tooltip: s.delete,
                  icon: Icon(
                    Icons.delete_outline,
                    size: 20,
                    color: scheme.error,
                  ),
                  onPressed: widget.onDelete,
                ),
              ],
            ),
            const Divider(height: 18),
            Row(
              children: [
                const Icon(Icons.person_outline, size: 16),
                const SizedBox(width: 6),
                Expanded(
                  child: SelectableText(
                    e.username.isEmpty ? s.noUsername : e.username,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
                TextButton.icon(
                  onPressed: e.username.isEmpty ? null : widget.onCopyUsername,
                  icon: const Icon(Icons.copy, size: 15),
                  label: Text(s.copyUsername),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.key_outlined, size: 16),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _showPassword ? e.password : '••••••••••••',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontFamily: 'monospace',
                          letterSpacing: _showPassword ? 0.5 : 2.0,
                        ),
                  ),
                ),
                if (_showPassword)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Text(
                      '${_remainingSeconds}s',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                IconButton(
                  tooltip: _showPassword
                      ? s.hidePasswordTooltip
                      : s.showPasswordTooltip(widget.autoHideDuration.inSeconds),
                  icon: Icon(
                    _showPassword
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 20,
                  ),
                  onPressed: _togglePasswordVisibility,
                ),
                FilledButton.tonalIcon(
                  onPressed: widget.onCopyPassword,
                  icon: const Icon(Icons.content_copy, size: 15),
                  label: Text(s.copyPassword),
                ),
              ],
            ),
            if (e.notes.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  e.notes,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
