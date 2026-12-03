import 'package:flutter/material.dart';

/// Typography configuration using the Vazirmatn font family.
///
/// Provides a balanced Material 3 [TextTheme] with comfortable Persian/English
/// line heights and tabular figure helpers for financial data and timestamps.
abstract final class AppTextStyles {
  /// The font family name matching the asset declaration in pubspec.yaml.
  static const String fontFamily = 'Vazirmatn';

  /// Font feature enforcing equal-width digits across balances and counters.
  static const List<FontFeature> tabularFigures = [
    FontFeature.tabularFigures(),
  ];

  /// Returns [base] enhanced with [tabularFigures] for aligned numbers.
  static TextStyle tabular(TextStyle? base) {
    return (base ?? const TextStyle(fontFamily: fontFamily)).copyWith(
      fontFamily: fontFamily,
      fontFeatures: tabularFigures,
    );
  }

  /// Complete Material 3 text theme with Vazirmatn font and tuned line heights.
  static TextTheme get textTheme => const TextTheme(
        displayLarge: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w700,
          height: 1.25,
        ),
        displayMedium: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w700,
          height: 1.28,
        ),
        displaySmall: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w700,
          height: 1.32,
        ),
        headlineLarge: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w700,
          height: 1.32,
        ),
        headlineMedium: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w700,
          height: 1.35,
        ),
        headlineSmall: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w600,
          height: 1.38,
        ),
        titleLarge: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w600,
          height: 1.4,
        ),
        titleMedium: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w600,
          height: 1.42,
        ),
        titleSmall: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w600,
          height: 1.42,
        ),
        bodyLarge: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w400,
          height: 1.58,
        ),
        bodyMedium: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w400,
          height: 1.52,
        ),
        bodySmall: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w400,
          height: 1.45,
        ),
        labelLarge: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w600,
          height: 1.35,
        ),
        labelMedium: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w500,
          height: 1.35,
        ),
        labelSmall: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w500,
          height: 1.3,
        ),
      );
}
