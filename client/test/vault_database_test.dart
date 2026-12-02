import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:vault_pass/core/security/hardware_keystore.dart';
import 'package:vault_pass/data/local/vault_database.dart';
import 'package:vault_pass/state/vault_controller.dart';

class _NoopHardwareKeystore implements HardwareKeystore {
  @override
  Future<void> clearBiometricKey() async {}

  @override
  Future<bool> isBiometricAvailable() async => false;

  @override
  Future<Uint8List> unlockVaultKeyWithBiometrics({
    required String wrappedKeyB64,
    required String nonceB64,
  }) =>
      throw UnimplementedError();

  @override
  Future<BiometricWrappedKey> wrapVaultKeyWithBiometrics(Uint8List vaultKey) =>
      throw UnimplementedError();
}

void main() {
  test('SQLite database file stores zero plaintext secrets on disk', () async {
    final tempDir = await Directory.systemTemp.createTemp('vaultpass_db_test_');
    addTearDown(() async => tempDir.delete(recursive: true));

    final dbPath = p.join(tempDir.path, 'vault.db');
    final db = await VaultDatabase.open(dbPath: dbPath);

    final ctrl = VaultController(
      database: db,
      hardwareKeystore: _NoopHardwareKeystore(),
      kdfMemoryKb: 1024,
      kdfIterations: 1,
    );
    await ctrl.initialize();

    const masterPwd = 'TopSecretMasterPwd!2026';
    await ctrl.createVault(
      email: 'alice@example.com',
      masterPassword: masterPwd,
    );

    const secretName = 'UltraSecretBankPortal';
    const secretUrl = 'https://privatebank.example.org';
    const secretUser = 'alice_private_account';
    const secretPass = 'P@ssw0rd!987654321';
    const secretNote = 'SensitiveRecoveryCodeXYZ';

    await ctrl.addEntry(
      name: secretName,
      url: secretUrl,
      username: secretUser,
      password: secretPass,
      notes: secretNote,
    );

    ctrl.lock();
    await db.close();

    // Read raw SQLite binary file on disk and assert zero plaintext secrets exist
    final rawBytes = await File(dbPath).readAsBytes();
    final rawText = String.fromCharCodes(rawBytes);
    expect(rawText.contains(masterPwd), isFalse);
    expect(rawText.contains(secretName), isFalse);
    expect(rawText.contains(secretUrl), isFalse);
    expect(rawText.contains(secretUser), isFalse);
    expect(rawText.contains(secretPass), isFalse);
    expect(rawText.contains(secretNote), isFalse);

    ctrl.dispose();
  });
}
