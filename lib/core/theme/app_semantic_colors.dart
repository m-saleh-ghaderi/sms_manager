import 'package:flutter/material.dart';

/// Theme-aware semantic colors and motion helpers for SMS Manager.
///
/// Ensures WCAG-compliant contrast across both the soft Cool-Slate light theme
/// and Deep-Navy OLED-friendly dark theme.
@immutable
class AppSemanticColors extends ThemeExtension<AppSemanticColors> {
  const AppSemanticColors({
    required this.credit,
    required this.debit,
    required this.warning,
    required this.star,
    required this.cardBorder,
    required this.subtleSurface,
    required this.heroStart,
    required this.heroEnd,
    required this.onHero,
    required this.onHeroMuted,
    required this.searchHighlight,
  });

  final Color credit;
  final Color debit;
  final Color warning;
  final Color star;
  final Color cardBorder;
  final Color subtleSurface;
  final Color heroStart;
  final Color heroEnd;
  final Color onHero;
  final Color onHeroMuted;
  final Color searchHighlight;

  static const AppSemanticColors light = AppSemanticColors(
    credit: Color(0xFF15803D),
    debit: Color(0xFFDC2626),
    warning: Color(0xFFB45309),
    star: Color(0xFFD97706),
    cardBorder: Color(0xFFE2E8F0),
    subtleSurface: Color(0xFFF1F5F9),
    heroStart: Color(0xFF0F172A),
    heroEnd: Color(0xFF1E40AF),
    onHero: Color(0xFFF8FAFC),
    onHeroMuted: Color(0xFFCBD5E1),
    searchHighlight: Color(0x66FBBF24),
  );

  static const AppSemanticColors dark = AppSemanticColors(
    credit: Color(0xFF4ADE80),
    debit: Color(0xFFF87171),
    warning: Color(0xFFFBBF24),
    star: Color(0xFFFBBF24),
    cardBorder: Color(0xFF25324B),
    subtleSurface: Color(0xFF1A253B),
    heroStart: Color(0xFF0F1F3D),
    heroEnd: Color(0xFF1D4ED8),
    onHero: Color(0xFFF8FAFC),
    onHeroMuted: Color(0xFFCBD5E1),
    searchHighlight: Color(0x55F59E0B),
  );

  static AppSemanticColors of(BuildContext context) {
    final ext = Theme.of(context).extension<AppSemanticColors>();
    if (ext != null) return ext;
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }

  /// Adjusts a category accent color so icons/labels stay legible on both
  /// light and dark tinted badges.
  static Color readableAccent(Color base, Brightness brightness) {
    if (brightness == Brightness.dark) {
      return Color.lerp(base, Colors.white, 0.28) ?? base;
    }
    final luminance = base.computeLuminance();
    if (luminance > 0.35) {
      return Color.lerp(base, Colors.black, 0.32) ?? base;
    }
    return Color.lerp(base, Colors.black, 0.14) ?? base;
  }

  /// Honors OS reduced-motion preferences (`MediaQuery.disableAnimationsOf`).
  static Duration motionDuration(
    BuildContext context, [
    Duration normal = const Duration(milliseconds: 220),
  ]) {
    return MediaQuery.disableAnimationsOf(context) ? Duration.zero : normal;
  }

  @override
  AppSemanticColors copyWith({
    Color? credit,
    Color? debit,
    Color? warning,
    Color? star,
    Color? cardBorder,
    Color? subtleSurface,
    Color? heroStart,
    Color? heroEnd,
    Color? onHero,
    Color? onHeroMuted,
    Color? searchHighlight,
  }) {
    return AppSemanticColors(
      credit: credit ?? this.credit,
      debit: debit ?? this.debit,
      warning: warning ?? this.warning,
      star: star ?? this.star,
      cardBorder: cardBorder ?? this.cardBorder,
      subtleSurface: subtleSurface ?? this.subtleSurface,
      heroStart: heroStart ?? this.heroStart,
      heroEnd: heroEnd ?? this.heroEnd,
      onHero: onHero ?? this.onHero,
      onHeroMuted: onHeroMuted ?? this.onHeroMuted,
      searchHighlight: searchHighlight ?? this.searchHighlight,
    );
  }

  @override
  AppSemanticColors lerp(
    covariant ThemeExtension<AppSemanticColors>? other,
    double t,
  ) {
    if (other is! AppSemanticColors) return this;
    return AppSemanticColors(
      credit: Color.lerp(credit, other.credit, t) ?? credit,
      debit: Color.lerp(debit, other.debit, t) ?? debit,
      warning: Color.lerp(warning, other.warning, t) ?? warning,
      star: Color.lerp(star, other.star, t) ?? star,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t) ?? cardBorder,
      subtleSurface:
          Color.lerp(subtleSurface, other.subtleSurface, t) ?? subtleSurface,
      heroStart: Color.lerp(heroStart, other.heroStart, t) ?? heroStart,
      heroEnd: Color.lerp(heroEnd, other.heroEnd, t) ?? heroEnd,
      onHero: Color.lerp(onHero, other.onHero, t) ?? onHero,
      onHeroMuted: Color.lerp(onHeroMuted, other.onHeroMuted, t) ?? onHeroMuted,
      searchHighlight:
          Color.lerp(searchHighlight, other.searchHighlight, t) ??
              searchHighlight,
    );
  }
}

extension BuildContextSemanticColors on BuildContext {
  AppSemanticColors get semanticColors => AppSemanticColors.of(this);
}
