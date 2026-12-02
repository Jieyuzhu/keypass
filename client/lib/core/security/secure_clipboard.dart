import 'dart:async';

import 'package:flutter/services.dart';

abstract class ClipboardBackend {
  Future<void> copySensitive(String text, Duration ttl);
  Future<String?> readPlainText();
  Future<void> clear();
}

class PlatformClipboardBackend implements ClipboardBackend {
  static const MethodChannel _channel = MethodChannel('com.vaultpass/security');

  @override
  Future<void> copySensitive(String text, Duration ttl) async {
    try {
      await _channel.invokeMethod<void>('copySensitive', {
        'text': text,
        'ttlSeconds': ttl.inSeconds,
      });
      return;
    } on MissingPluginException {
      await Clipboard.setData(ClipboardData(text: text));
    } on PlatformException {
      await Clipboard.setData(ClipboardData(text: text));
    }
  }

  @override
  Future<String?> readPlainText() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    return data?.text;
  }

  @override
  Future<void> clear() async {
    try {
      await _channel.invokeMethod<void>('clearClipboard');
      return;
    } on MissingPluginException {
      await Clipboard.setData(const ClipboardData(text: ''));
    } on PlatformException {
      await Clipboard.setData(const ClipboardData(text: ''));
    }
  }
}

class SecureClipboardHelper {
  final ClipboardBackend _backend;
  Timer? _clearTimer;
  String? _lastCopiedSecret;

  SecureClipboardHelper({ClipboardBackend? backend})
      : _backend = backend ?? PlatformClipboardBackend();

  Future<void> copySecret(
    String secret, {
    Duration ttl = const Duration(seconds: 30),
    void Function()? onCleared,
  }) async {
    _clearTimer?.cancel();
    _lastCopiedSecret = secret;
    await _backend.copySensitive(secret, ttl);

    _clearTimer = Timer(ttl, () async {
      await clearIfUnchanged();
      onCleared?.call();
    });
  }

  Future<void> clearIfUnchanged() async {
    final expected = _lastCopiedSecret;
    if (expected == null) return;
    final current = await _backend.readPlainText();
    if (current == expected) {
      await _backend.clear();
    }
    _lastCopiedSecret = null;
  }

  void dispose() {
    _clearTimer?.cancel();
    _lastCopiedSecret = null;
  }
}
