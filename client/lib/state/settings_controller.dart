import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/l10n/app_strings.dart';

class SettingsController extends ChangeNotifier {
  static const _channel = MethodChannel('com.vaultpass/security');

  static const _kLanguage = 'settings_language';
  static const _kThemeMode = 'settings_theme_mode';
  static const _kLockOnBackground = 'settings_lock_on_background';
  static const _kAutoLockSeconds = 'settings_auto_lock_seconds';
  static const _kPasswordAutoHideSeconds = 'settings_password_auto_hide_seconds';
  static const _kClipboardClearSeconds = 'settings_clipboard_clear_seconds';
  static const _kScreenProtection = 'settings_screen_protection';
  static const _kGenLength = 'settings_gen_length';
  static const _kGenSymbols = 'settings_gen_symbols';
  static const _kGenExcludeAmbiguous = 'settings_gen_exclude_ambiguous';

  SharedPreferences? _prefs;
  final bool enablePlatformCalls;

  AppLanguage _language = AppLanguage.system;
  ThemeMode _themeMode = ThemeMode.system;
  bool _lockOnBackground = true;
  int _autoLockSeconds = 120;
  int _passwordAutoHideSeconds = 15;
  int _clipboardClearSeconds = 30;
  bool _screenProtectionEnabled = true;
  int _generatedPasswordLength = 16;
  bool _generatorIncludeSymbols = true;
  bool _generatorExcludeAmbiguous = true;

  SettingsController({this.enablePlatformCalls = true});

  AppLanguage get language => _language;
  ThemeMode get themeMode => _themeMode;
  bool get lockOnBackground => _lockOnBackground;
  int get autoLockSeconds => _autoLockSeconds;
  Duration get autoLockDuration => Duration(seconds: _autoLockSeconds);
  int get passwordAutoHideSeconds => _passwordAutoHideSeconds;
  Duration get passwordAutoHideDuration =>
      Duration(seconds: _passwordAutoHideSeconds);
  int get clipboardClearSeconds => _clipboardClearSeconds;
  Duration get clipboardClearDuration =>
      Duration(seconds: _clipboardClearSeconds);
  bool get screenProtectionEnabled => _screenProtectionEnabled;
  int get generatedPasswordLength => _generatedPasswordLength;
  bool get generatorIncludeSymbols => _generatorIncludeSymbols;
  bool get generatorExcludeAmbiguous => _generatorExcludeAmbiguous;

  AppStrings strings([Locale? systemLocale]) {
    final loc = systemLocale ?? PlatformDispatcher.instance.locale;
    return AppStrings.resolve(_language, loc);
  }

  Future<void> load([SharedPreferences? prefsOverride]) async {
    _prefs = prefsOverride ?? await SharedPreferences.getInstance();
    final p = _prefs!;
    _language = AppLanguage.fromCode(p.getString(_kLanguage));
    _themeMode = _parseThemeMode(p.getString(_kThemeMode));
    _lockOnBackground = p.getBool(_kLockOnBackground) ?? true;
    _autoLockSeconds = p.getInt(_kAutoLockSeconds) ?? 120;
    _passwordAutoHideSeconds = p.getInt(_kPasswordAutoHideSeconds) ?? 15;
    _clipboardClearSeconds = p.getInt(_kClipboardClearSeconds) ?? 30;
    _screenProtectionEnabled = p.getBool(_kScreenProtection) ?? true;
    _generatedPasswordLength = (p.getInt(_kGenLength) ?? 16).clamp(8, 32);
    _generatorIncludeSymbols = p.getBool(_kGenSymbols) ?? true;
    _generatorExcludeAmbiguous = p.getBool(_kGenExcludeAmbiguous) ?? true;

    await _applyNativeScreenProtection(_screenProtectionEnabled);
    notifyListeners();
  }

  Future<void> setLanguage(AppLanguage lang) async {
    if (_language == lang) return;
    _language = lang;
    await _prefs?.setString(_kLanguage, lang.code);
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    await _prefs?.setString(_kThemeMode, mode.name);
    notifyListeners();
  }

  Future<void> setLockOnBackground(bool enabled) async {
    if (_lockOnBackground == enabled) return;
    _lockOnBackground = enabled;
    await _prefs?.setBool(_kLockOnBackground, enabled);
    notifyListeners();
  }

  Future<void> setAutoLockSeconds(int seconds) async {
    if (_autoLockSeconds == seconds) return;
    _autoLockSeconds = seconds;
    await _prefs?.setInt(_kAutoLockSeconds, seconds);
    notifyListeners();
  }

  Future<void> setPasswordAutoHideSeconds(int seconds) async {
    if (_passwordAutoHideSeconds == seconds) return;
    _passwordAutoHideSeconds = seconds;
    await _prefs?.setInt(_kPasswordAutoHideSeconds, seconds);
    notifyListeners();
  }

  Future<void> setClipboardClearSeconds(int seconds) async {
    if (_clipboardClearSeconds == seconds) return;
    _clipboardClearSeconds = seconds;
    await _prefs?.setInt(_kClipboardClearSeconds, seconds);
    notifyListeners();
  }

  Future<void> setScreenProtectionEnabled(bool enabled) async {
    if (_screenProtectionEnabled == enabled) return;
    _screenProtectionEnabled = enabled;
    await _prefs?.setBool(_kScreenProtection, enabled);
    await _applyNativeScreenProtection(enabled);
    notifyListeners();
  }

  Future<void> setGeneratedPasswordLength(int length) async {
    final clamped = length.clamp(8, 32);
    if (_generatedPasswordLength == clamped) return;
    _generatedPasswordLength = clamped;
    await _prefs?.setInt(_kGenLength, clamped);
    notifyListeners();
  }

  Future<void> setGeneratorIncludeSymbols(bool include) async {
    if (_generatorIncludeSymbols == include) return;
    _generatorIncludeSymbols = include;
    await _prefs?.setBool(_kGenSymbols, include);
    notifyListeners();
  }

  Future<void> setGeneratorExcludeAmbiguous(bool exclude) async {
    if (_generatorExcludeAmbiguous == exclude) return;
    _generatorExcludeAmbiguous = exclude;
    await _prefs?.setBool(_kGenExcludeAmbiguous, exclude);
    notifyListeners();
  }

  Future<void> _applyNativeScreenProtection(bool enabled) async {
    if (!enablePlatformCalls) return;
    try {
      await _channel.invokeMethod<void>('setScreenProtection', {
        'enabled': enabled,
      });
    } on MissingPluginException {
      // Non-mobile platform or headless test
    } on PlatformException {
      // Ignore if unsupported
    }
  }

  static ThemeMode _parseThemeMode(String? raw) {
    return switch (raw) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }
}
