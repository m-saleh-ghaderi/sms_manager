import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'biometric_auth_service.dart';
import 'pin_hasher.dart';

/// Determines which parts of the application require biometric/PIN unlock.
enum BiometricLockScope {
  /// Locks the entire application once per cold app launch.
  fullApp,

  /// Leaves Home, Contacts, and other folders open while locking only the
  /// Bank folder (`/category/bank`) and Financial Insights tab (`/insights`)
  /// once per cold app launch.
  financialOnly,
}

/// Manages biometric & backup 4-digit PIN lock settings and per-session unlock
/// state offline.
///
/// By user design:
/// - Scope is configurable between [BiometricLockScope.fullApp] and
///   [BiometricLockScope.financialOnly].
/// - Once unlocked during an active app session, navigating back from background
///   does not re-lock; a cold launch starts locked again.
/// - Fallback 4-digit in-app PINs are stored only as salted digests.
class BiometricLockController extends ChangeNotifier {
  BiometricLockController({
    IBiometricAuthService? authService,
    Future<SharedPreferences> Function()? preferencesProvider,
    SharedPreferences? preferences,
    bool initialEnabled = false,
    BiometricLockScope initialScope = BiometricLockScope.financialOnly,
  })  : _authService = authService ?? const AndroidBiometricAuthService(),
        _preferencesProvider = preferencesProvider ??
            (preferences != null
                ? () async => preferences
                : SharedPreferences.getInstance),
        _isEnabled = initialEnabled,
        _scope = initialScope;

  static const String enabledKey = 'biometric_lock_enabled_v1';
  static const String scopeKey = 'biometric_lock_scope_v1';
  static const String pinSaltKey = 'biometric_pin_salt_v1';
  static const String pinHashKey = 'biometric_pin_hash_v1';
  static const String pinFailedAttemptsKey = 'biometric_pin_failed_attempts_v1';
  static const String pinLockoutUntilKey = 'biometric_pin_lockout_until_v1';
  static const int maxPinAttemptsBeforeLockout = 5;
  static const Duration pinLockoutDuration = Duration(seconds: 30);

  final IBiometricAuthService _authService;
  final Future<SharedPreferences> Function() _preferencesProvider;

  SharedPreferences? _prefs;
  bool _isEnabled;
  BiometricLockScope _scope;
  String? _pinSalt;
  String? _pinHash;
  int _pinFailedAttempts = 0;
  DateTime? _pinLockoutUntil;
  bool _sessionUnlocked = false;
  bool _loadFailed = false;

  bool get isEnabled => _isEnabled;
  BiometricLockScope get scope => _scope;
  int get pinFailedAttempts => _pinFailedAttempts;
  bool get isPinLockedOut =>
      _pinLockoutUntil != null && DateTime.now().isBefore(_pinLockoutUntil!);
  Duration get pinLockoutRemaining {
    final until = _pinLockoutUntil;
    if (until == null) return Duration.zero;
    final diff = until.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }
  bool get hasFallbackPin =>
      _pinSalt != null &&
      _pinSalt!.isNotEmpty &&
      _pinHash != null &&
      _pinHash!.isNotEmpty;
  bool get isSessionUnlocked => _sessionUnlocked;
  bool get isLoadFailed => _loadFailed;

  /// `true` when Full-App lock is active and not yet unlocked this session.
  bool get isAppLocked =>
      _isEnabled && _scope == BiometricLockScope.fullApp && !_sessionUnlocked;

  /// `true` when Financial-Only lock is active and not yet unlocked this session.
  bool get isFinancialLocked =>
      _isEnabled &&
      _scope == BiometricLockScope.financialOnly &&
      !_sessionUnlocked;

  /// Loads persisted lock configuration from local [SharedPreferences].
  Future<void> load() async {
    try {
      final prefs = _prefs ??= await _preferencesProvider();
      final enabled = prefs.getBool(enabledKey) ?? false;
      final scope = _parseScope(prefs.getString(scopeKey));
      final salt = prefs.getString(pinSaltKey);
      final hash = prefs.getString(pinHashKey);
      final failedAttempts = prefs.getInt(pinFailedAttemptsKey) ?? 0;
      final lockoutMs = prefs.getInt(pinLockoutUntilKey);
      final lockoutUntil = lockoutMs != null
          ? DateTime.fromMillisecondsSinceEpoch(lockoutMs)
          : null;

      final changed = enabled != _isEnabled ||
          scope != _scope ||
          salt != _pinSalt ||
          hash != _pinHash ||
          failedAttempts != _pinFailedAttempts ||
          lockoutUntil != _pinLockoutUntil ||
          _loadFailed;
      _isEnabled = enabled;
      _scope = scope;
      _pinSalt = salt;
      _pinHash = hash;
      _pinFailedAttempts = failedAttempts;
      _pinLockoutUntil = lockoutUntil;
      _loadFailed = false;
      if (changed) notifyListeners();
    } catch (_) {
      // Preserve prior in-memory lock state rather than failing open.
      if (!_loadFailed) {
        _loadFailed = true;
        notifyListeners();
      }
    }
  }

  Future<BiometricCapability> getCapability() => _authService.getCapability();

  /// Prompts native biometric / Android device credential authentication.
  ///
  /// When [unlockOnSuccess] is `true`, marks the current app session unlocked.
  Future<BiometricAuthResult> authenticateWithDevice({
    required String title,
    String subtitle = '',
    String description = '',
    bool unlockOnSuccess = false,
  }) async {
    final result = await _authService.authenticate(
      title: title,
      subtitle: subtitle,
      description: description,
    );
    if (result.isSuccess && unlockOnSuccess) {
      unlockSession();
    }
    return result;
  }

  /// Verifies the offline 4-digit backup [pin] with brute-force lockout
  /// (5 failed attempts -> 30-second cooldown).
  bool verifyFallbackPin(String pin, {bool unlockOnSuccess = false}) {
    if (isPinLockedOut) return false;
    final salt = _pinSalt;
    final hash = _pinHash;
    if (salt == null || hash == null) return false;
    final ok = PinHasher.verifyPin(pin, salt, hash);
    if (ok) {
      _resetPinLockout();
      if (unlockOnSuccess) {
        unlockSession();
      }
      return true;
    }

    _pinFailedAttempts++;
    if (_pinFailedAttempts >= maxPinAttemptsBeforeLockout) {
      _pinLockoutUntil = DateTime.now().add(pinLockoutDuration);
      _pinFailedAttempts = 0;
    }
    _persistPinLockoutState();
    notifyListeners();
    return false;
  }

  void _resetPinLockout() {
    if (_pinFailedAttempts == 0 && _pinLockoutUntil == null) return;
    _pinFailedAttempts = 0;
    _pinLockoutUntil = null;
    _persistPinLockoutState();
    notifyListeners();
  }

  Future<void> _persistPinLockoutState() async {
    try {
      final prefs = _prefs ??= await _preferencesProvider();
      await prefs.setInt(pinFailedAttemptsKey, _pinFailedAttempts);
      if (_pinLockoutUntil != null) {
        await prefs.setInt(
          pinLockoutUntilKey,
          _pinLockoutUntil!.millisecondsSinceEpoch,
        );
      } else {
        await prefs.remove(pinLockoutUntilKey);
      }
    } catch (_) {
      // Keep in-memory rate limit active even if prefs write fails.
    }
  }

  /// Stores a salted digest of [pin] locally as backup authentication.
  Future<void> setFallbackPin(String pin) async {
    final salt = PinHasher.generateSalt();
    final hash = PinHasher.hashPin(pin, salt);
    _pinSalt = salt;
    _pinHash = hash;
    notifyListeners();

    try {
      final prefs = _prefs ??= await _preferencesProvider();
      await prefs.setString(pinSaltKey, salt);
      await prefs.setString(pinHashKey, hash);
    } catch (_) {
      // In-memory state stays updated.
    }
  }

  /// Removes the saved backup 4-digit PIN.
  Future<void> clearFallbackPin() async {
    _pinSalt = null;
    _pinHash = null;
    notifyListeners();

    try {
      final prefs = _prefs ??= await _preferencesProvider();
      await prefs.remove(pinSaltKey);
      await prefs.remove(pinHashKey);
    } catch (_) {
      // Ignored cleanly.
    }
  }

  /// Marks the active session unlocked (persists until process restart).
  void unlockSession() {
    if (_sessionUnlocked) return;
    _sessionUnlocked = true;
    notifyListeners();
  }

  /// Enables or disables the lock and persists the setting.
  Future<void> setEnabled(
    bool enabled, {
    bool markSessionUnlocked = true,
  }) async {
    _isEnabled = enabled;
    if (enabled && markSessionUnlocked) {
      _sessionUnlocked = true;
    } else if (!enabled) {
      _sessionUnlocked = false;
    }
    notifyListeners();

    try {
      final prefs = _prefs ??= await _preferencesProvider();
      await prefs.setBool(enabledKey, enabled);
    } catch (_) {
      // In-memory state stays consistent.
    }
  }

  /// Updates [BiometricLockScope] (`fullApp` vs `financialOnly`) offline.
  Future<void> setScope(
    BiometricLockScope newScope, {
    bool markSessionUnlocked = true,
  }) async {
    _scope = newScope;
    if (_isEnabled && markSessionUnlocked) {
      _sessionUnlocked = true;
    }
    notifyListeners();

    try {
      final prefs = _prefs ??= await _preferencesProvider();
      await prefs.setString(scopeKey, _serializeScope(newScope));
    } catch (_) {
      // Ignored cleanly.
    }
  }

  static BiometricLockScope _parseScope(String? raw) {
    return switch (raw) {
      'full_app' => BiometricLockScope.fullApp,
      'financial_only' => BiometricLockScope.financialOnly,
      _ => BiometricLockScope.financialOnly,
    };
  }

  static String _serializeScope(BiometricLockScope scope) {
    return switch (scope) {
      BiometricLockScope.fullApp => 'full_app',
      BiometricLockScope.financialOnly => 'financial_only',
    };
  }
}
