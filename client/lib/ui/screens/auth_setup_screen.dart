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

enum _SetupMode { local, restore, register }

class _AuthSetupScreenState extends State<AuthSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  final _serverCtrl = TextEditingController();

  _SetupMode _mode = _SetupMode.local;
  bool _enableBiometrics = false;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    _serverCtrl.dispose();
    super.dispose();
  }

  void _changeMode(_SetupMode mode) {
    _formKey.currentState?.reset();
    _passwordCtrl.clear();
    _confirmCtrl.clear();
    if (mode == _SetupMode.local) {
      _emailCtrl.clear();
      _serverCtrl.clear();
    }
    setState(() {
      _mode = mode;
      _obscurePassword = true;
    });
  }

  Future<void> _submit(AppStrings s) async {
    final ctrl = widget.controller;
    if (ctrl.isBusy || !(_formKey.currentState?.validate() ?? false)) return;

    final enableBiometrics =
        _enableBiometrics && ctrl.biometricHardwareAvailable;
    try {
      switch (_mode) {
        case _SetupMode.local:
          await ctrl.createVault(
            masterPassword: _passwordCtrl.text,
            enableBiometrics: enableBiometrics,
          );
        case _SetupMode.restore:
          await ctrl.loginExistingAccount(
            email: _emailCtrl.text,
            masterPassword: _passwordCtrl.text,
            serverUrl: _serverCtrl.text,
            enableBiometrics: enableBiometrics,
          );
        case _SetupMode.register:
          await ctrl.createVault(
            email: _emailCtrl.text,
            masterPassword: _passwordCtrl.text,
            serverUrl: _serverCtrl.text,
            enableBiometrics: enableBiometrics,
          );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(s.operationFailed(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final s = widget.settings.strings();
    final scheme = Theme.of(context).colorScheme;

    final isLocal = _mode == _SetupMode.local;
    final isRestoring = _mode == _SetupMode.restore;
    final title = switch (_mode) {
      _SetupMode.local => s.setupTitle,
      _SetupMode.restore => s.restoreFromServer,
      _SetupMode.register => s.registerSyncAccount,
    };

    return PopScope(
      canPop: isLocal,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !isLocal && !ctrl.isBusy) {
          _changeMode(_SetupMode.local);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: isLocal
              ? null
              : BackButton(
                  onPressed: () {
                    if (!ctrl.isBusy) _changeMode(_SetupMode.local);
                  },
                ),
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
                        title,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      if (isLocal) ...[
                        const SizedBox(height: 6),
                        Text(
                          s.setupSubtitle,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                      const SizedBox(height: 24),
                      if (!isLocal) ...[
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
                            if ((v ?? '').trim().isEmpty) {
                              return s.syncServerUrlRequired;
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          autocorrect: false,
                          enableSuggestions: false,
                          decoration: InputDecoration(
                            labelText: s.emailLabel,
                            prefixIcon: const Icon(Icons.email_outlined),
                            border: const OutlineInputBorder(),
                          ),
                          validator: (v) {
                            if (!(v ?? '').trim().contains('@')) {
                              return s.emailInvalid;
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                      ],
                      TextFormField(
                        controller: _passwordCtrl,
                        obscureText: _obscurePassword,
                        autocorrect: false,
                        enableSuggestions: false,
                        enableIMEPersonalizedLearning: false,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: isLocal
                              ? s.setMasterPasswordLabel
                              : s.masterPasswordLabel,
                          prefixIcon: const Icon(Icons.lock_outline),
                          border: const OutlineInputBorder(),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                          ),
                        ),
                        validator: (v) {
                          if ((v ?? '').length < 8) {
                            return s.masterPasswordTooShort;
                          }
                          return null;
                        },
                      ),
                      if (!isRestoring) ...[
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
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.arrow_forward),
                        label: Text(
                          isRestoring
                              ? s.loginAndSyncButton
                              : s.createVaultButton,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: ctrl.isBusy
                            ? null
                            : () => _changeMode(
                                isRestoring
                                    ? _SetupMode.register
                                    : _SetupMode.restore,
                              ),
                        child: Text(
                          isRestoring
                              ? s.registerSyncAccount
                              : s.restoreFromServer,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
