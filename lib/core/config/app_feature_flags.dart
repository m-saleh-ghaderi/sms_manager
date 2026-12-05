import 'package:flutter/foundation.dart';

/// Centralized feature flags for optional development and QA tools.
abstract final class AppFeatureFlags {
  /// Enables in-app synthetic SMS seeders (`Icons.science_outlined` menus
  /// and debug contact fallback names).
  ///
  /// Defaults to `false` so testing on a real device reads strictly from the
  /// device's real SMS database and removes any leftover synthetic test data.
  ///
  /// To re-enable during future development, either:
  /// - Run with `--dart-define=ENABLE_DEBUG_SMS_SEEDERS=true`, OR
  /// - Temporarily change `defaultValue` below to `true`.
  ///
  /// Also gated by [kDebugMode] so test seeders are never active in Release or
  /// Profile builds.
  static const bool enableDebugSmsSeeders =
      kDebugMode &&
      bool.fromEnvironment(
        'ENABLE_DEBUG_SMS_SEEDERS',
        defaultValue: false,
      );
}
