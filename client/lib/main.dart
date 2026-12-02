import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import 'core/l10n/app_strings.dart';
import 'data/local/vault_database.dart';
import 'state/settings_controller.dart';
import 'state/vault_controller.dart';
import 'ui/screens/auth_setup_screen.dart';
import 'ui/screens/lock_screen.dart';
import 'ui/screens/vault_home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = SettingsController();
  await settings.load();

  final db = await VaultDatabase.open();
  final controller = VaultController(
    database: db,
    inactivityTimeout: settings.autoLockDuration,
    kdfMemoryKb: kIsWeb ? 16384 : 65536,
    kdfIterations: kIsWeb ? 2 : 3,
  );
  controller.autoLockManager.updateConfig(
    inactivityTimeout: settings.autoLockDuration,
    lockOnBackground: settings.lockOnBackground,
  );
  await controller.initialize();

  runApp(KeyPassApp(controller: controller, settings: settings));
}

class KeyPassApp extends StatelessWidget {
  final VaultController controller;
  final SettingsController settings;
  final Duration? entryAutoHideDurationOverride;
  final bool autoPromptBiometrics;

  const KeyPassApp({
    super.key,
    required this.controller,
    required this.settings,
    this.entryAutoHideDurationOverride,
    this.autoPromptBiometrics = true,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([controller, settings]),
      builder: (context, _) {
        return MaterialApp(
          title: AppStrings.appName,
          debugShowCheckedModeBanner: false,
          themeMode: settings.themeMode,
          theme: ThemeData(
            useMaterial3: true,
            colorSchemeSeed: const Color(0xFF0F766E),
            brightness: Brightness.light,
          ),
          darkTheme: ThemeData(
            useMaterial3: true,
            colorSchemeSeed: const Color(0xFF14B8A6),
            brightness: Brightness.dark,
          ),
          home: switch (controller.authState) {
            VaultAuthState.loading => const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              ),
            VaultAuthState.uninitialized => AuthSetupScreen(
                controller: controller,
                settings: settings,
              ),
            VaultAuthState.locked => LockScreen(
                controller: controller,
                settings: settings,
                autoPromptBiometrics: autoPromptBiometrics,
              ),
            VaultAuthState.unlocked => VaultHomeScreen(
                controller: controller,
                settings: settings,
                autoHideDurationOverride: entryAutoHideDurationOverride,
              ),
          },
        );
      },
    );
  }
}
