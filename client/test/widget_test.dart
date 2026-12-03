import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_pass/core/crypto/kdf_service.dart';
import 'package:vault_pass/core/l10n/app_strings.dart';
import 'package:vault_pass/core/security/hardware_keystore.dart';
import 'package:vault_pass/core/security/secure_clipboard.dart';
import 'package:vault_pass/data/local/vault_database.dart';
import 'package:vault_pass/main.dart';
import 'package:vault_pass/state/settings_controller.dart';
import 'package:vault_pass/state/vault_controller.dart';

class FastInProcessKdfService extends KdfService {
  const FastInProcessKdfService() : super(useIsolate: false);

  @override
  Future<DerivedMasterKeys> deriveMasterKeys({
    required String masterPassword,
    required KdfParams params,
  }) async {
    final hash = await Sha256().hash([
      ...utf8.encode(masterPassword),
      ...params.salt,
    ]);
    final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
    final master = SecretKey(hash.bytes);
    final kek = await hkdf.deriveKey(
      secretKey: master,
      nonce: const [],
      info: utf8.encode('vaultpass-kek-v1'),
    );
    final auth = await hkdf.deriveKey(
      secretKey: master,
      nonce: const [],
      info: utf8.encode('vaultpass-auth-v1'),
    );
    return DerivedMasterKeys(
      kekBytes: Uint8List.fromList(await kek.extractBytes()),
      authKeyBase64: base64Encode(await auth.extractBytes()),
    );
  }
}

class FakeHardwareKeystore implements HardwareKeystore {
  bool available = true;
  bool shouldSucceed = true;
  bool throwInvalidated = false;
  Uint8List? _storedHwSecret;

  @override
  Future<bool> isBiometricAvailable() async => available;

  @override
  Future<BiometricWrappedKey> wrapVaultKeyWithBiometrics(
    Uint8List vaultKey,
  ) async {
    _storedHwSecret = Uint8List.fromList(vaultKey);
    final wrapped = Uint8List.fromList(vaultKey.map((b) => b ^ 0xA5).toList());
    return BiometricWrappedKey(
      wrappedKeyB64: base64Encode(wrapped),
      nonceB64: base64Encode(utf8.encode('fake-hw-nonce')),
    );
  }

  @override
  Future<Uint8List> unlockVaultKeyWithBiometrics({
    required String wrappedKeyB64,
    required String nonceB64,
  }) async {
    if (throwInvalidated) {
      throw PlatformException(
        code: 'KEY_INVALIDATED',
        message: 'Biometric enrollment changed',
      );
    }
    if (!shouldSucceed || _storedHwSecret == null) {
      throw PlatformException(
        code: 'BIOMETRIC_ERROR',
        message: 'Fingerprint rejected',
      );
    }
    return Uint8List.fromList(_storedHwSecret!);
  }

  @override
  Future<void> clearBiometricKey() async {
    _storedHwSecret = null;
  }
}

class MemoryClipboardBackend implements ClipboardBackend {
  String? currentText;
  int clearCalls = 0;

  @override
  Future<void> clear() async {
    currentText = '';
    clearCalls++;
  }

  @override
  Future<void> copySensitive(String text, Duration ttl) async {
    currentText = text;
  }

  @override
  Future<String?> readPlainText() async => currentText;
}

void main() {
  testWidgets('First launch creates a local vault with no account fields', (
    tester,
  ) async {
    final db = InMemoryVaultStorage();
    final settings = SettingsController(enablePlatformCalls: false);
    final controller = VaultController(
      database: db,
      kdfService: const FastInProcessKdfService(),
      hardwareKeystore: FakeHardwareKeystore(),
    );
    addTearDown(db.close);
    addTearDown(settings.dispose);
    addTearDown(controller.dispose);
    await settings.setLanguage(AppLanguage.zhHans);
    await controller.initialize();

    await tester.pumpWidget(
      KeyPassApp(controller: controller, settings: settings),
    );
    final strings = settings.strings();
    final fields = find.byType(TextFormField);
    final create = find.text(strings.createVaultButton);
    expect(fields, findsNWidgets(2));
    expect(find.text(strings.setMasterPasswordLabel), findsOneWidget);
    expect(find.text(strings.emailLabel), findsNothing);
    expect(find.text(strings.syncServerUrlLabel), findsNothing);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isFalse,
    );

    const password = 'OfflineVault!2026';
    await tester.enterText(fields.at(0), password);
    await tester.enterText(fields.at(1), 'wrong confirmation');
    await tester.ensureVisible(create);
    await tester.tap(create);
    await tester.pumpAndSettle();
    expect(find.text(strings.passwordMismatch), findsOneWidget);
    expect(await db.getMeta(), isNull);

    await tester.enterText(fields.at(1), password);
    await tester.ensureVisible(find.byType(SwitchListTile));
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    await tester.ensureVisible(create);
    await tester.tap(create);
    await tester.pumpAndSettle();

    final meta = (await db.getMeta())!;
    expect(meta.email, isEmpty);
    expect(meta.serverUrl, isEmpty);
    expect(meta.authToken, isNull);
    expect(meta.biometricEnabled, isTrue);
    expect(controller.authState, VaultAuthState.unlocked);
  });

  testWidgets(
    'Server recovery and registration stay behind the secondary link',
    (tester) async {
      final db = InMemoryVaultStorage();
      final settings = SettingsController(enablePlatformCalls: false);
      final controller = VaultController(
        database: db,
        kdfService: const FastInProcessKdfService(),
        hardwareKeystore: FakeHardwareKeystore()..available = false,
      );
      addTearDown(db.close);
      addTearDown(settings.dispose);
      addTearDown(controller.dispose);
      await settings.setLanguage(AppLanguage.en);
      await controller.initialize();

      await tester.pumpWidget(
        KeyPassApp(controller: controller, settings: settings),
      );
      final strings = settings.strings();
      expect(find.byType(SwitchListTile), findsNothing);
      expect(find.text(strings.registerSyncAccount), findsNothing);

      await tester.tap(find.text(strings.restoreFromServer));
      await tester.pumpAndSettle();
      expect(find.text(strings.emailLabel), findsOneWidget);
      expect(find.text(strings.syncServerUrlLabel), findsOneWidget);
      expect(find.text(strings.confirmMasterPasswordLabel), findsNothing);

      final restore = find.text(strings.loginAndSyncButton);
      await tester.ensureVisible(restore);
      await tester.tap(restore);
      await tester.pumpAndSettle();
      expect(find.text(strings.syncServerUrlRequired), findsOneWidget);
      expect(find.text(strings.emailInvalid), findsOneWidget);
      expect(controller.authState, VaultAuthState.uninitialized);

      final register = find.text(strings.registerSyncAccount);
      await tester.ensureVisible(register);
      await tester.tap(register);
      await tester.pumpAndSettle();
      expect(find.text(strings.confirmMasterPasswordLabel), findsOneWidget);
      expect(find.text(strings.createVaultButton), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text(strings.setMasterPasswordLabel), findsOneWidget);
      expect(find.text(strings.emailLabel), findsNothing);
      expect(find.text(strings.syncServerUrlLabel), findsNothing);
    },
  );

  testWidgets(
    'Lock gate, biometric unlock, fuzzy search Next, auto-hide password, timed clipboard clear, and Settings language switch',
    (WidgetTester tester) async {
      final db = InMemoryVaultStorage();
      final fakeKeystore = FakeHardwareKeystore();
      final memClipboard = MemoryClipboardBackend();
      final settings = SettingsController(enablePlatformCalls: false);
      await settings.setLanguage(AppLanguage.zhHans);

      final controller = VaultController(
        database: db,
        kdfService: const FastInProcessKdfService(),
        hardwareKeystore: fakeKeystore,
        clipboardHelper: SecureClipboardHelper(backend: memClipboard),
        kdfMemoryKb: 1024,
        kdfIterations: 1,
      );
      await controller.initialize();

      await controller.createVault(
        email: 'alice@example.com',
        masterPassword: 'MasterPassword!2026',
        enableBiometrics: true,
      );

      await controller.addEntry(
        name: 'GitHub',
        url: 'https://github.com',
        username: 'alice_gh',
        password: 'GH_Secret_Password_1!',
        notes: 'Work account',
      );
      await controller.addEntry(
        name: 'GitLab',
        url: 'https://gitlab.example.com',
        username: 'alice_gl',
        password: 'GL_Secret_Password_2!',
        notes: 'Internal git',
      );
      await controller.addEntry(
        name: 'Steam',
        url: 'https://store.steampowered.com',
        username: 'alice_steam',
        password: 'Steam_Password_3!',
        notes: '',
      );

      controller.lock();

      await tester.pumpWidget(
        KeyPassApp(
          controller: controller,
          settings: settings,
          entryAutoHideDurationOverride: const Duration(seconds: 2),
          autoPromptBiometrics: false,
        ),
      );
      await tester.pumpAndSettle();

      // 1. Locked state displays keypass brand and hides all entries
      expect(find.text('keypass'), findsOneWidget);
      expect(find.text('密码库已锁定'), findsOneWidget);
      expect(find.text('GitHub'), findsNothing);
      expect(find.text('GH_Secret_Password_1!'), findsNothing);

      // 2. Failed biometric attempt keeps vault locked
      fakeKeystore.shouldSucceed = false;
      await tester.tap(find.text('使用指纹 / 人脸识别解锁'));
      await tester.pumpAndSettle();
      expect(find.text('密码库已锁定'), findsOneWidget);
      expect(find.text('GitHub'), findsNothing);

      // 3. Valid biometric unlock reveals vault entries
      fakeKeystore.shouldSucceed = true;
      await tester.tap(find.text('使用指纹 / 人脸识别解锁'));
      await tester.pumpAndSettle();
      expect(find.text('keypass'), findsOneWidget);
      expect(find.text('GitHub'), findsOneWidget);
      expect(find.text('GitLab'), findsOneWidget);
      expect(find.text('Steam'), findsOneWidget);
      expect(find.text('GH_Secret_Password_1!'), findsNothing);

      // 4. Search "git" and click "下一个" to cycle matches
      await tester.enterText(
        find.byKey(const Key('vault_search_field')),
        'git',
      );
      await tester.pumpAndSettle();
      expect(find.text('1 / 2'), findsOneWidget);

      await tester.tap(find.byKey(const Key('search_next_button')));
      await tester.pumpAndSettle();
      expect(find.text('2 / 2'), findsOneWidget);

      await tester.tap(find.byKey(const Key('search_next_button')));
      await tester.pumpAndSettle();
      expect(find.text('1 / 2'), findsOneWidget);

      // 5. Reveal password -> shows plaintext -> auto-hides after 2 seconds
      await tester.tap(find.byIcon(Icons.visibility_outlined).first);
      await tester.pump();
      expect(find.text('Steam_Password_3!'), findsOneWidget);

      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Steam_Password_3!'), findsNothing);

      // 6. Copy password -> sets clipboard and auto-clears after 30s
      await tester.tap(find.text('复制密码').first);
      await tester.pump();
      expect(memClipboard.currentText, equals('Steam_Password_3!'));

      await tester.pump(const Duration(seconds: 31));
      expect(memClipboard.currentText, equals(''));
      expect(memClipboard.clearCalls, equals(1));

      // 7. Open Settings and switch language to English, then Japanese, then back to Simplified Chinese
      await tester.tap(find.byKey(const Key('open_settings_button')));
      await tester.pumpAndSettle();
      expect(find.text('设置'), findsOneWidget);
      expect(find.text('安全与锁定'), findsOneWidget);

      await tester.tap(find.byKey(const Key('settings_language_tile')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Security & Locking'), findsOneWidget);

      await tester.tap(find.byKey(const Key('settings_language_tile')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('日本語'));
      await tester.pumpAndSettle();
      expect(find.text('設定'), findsOneWidget);

      // Switch back to Simplified Chinese and return home
      await tester.tap(find.byKey(const Key('settings_language_tile')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('简体中文'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();

      // 8. Lock again -> clears memory & removes entries from UI
      await tester.tap(find.byIcon(Icons.lock_outline));
      await tester.pumpAndSettle();
      expect(find.text('密码库已锁定'), findsOneWidget);
      expect(find.text('Steam'), findsNothing);

      // 9. Wrong master password 3 times triggers brute-force lockout
      await tester.tap(find.text('改用主密码解锁'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        await tester.enterText(find.byType(TextField).first, 'WrongPassword');
        await tester.tap(find.text('使用主密码解锁'));
        await tester.pumpAndSettle();
      }
      expect(find.textContaining('防爆破冷却中'), findsOneWidget);

      controller.dispose();
      settings.dispose();
      await db.close();
    },
  );
}
