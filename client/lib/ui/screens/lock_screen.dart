import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../state/settings_controller.dart';
import '../../state/vault_controller.dart';

class LockScreen extends StatefulWidget {
  final VaultController controller;
  final SettingsController settings;
  final bool autoPromptBiometrics;

  const LockScreen({
    super.key,
    required this.controller,
    required this.settings,
    this.autoPromptBiometrics = false,
  });

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final _passwordCtrl = TextEditingController();
  bool _obscure = true;
  bool _showMasterInput = false;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    _showMasterInput = !widget.controller.canUnlockWithBiometrics;
    if (widget.autoPromptBiometrics &&
        widget.controller.canUnlockWithBiometrics) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _triggerBiometrics();
      });
    }
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && widget.controller.lockoutRemainingSeconds > 0) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _triggerBiometrics() async {
    final ok = await widget.controller.unlockWithBiometrics();
    if (!ok && mounted) {
      setState(() {
        _showMasterInput = true;
      });
    }
  }

  Future<void> _unlockWithPassword() async {
    final pwd = _passwordCtrl.text;
    if (pwd.isEmpty) return;
    final ok = await widget.controller.unlockWithMasterPassword(pwd);
    if (ok) {
      _passwordCtrl.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final s = widget.settings.strings();
    final scheme = Theme.of(context).colorScheme;
    final lockoutSec = ctrl.lockoutRemainingSeconds;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text(AppStrings.appName),
        actions: [
          PopupMenuButton<AppLanguage>(
            tooltip: s.language,
            icon: const Icon(Icons.language),
            onSelected: widget.settings.setLanguage,
            itemBuilder: (_) => [
              for (final lang in AppLanguage.values)
                PopupMenuItem(
                  value: lang,
                  child: Row(
                    children: [
                      if (widget.settings.language == lang)
                        Icon(Icons.check, size: 18, color: scheme.primary)
                      else
                        const SizedBox(width: 18),
                      const SizedBox(width: 8),
                      Text(lang.nativeLabel),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 64,
                    color: scheme.primary,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    s.vaultLockedTitle,
                    textAlign: TextAlign.center,
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    s.vaultLockedSubtitle,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                  if (ctrl.meta != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      ctrl.meta!.email,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: scheme.primary,
                          ),
                    ),
                  ],
                  const SizedBox(height: 28),
                  if (ctrl.canUnlockWithBiometrics) ...[
                    FilledButton.icon(
                      onPressed: ctrl.isBusy ? null : _triggerBiometrics,
                      icon: const Icon(Icons.fingerprint, size: 26),
                      label: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(s.unlockWithBiometrics),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (!_showMasterInput && ctrl.canUnlockWithBiometrics)
                    TextButton(
                      onPressed: () => setState(() => _showMasterInput = true),
                      child: Text(s.switchToMasterPassword),
                    ),
                  if (_showMasterInput) ...[
                    TextField(
                      controller: _passwordCtrl,
                      obscureText: _obscure,
                      autocorrect: false,
                      enableSuggestions: false,
                      enableIMEPersonalizedLearning: false,
                      onSubmitted: (_) => _unlockWithPassword(),
                      decoration: InputDecoration(
                        labelText: s.masterPasswordShort,
                        prefixIcon: const Icon(Icons.password),
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          icon: Icon(_obscure
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined),
                          onPressed: () =>
                              setState(() => _obscure = !_obscure),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    FilledButton.tonalIcon(
                      onPressed: (ctrl.isBusy || lockoutSec > 0)
                          ? null
                          : _unlockWithPassword,
                      icon: ctrl.isBusy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.lock_open),
                      label: Text(
                        lockoutSec > 0
                            ? s.lockoutCooldown(lockoutSec)
                            : s.unlockWithMasterPassword,
                      ),
                    ),
                  ],
                  if (ctrl.errorMessage != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: scheme.errorContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        ctrl.errorMessage!,
                        style: TextStyle(color: scheme.onErrorContainer),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
