import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:vault_pass/data/local/vault_database.dart';
import 'package:vault_pass/data/models/vault_entry.dart';
import 'package:vault_pass/data/sync/sync_client.dart';
import 'package:vault_pass/state/vault_controller.dart';

import 'widget_test.dart';

class _PauseFirstPush extends SyncClient {
  final started = Completer<void>();
  final resume = Completer<void>();

  @override
  Future<SyncPushResult> push({
    required String serverUrl,
    required String token,
    required List<EncryptedVaultEntry> entries,
  }) async {
    if (!started.isCompleted) {
      started.complete();
      await resume.future;
    }
    return super.push(serverUrl: serverUrl, token: token, entries: entries);
  }
}

Future<int> _pickUnusedPort() async {
  final srv = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = srv.port;
  await srv.close();
  return port;
}

void main() {
  test(
    'End-to-end cross-device zero-knowledge sync with real Go server',
    () async {
      final serverBin = File('../server/bin/vaultpass-server');
      expect(
        serverBin.existsSync(),
        isTrue,
        reason: 'Expected compiled Go server binary at ../server/bin/vaultpass-server',
      );

      final tempDir =
          await Directory.systemTemp.createTemp('vaultpass_e2e_sync_');
      addTearDown(() async => tempDir.delete(recursive: true));

      final port = await _pickUnusedPort();
      final serverDbPath = p.join(tempDir.path, 'server.db');
      final serverProc = await Process.start(
        serverBin.path,
        const [],
        environment: {
          'VAULTPASS_ADDR': '127.0.0.1:$port',
          'VAULTPASS_DB_PATH': serverDbPath,
          'VAULTPASS_JWT_SECRET': 'e2e-integration-secret-key-32bytes!',
        },
      );
      addTearDown(() {
        serverProc.kill(ProcessSignal.sigterm);
      });

      final serverUrl = 'http://127.0.0.1:$port';
      // Wait for health endpoint
      final client = HttpClient();
      var ready = false;
      for (var i = 0; i < 30; i++) {
        try {
          final req = await client.getUrl(Uri.parse('$serverUrl/health'));
          final resp = await req.close();
          if (resp.statusCode == 200) {
            ready = true;
            break;
          }
        } catch (_) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      }
      client.close(force: true);
      expect(ready, isTrue, reason: 'Go sync server failed to become healthy');

      // Device A setup
      final dbA = await VaultDatabase.open(
        dbPath: p.join(tempDir.path, 'device_a.db'),
      );
      final deviceA = VaultController(
        database: dbA,
        hardwareKeystore: FakeHardwareKeystore(),
        kdfMemoryKb: 1024,
        kdfIterations: 1,
      );
      await deviceA.initialize();

      const email = 'crossdevice@example.com';
      const masterPwd = 'CrossDeviceMaster!2026';

      await deviceA.createVault(
        email: email,
        masterPassword: masterPwd,
        serverUrl: serverUrl,
      );

      await deviceA.addEntry(
        name: 'Cloudflare',
        url: 'https://dash.cloudflare.com',
        username: 'ops@example.com',
        password: 'CF_Strong_Password!1',
        notes: 'DNS admin',
      );
      await deviceA.addEntry(
        name: 'Notion',
        url: 'https://www.notion.so',
        username: 'notes@example.com',
        password: 'Notion_Password!2',
        notes: 'Personal wiki',
      );
      await deviceA.syncNow();

      // Verify server SQLite database file contains ZERO plaintext secrets
      final serverBytes = await File(serverDbPath).readAsBytes();
      final serverRaw = String.fromCharCodes(serverBytes);
      expect(serverRaw.contains(masterPwd), isFalse);
      expect(serverRaw.contains('Cloudflare'), isFalse);
      expect(serverRaw.contains('CF_Strong_Password!1'), isFalse);
      expect(serverRaw.contains('Notion_Password!2'), isFalse);

      // Device B logs in with master password and pulls encrypted entries
      final dbB = await VaultDatabase.open(
        dbPath: p.join(tempDir.path, 'device_b.db'),
      );
      final deviceBSync = _PauseFirstPush();
      final deviceB = VaultController(
        database: dbB,
        hardwareKeystore: FakeHardwareKeystore(),
        syncClient: deviceBSync,
        kdfMemoryKb: 1024,
        kdfIterations: 1,
      );
      await deviceB.initialize();
      await deviceB.loginExistingAccount(
        email: email,
        masterPassword: masterPwd,
        serverUrl: serverUrl,
      );

      expect(deviceB.entries.length, equals(2));
      final cfOnB = deviceB.entries.firstWhere((e) => e.name == 'Cloudflare');
      expect(cfOnB.password, equals('CF_Strong_Password!1'));

      // Delete Notion after the first push has taken its snapshot.
      await deviceB.updateEntry(
        existing: cfOnB,
        name: 'Cloudflare',
        url: 'https://dash.cloudflare.com',
        username: 'ops@example.com',
        password: 'CF_Rotated_Password!99',
        notes: 'Rotated on Device B',
      );
      await deviceBSync.started.future;
      late Future<void> finishedSync;
      try {
        final notionOnB = deviceB.entries.firstWhere((e) => e.name == 'Notion');
        await deviceB.deleteEntry(notionOnB);
        var completed = false;
        finishedSync = deviceB.syncNow().then((_) {
          completed = true;
        });
        await Future<void>.delayed(Duration.zero);
        expect(completed, isFalse);
      } finally {
        deviceBSync.resume.complete();
      }
      await finishedSync;

      // Device A syncs and sees updated password + tombstone deletion
      await deviceA.syncNow();
      expect(deviceA.entries.length, equals(1));
      expect(deviceA.entries.first.name, equals('Cloudflare'));
      expect(deviceA.entries.first.password, equals('CF_Rotated_Password!99'));
      expect(deviceA.entries.first.notes, equals('Rotated on Device B'));

      // Device A permanently deletes cloud account and wipes local vault
      await deviceA.deleteCloudAccountAndReset(masterPwd);
      expect(deviceA.authState, equals(VaultAuthState.uninitialized));
      expect(deviceA.entries, isEmpty);

      // Device B can no longer pull after account deletion
      await expectLater(
        () => deviceB.loginExistingAccount(
          email: email,
          masterPassword: masterPwd,
          serverUrl: serverUrl,
        ),
        throwsA(anything),
      );

      deviceA.dispose();
      deviceB.dispose();
      await dbA.close();
      await dbB.close();
    },
  );
}
