import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Describes device-level lock capabilities reported by Android.
@immutable
class BiometricCapability {
  const BiometricCapability({
    required this.hasBiometrics,
    required this.hasDeviceCredential,
  });

  static const BiometricCapability none = BiometricCapability(
    hasBiometrics: false,
    hasDeviceCredential: false,
  );

  final bool hasBiometrics;
  final bool hasDeviceCredential;

  /// `true` when either biometric hardware (fingerprint/face) or a system screen
  /// lock (PIN/Pattern/Password) can authenticate the user.
  bool get canAuthenticate => hasBiometrics || hasDeviceCredential;
}

enum BiometricAuthOutcome {
  success,
  cancelled,
  unavailable,
  error,
}

@immutable
class BiometricAuthResult {
  const BiometricAuthResult({
    required this.outcome,
    this.errorMessage,
  });

  final BiometricAuthOutcome outcome;
  final String? errorMessage;

  bool get isSuccess => outcome == BiometricAuthOutcome.success;
}

/// Abstraction over platform biometric + device credential authentication.
abstract interface class IBiometricAuthService {
  Future<BiometricCapability> getCapability();

  Future<BiometricAuthResult> authenticate({
    required String title,
    String subtitle = '',
    String description = '',
  });
}

/// Android implementation backed by `BiometricPrompt` & `KeyguardManager` over
/// `MethodChannel('com.example.sms_manager/biometrics')`.
class AndroidBiometricAuthService implements IBiometricAuthService {
  const AndroidBiometricAuthService({
    MethodChannel? channel,
  }) : _channel = channel ?? const MethodChannel('com.example.sms_manager/biometrics');

  final MethodChannel _channel;

  @override
  Future<BiometricCapability> getCapability() async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('getCapability');
      if (raw == null) return BiometricCapability.none;
      return BiometricCapability(
        hasBiometrics: raw['hasBiometrics'] == true,
        hasDeviceCredential: raw['hasDeviceCredential'] == true,
      );
    } catch (_) {
      return BiometricCapability.none;
    }
  }

  @override
  Future<BiometricAuthResult> authenticate({
    required String title,
    String subtitle = '',
    String description = '',
  }) async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'authenticate',
        {
          'title': title,
          'subtitle': subtitle,
          'description': description,
        },
      );
      final status = raw?['status'] as String?;
      final message = raw?['message'] as String?;
      final outcome = switch (status) {
        'success' => BiometricAuthOutcome.success,
        'cancelled' => BiometricAuthOutcome.cancelled,
        'unavailable' => BiometricAuthOutcome.unavailable,
        _ => BiometricAuthOutcome.error,
      };
      return BiometricAuthResult(outcome: outcome, errorMessage: message);
    } on PlatformException catch (e) {
      return BiometricAuthResult(
        outcome: BiometricAuthOutcome.error,
        errorMessage: e.message,
      );
    } on MissingPluginException {
      return const BiometricAuthResult(
        outcome: BiometricAuthOutcome.unavailable,
      );
    } catch (_) {
      return const BiometricAuthResult(outcome: BiometricAuthOutcome.error);
    }
  }
}
