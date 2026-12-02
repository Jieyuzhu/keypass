import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../state/settings_controller.dart';
import '../../state/vault_controller.dart';
import '../widgets/strength_meter.dart';

class AuthSetupScreen extends StatefulWidget {
  final VaultController controller;
  final SettingsController settings;

  const AuthSetupScreen({
    super.key,
    required this.controller,
    required this.settings,
  });

  @override
  State<AuthSetupScreen> createState() => _AuthSetupScreenState();
}

class _AuthSetupScreenState extends State<AuthSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  final _serverCtrl = TextEditingController(
    text: (kIsWeb && Uri.base.scheme.startsWith('http')) ? Uri.base.origin : '',
  );

  bool _isLoginMode = false;
  bool _enableRemoteSync = false;
  bool _enableBiometrics = true;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    _serverCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit(AppStrings s) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    try {
      if (_isLoginMode) {
        await widget.controller.loginExistingAccount(
          email: _emailCtrl.text,
          masterPassword: _passwordCtrl.text,
          serverUrl: _serverCtrl.text,
          enableBiometrics:
              _enableBiometrics && widget.controller.biometricHardwareAvailable,
        );
      } else {
        final recoveryKey = await widget.controller.createVault(
          email: _emailCtrl.text,
          masterPassword: _passwordCtrl.text,
          serverUrl: _enableRemoteSync ? _serverCtrl.text : '',
          enableBiometrics:
              _enableBiometrics && widget.controller.biometricHardwareAvailable,
        );
        if (!mounted) return;
        await _showRecoveryKeyDialog(recoveryKey, s);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.operationFailed(e))),
      );
    }
  }

  Future<void> _showRecoveryKeyDialog(String recoveryKey, AppStrings s) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(s.recoveryTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.recoveryBody),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: SelectableText(
                recoveryKey,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: recoveryKey));
              ScaffoldMessenger.of(ctx).showSnackBar(
                SnackBar(content: Text(s.recoveryCopied)),
              );
            },
            icon: const Icon(Icons.copy),
            label: Text(s.copyRecoveryKey),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(s.savedRecoveryButton),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final s = widget.settings.strings();
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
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
              constraints: const BoxConstraints(maxWidth: 460),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(
                      Icons.verified_user_outlined,
                      size: 56,
                      color: scheme.primary,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      s.setupTitle,
                      textAlign: TextAlign.center,
                      style: Theme.of(context)
                          .textTheme
                          .headlineSmall
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.setupSubtitle,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 24),
                    SegmentedButton<bool>(
                      segments: [
                        ButtonSegment(
                          value: false,
                          label: Text(s.createVaultTab),
                          icon: const Icon(Icons.add_moderator_outlined),
                        ),
                        ButtonSegment(
                          value: true,
                          label: Text(s.loginAccountTab),
                          icon: const Icon(Icons.cloud_download_outlined),
                        ),
                      ],
                      selected: {_isLoginMode},
                      onSelectionChanged: (val) {
                        setState(() {
                          _isLoginMode = val.first;
                          if (_isLoginMode) _enableRemoteSync = true;
                        });
                      },
                    ),
                    const SizedBox(height: 20),
                    TextFormField(
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: InputDecoration(
                        labelText: s.emailLabel,
                        hintText: 'alice@example.com',
                        prefixIcon: const Icon(Icons.email_outlined),
                        border: const OutlineInputBorder(),
                      ),
                      validator: (v) {
                        final text = (v ?? '').trim();
                        if (text.isEmpty || !text.contains('@')) {
                          return s.emailInvalid;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _passwordCtrl,
                      obscureText: _obscurePassword,
                      autocorrect: false,
                      enableSuggestions: false,
                      enableIMEPersonalizedLearning: false,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: s.masterPasswordLabel,
                        prefixIcon: const Icon(Icons.lock_outline),
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          icon: Icon(_obscurePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined),
                          onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword),
                        ),
                      ),
                      validator: (v) {
                        if ((v ?? '').length < 8) {
                          return s.masterPasswordTooShort;
                        }
                        return null;
                      },
                    ),
                    if (!_isLoginMode) ...[
                      const SizedBox(height: 10),
                      PasswordStrengthMeter(
                        password: _passwordCtrl.text,
                        strings: s,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _confirmCtrl,
                        obscureText: _obscurePassword,
                        autocorrect: false,
                        enableSuggestions: false,
                        enableIMEPersonalizedLearning: false,
                        decoration: InputDecoration(
                          labelText: s.confirmMasterPasswordLabel,
                          prefixIcon: const Icon(Icons.lock_reset_outlined),
                          border: const OutlineInputBorder(),
                        ),
                        validator: (v) {
                          if (v != _passwordCtrl.text) {
                            return s.passwordMismatch;
                          }
                          return null;
                        },
                      ),
                    ],
                    const SizedBox(height: 14),
                    if (!_isLoginMode)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(s.enableCloudSyncTitle),
                        subtitle: Text(s.enableCloudSyncSubtitle),
                        value: _enableRemoteSync,
                        onChanged: (v) =>
                            setState(() => _enableRemoteSync = v),
                      ),
                    if (_isLoginMode || _enableRemoteSync) ...[
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _serverCtrl,
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: InputDecoration(
                          labelText: s.syncServerUrlLabel,
                          hintText: 'https://sync.example.com',
                          prefixIcon: const Icon(Icons.dns_outlined),
                          border: const OutlineInputBorder(),
                        ),
                        validator: (v) {
                          if ((_isLoginMode || _enableRemoteSync) &&
                              (v ?? '').trim().isEmpty) {
                            return s.syncServerUrlRequired;
                          }
                          return null;
                        },
                      ),
                    ],
                    if (ctrl.biometricHardwareAvailable)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(s.bindBiometricsTitle),
                        subtitle: Text(s.bindBiometricsSubtitle),
                        value: _enableBiometrics,
                        onChanged: (v) =>
                            setState(() => _enableBiometrics = v),
                      ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: ctrl.isBusy ? null : () => _submit(s),
                      icon: ctrl.isBusy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.arrow_forward),
                      label: Text(_isLoginMode
                          ? s.loginAndSyncButton
                          : s.createVaultButton),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
