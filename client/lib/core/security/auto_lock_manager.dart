import 'dart:async';

import 'package:flutter/widgets.dart';

class AutoLockManager with WidgetsBindingObserver {
  Duration _inactivityTimeout;
  bool _lockOnBackground;
  final VoidCallback onLockTriggered;

  Timer? _inactivityTimer;
  bool _isAttached = false;
  bool _isActiveSession = false;

  AutoLockManager({
    this._inactivityTimeout = const Duration(minutes: 2),
    this._lockOnBackground = true,
    required this.onLockTriggered,
  });

  Duration get inactivityTimeout => _inactivityTimeout;
  bool get lockOnBackground => _lockOnBackground;

  void updateConfig({
    Duration? inactivityTimeout,
    bool? lockOnBackground,
  }) {
    if (inactivityTimeout != null) {
      _inactivityTimeout = inactivityTimeout;
    }
    if (lockOnBackground != null) {
      _lockOnBackground = lockOnBackground;
    }
    if (_isActiveSession) {
      recordInteraction();
    }
  }

  void attach() {
    if (_isAttached) return;
    try {
      WidgetsBinding.instance.addObserver(this);
      _isAttached = true;
    } catch (_) {
      // Headless unit test without WidgetsBinding
    }
  }

  void startSession() {
    _isActiveSession = true;
    recordInteraction();
  }

  void stopSession() {
    _isActiveSession = false;
    _inactivityTimer?.cancel();
  }

  void recordInteraction() {
    if (!_isActiveSession) return;
    _inactivityTimer?.cancel();
    _inactivityTimer = Timer(_inactivityTimeout, () {
      if (_isActiveSession) {
        onLockTriggered();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_isActiveSession || !_lockOnBackground) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      onLockTriggered();
    }
  }

  void dispose() {
    _inactivityTimer?.cancel();
    if (_isAttached) {
      try {
        WidgetsBinding.instance.removeObserver(this);
      } catch (_) {}
      _isAttached = false;
    }
  }
}
