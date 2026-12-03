import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../state/settings_controller.dart';
import '../../state/vault_controller.dart';

class SettingsScreen extends StatelessWidget {
  final VaultController vaultController;
  final SettingsController settingsController;

  const SettingsScreen({
    super.key,
    required this.vaultController,
    required this.settingsController,
  });

  String _themeLabel(ThemeMode mode, AppStrings s) {
    return switch (mode) {
      ThemeMode.light => s.themeLight,
      ThemeMode.dark => s.themeDark,
      ThemeMode.system => s.themeSystem,
    };
  }

  Future<void> _pickLanguage(BuildContext context, AppStrings s) async {
    final selected = await showDialog<AppLanguage>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(s.language),
        children: [
          for (final lang in AppLanguage.values)
            SimpleDialogOption(
              onPressed: () => Navigator.of(ctx).pop(lang),
              child: Row(
                children: [
                  Icon(
                    settingsController.language == lang
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    size: 20,
                    color: settingsController.language == lang
                        ? Theme.of(ctx).colorScheme.primary
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Text(lang.nativeLabel),
                ],
              ),
            ),
        ],
      ),
    );
    if (selected != null) {
      await settingsController.setLanguage(selected);
    }
  }

  Future<void> _pickTheme(BuildContext context, AppStrings s) async {
    final selected = await showDialog<ThemeMode>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(s.themeTitle),
        children: [
          for (final mode in ThemeMode.values)
            SimpleDialogOption(
              onPressed: () => Navigator.of(ctx).pop(mode),
              child: Row(
                children: [
                  Icon(
                    settingsController.themeMode == mode
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    size: 20,
                    color: settingsController.themeMode == mode
                        ? Theme.of(ctx).colorScheme.primary
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Text(_themeLabel(mode, s)),
                ],
              ),
            ),
        ],
      ),
    );
    if (selected != null) {
      await settingsController.setThemeMode(selected);
    }
  }

  Future<void> _pickSeconds({
    required BuildContext context,
    required String title,
    required List<int> options,
    required int current,
    required AppStrings s,
    required Future<void> Function(int) onSelected,
  }) async {
    final chosen = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(title),
        children: [
          for (final sec in options)
            SimpleDialogOption(
              onPressed: () => Navigator.of(ctx).pop(sec),
              child: Row(
                children: [
                  Icon(
                    current == sec
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    size: 20,
                    color: current == sec
                        ? Theme.of(ctx).colorScheme.primary
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Text(s.secondsLabel(sec)),
                ],
              ),
            ),
        ],
      ),
    );
    if (chosen != null) {
      await onSelected(chosen);
    }
  }

  Future<void> _editServerUrl(BuildContext context, AppStrings s) async {
    final ctrl = TextEditingController(
      text: vaultController.meta?.serverUrl ?? '',
    );
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.configureServerTitle),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.url,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: s.syncServerUrlLabel,
            hintText: 'https://sync.example.com',
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: Text(s.save),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (updated != null) {
      await vaultController.updateServerUrl(updated);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(s.serverSavedMessage)),
        );
      }
    }
  }

  Future<void> _confirmResetVault(BuildContext context, AppStrings s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.resetVaultTitle),
        content: Text(s.resetVaultDialogBody),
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
            child: Text(s.confirm),
          ),
        ],
      ),
    );
    if (ok == true) {
      await vaultController.resetLocalVault();
      if (context.mounted) {
        Navigator.of(context).pop();
      }
    }
  }

  Future<void> _confirmDeleteCloudAccount(
    BuildContext context,
    AppStrings s,
  ) async {
    var enteredPassword = '';
    final password = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.deleteCloudAccountTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.deleteCloudAccountConfirm),
            const SizedBox(height: 12),
            TextField(
              onChanged: (value) => enteredPassword = value,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              enableIMEPersonalizedLearning: false,
              decoration: InputDecoration(
                labelText: s.masterPasswordShort,
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(s.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(enteredPassword),
            child: Text(s.confirm),
          ),
        ],
      ),
    );
    if (password != null && password.isNotEmpty) {
      try {
        await vaultController.deleteCloudAccountAndReset(password);
        if (context.mounted) {
          Navigator.of(context).pop();
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(s.operationFailed(e))),
          );
        }
      }
    }
  }

  Future<void> _showPrivacyPolicy(BuildContext context, AppStrings s) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.privacyPolicyTitle),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.privacyPolicySummary),
              const SizedBox(height: 12),
              SelectableText(
                s.privacyPolicyUrl,
                style: TextStyle(
                  color: Theme.of(ctx).colorScheme.primary,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await vaultController.copySecret(s.privacyPolicyUrl);
              if (ctx.mounted) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(content: Text(s.privacyUrlCopied)),
                );
              }
            },
            child: Text(s.copyPrivacyUrl),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(s.confirm),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([settingsController, vaultController]),
      builder: (context, _) {
        final s = settingsController.strings();
        final scheme = Theme.of(context).colorScheme;
        final meta = vaultController.meta;

        return Scaffold(
          appBar: AppBar(
            title: Text(s.settings),
          ),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              _SectionHeader(title: s.sectionGeneral),
              ListTile(
                key: const Key('settings_language_tile'),
                leading: const Icon(Icons.language),
                title: Text(s.language),
                subtitle: Text(settingsController.language.nativeLabel),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _pickLanguage(context, s),
              ),
              ListTile(
                key: const Key('settings_theme_tile'),
                leading: const Icon(Icons.palette_outlined),
                title: Text(s.themeTitle),
                subtitle: Text(_themeLabel(settingsController.themeMode, s)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _pickTheme(context, s),
              ),
              const Divider(),
              _SectionHeader(title: s.sectionSecurity),
              SwitchListTile(
                secondary: const Icon(Icons.fingerprint),
                title: Text(s.biometricSettingTitle),
                subtitle: Text(
                  vaultController.biometricHardwareAvailable
                      ? s.bindBiometricsSubtitle
                      : s.biometricHardwareUnavailable,
                ),
                value: meta?.biometricEnabled ?? false,
                onChanged: vaultController.biometricHardwareAvailable
                    ? (v) => vaultController.setBiometricEnabled(v)
                    : null,
              ),
              SwitchListTile(
                secondary: const Icon(Icons.phonelink_lock_outlined),
                title: Text(s.lockOnBackgroundTitle),
                subtitle: Text(s.lockOnBackgroundSubtitle),
                value: settingsController.lockOnBackground,
                onChanged: (v) async {
                  await settingsController.setLockOnBackground(v);
                  vaultController.autoLockManager.updateConfig(
                    lockOnBackground: v,
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.timer_outlined),
                title: Text(s.autoLockTimeoutTitle),
                subtitle: Text(
                  s.secondsLabel(settingsController.autoLockSeconds),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _pickSeconds(
                  context: context,
                  title: s.autoLockTimeoutTitle,
                  options: const [30, 60, 120, 300, 600],
                  current: settingsController.autoLockSeconds,
                  s: s,
                  onSelected: (sec) async {
                    await settingsController.setAutoLockSeconds(sec);
                    vaultController.autoLockManager.updateConfig(
                      inactivityTimeout: Duration(seconds: sec),
                    );
                  },
                ),
              ),
              ListTile(
                leading: const Icon(Icons.visibility_off_outlined),
                title: Text(s.autoHidePasswordTitle),
                subtitle: Text(
                  s.secondsLabel(settingsController.passwordAutoHideSeconds),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _pickSeconds(
                  context: context,
                  title: s.autoHidePasswordTitle,
                  options: const [5, 10, 15, 30],
                  current: settingsController.passwordAutoHideSeconds,
                  s: s,
                  onSelected: settingsController.setPasswordAutoHideSeconds,
                ),
              ),
              ListTile(
                leading: const Icon(Icons.content_paste_off_outlined),
                title: Text(s.clipboardClearTitle),
                subtitle: Text(
                  s.secondsLabel(settingsController.clipboardClearSeconds),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _pickSeconds(
                  context: context,
                  title: s.clipboardClearTitle,
                  options: const [10, 30, 60, 120],
                  current: settingsController.clipboardClearSeconds,
                  s: s,
                  onSelected: settingsController.setClipboardClearSeconds,
                ),
              ),
              SwitchListTile(
                secondary: const Icon(Icons.screenshot_monitor_outlined),
                title: Text(s.screenProtectionTitle),
                subtitle: Text(s.screenProtectionSubtitle),
                value: settingsController.screenProtectionEnabled,
                onChanged: settingsController.setScreenProtectionEnabled,
              ),
              const Divider(),
              _SectionHeader(title: s.sectionGenerator),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.generatorLengthTitle(
                        settingsController.generatedPasswordLength,
                      ),
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    Slider(
                      value: settingsController.generatedPasswordLength
                          .toDouble(),
                      min: 8,
                      max: 32,
                      divisions: 24,
                      label: '${settingsController.generatedPasswordLength}',
                      onChanged: (v) => settingsController
                          .setGeneratedPasswordLength(v.round()),
                    ),
                  ],
                ),
              ),
              SwitchListTile(
                secondary: const Icon(Icons.tag),
                title: Text(s.generatorSymbolsTitle),
                value: settingsController.generatorIncludeSymbols,
                onChanged: settingsController.setGeneratorIncludeSymbols,
              ),
              SwitchListTile(
                secondary: const Icon(Icons.filter_alt_outlined),
                title: Text(s.generatorAmbiguousTitle),
                value: settingsController.generatorExcludeAmbiguous,
                onChanged: settingsController.setGeneratorExcludeAmbiguous,
              ),
              const Divider(),
              _SectionHeader(title: s.sectionSyncData),
              if (meta != null && meta.email.isNotEmpty) ...[
                ListTile(
                  leading: const Icon(Icons.account_circle_outlined),
                  title: Text(s.currentAccountTitle),
                  subtitle: Text(meta.email),
                ),
                ListTile(
                  leading: const Icon(Icons.cloud_sync_outlined),
                  title: Text(s.configureServerTitle),
                  subtitle: Text(
                    meta.serverUrl.isNotEmpty
                        ? meta.serverUrl
                        : s.offlineModeLabel,
                  ),
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () => _editServerUrl(context, s),
                ),
              ],
              if (vaultController.isRemoteSyncConfigured)
                ListTile(
                  key: const Key('settings_delete_cloud_account_tile'),
                  leading: Icon(Icons.person_off_outlined, color: scheme.error),
                  title: Text(
                    s.deleteCloudAccountTitle,
                    style: TextStyle(color: scheme.error),
                  ),
                  subtitle: Text(s.deleteCloudAccountSubtitle),
                  onTap: () => _confirmDeleteCloudAccount(context, s),
                ),
              ListTile(
                leading: Icon(Icons.delete_forever_outlined, color: scheme.error),
                title: Text(
                  s.resetVaultTitle,
                  style: TextStyle(color: scheme.error),
                ),
                subtitle: Text(s.resetVaultSubtitle),
                onTap: () => _confirmResetVault(context, s),
              ),
              const Divider(),
              _SectionHeader(title: s.sectionAbout),
              ListTile(
                key: const Key('settings_privacy_policy_tile'),
                leading: const Icon(Icons.privacy_tip_outlined),
                title: Text(s.privacyPolicyTitle),
                subtitle: Text(s.privacyPolicyUrl),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showPrivacyPolicy(context, s),
              ),
              ListTile(
                leading: const Icon(Icons.verified_user_outlined),
                title: Text(s.versionTitle),
                subtitle: Text(s.versionSubtitle),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;

  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}
