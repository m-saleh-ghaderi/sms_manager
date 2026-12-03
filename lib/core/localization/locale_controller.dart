import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Manages the active application [Locale] (`fa` default or `en`), persists it
/// offline in [SharedPreferences], and mirrors it to Android native prefs so
/// background SMS notifications respect the chosen language.
class LocaleController extends ChangeNotifier {
  LocaleController({
    Locale initialLocale = defaultLocale,
    SharedPreferences? preferences,
    Future<SharedPreferences> Function()? preferencesProvider,
    MethodChannel? channel,
  })  : _locale = initialLocale,
        _preferencesProvider = preferencesProvider ??
            (preferences != null
                ? () async => preferences
                : SharedPreferences.getInstance),
        _channel = channel ?? const MethodChannel('com.example.sms_manager/sms');

  static const Locale defaultLocale = Locale('fa');
  static const Locale englishLocale = Locale('en');
  static const List<Locale> supportedLocales = [defaultLocale, englishLocale];
  static const String storageKey = 'app_language_v1';

  final Future<SharedPreferences> Function() _preferencesProvider;
  final MethodChannel _channel;

  SharedPreferences? _preferences;
  Locale _locale;

  /// Active locale (`Locale('fa')` or `Locale('en')`).
  Locale get locale => _locale;

  bool get isPersian => _locale.languageCode == 'fa';

  /// Loads persisted locale preference from local storage.
  Future<void> load() async {
    try {
      final prefs = _preferences ??= await _preferencesProvider();
      final saved = prefs.getString(storageKey);
      final parsed = _parseLocale(saved);
      if (parsed != null && parsed != _locale) {
        _locale = parsed;
        notifyListeners();
      }
      await _syncToNative(_locale.languageCode);
    } catch (_) {
      // Fallback cleanly to default Persian locale.
    }
  }

  /// Updates the active locale immediately and persists it offline.
  Future<void> setLocale(Locale locale) async {
    final normalized =
        locale.languageCode == 'en' ? englishLocale : defaultLocale;
    if (_locale == normalized) return;

    _locale = normalized;
    notifyListeners();

    try {
      final prefs = _preferences ??= await _preferencesProvider();
      await prefs.setString(storageKey, normalized.languageCode);
    } catch (_) {
      // Non-fatal: in-memory locale remains updated.
    }

    await _syncToNative(normalized.languageCode);
  }

  Future<void> _syncToNative(String languageCode) async {
    try {
      await _channel.invokeMethod<void>(
        'setAppLanguage',
        {'language': languageCode},
      );
    } catch (_) {
      // Ignored in tests or non-Android environments.
    }
  }

  static Locale? _parseLocale(String? code) {
    return switch (code) {
      'fa' => defaultLocale,
      'en' => englishLocale,
      _ => null,
    };
  }
}
