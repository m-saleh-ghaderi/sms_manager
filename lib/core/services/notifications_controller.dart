import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Controls whether incoming SMS system notifications are shown by Android.
///
/// Defaults to `false` (silent / no notifications) so nothing appears on the
/// user's phone unless they explicitly enable notifications in Settings.
class NotificationsController extends ChangeNotifier {
  NotificationsController({
    bool initialEnabled = false,
    SharedPreferences? preferences,
    Future<SharedPreferences> Function()? preferencesProvider,
    MethodChannel? channel,
  })  : _isEnabled = initialEnabled,
        _preferencesProvider = preferencesProvider ??
            (preferences != null
                ? () async => preferences
                : SharedPreferences.getInstance),
        _channel = channel ?? const MethodChannel('com.example.sms_manager/sms');

  static const String storageKey = 'notifications_enabled_v1';

  final Future<SharedPreferences> Function() _preferencesProvider;
  final MethodChannel _channel;

  SharedPreferences? _prefs;
  bool _isEnabled;

  /// Whether system SMS notifications are enabled (default: `false`).
  bool get isEnabled => _isEnabled;

  Future<void> load() async {
    try {
      final prefs = _prefs ??= await _preferencesProvider();
      final saved = prefs.getBool(storageKey) ?? false;
      if (saved != _isEnabled) {
        _isEnabled = saved;
        notifyListeners();
      }
      await _syncToNative(_isEnabled);
    } catch (_) {
      // Safe fallback to silent default (false).
    }
  }

  Future<void> setEnabled(bool enabled) async {
    if (_isEnabled != enabled) {
      _isEnabled = enabled;
      notifyListeners();
    }

    try {
      final prefs = _prefs ??= await _preferencesProvider();
      await prefs.setBool(storageKey, enabled);
    } catch (_) {
      // Non-fatal: in-memory state stays updated.
    }

    await _syncToNative(enabled);
  }

  Future<void> _syncToNative(bool enabled) async {
    try {
      await _channel.invokeMethod<void>(
        'setNotificationsEnabled',
        {'enabled': enabled},
      );
    } catch (_) {
      // Ignored cleanly in tests or non-Android environments.
    }
  }
}
