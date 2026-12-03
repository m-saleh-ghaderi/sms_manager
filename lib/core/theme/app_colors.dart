import 'package:flutter/material.dart';

/// Central color tokens for SMS Manager.
///
/// Built around a Trust Navy + Royal Bank Blue palette paired with refined,
/// high-contrast category accents that adapt cleanly across light & dark modes.
abstract final class AppColors {
  // ── Brand & Surface Foundations ──
  static const Color seed = Color(0xFF1E40AF); // Trust Royal Blue
  static const Color trustNavy = Color(0xFF0F172A);
  static const Color secondaryTeal = Color(0xFF0F766E);

  static const Color lightBackground = Color(0xFFF6F8FC);
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color lightSurfaceMuted = Color(0xFFF1F5F9);
  static const Color lightBorder = Color(0xFFE2E8F0);

  static const Color darkBackground = Color(0xFF0B1220);
  static const Color darkCard = Color(0xFF131C2E);
  static const Color darkSurfaceElevated = Color(0xFF1C273D);
  static const Color darkBorder = Color(0xFF25324B);

  // ── Category-specific colors (WCAG-conscious saturated accents) ──
  static const Color contacts = Color(0xFF16A34A); // Emerald
  static const Color unknown = Color(0xFF64748B); // Cool Slate
  static const Color bank = Color(0xFF1D4ED8); // Trust Bank Blue
  static const Color otp = Color(0xFFDC2626); // Crisp Alert Red
  static const Color promo = Color(0xFFEA580C); // Warm Orange
  static const Color discount = Color(0xFF7C3AED); // Deep Violet
  static const Color order = Color(0xFF0D9488); // Teal
  static const Color bill = Color(0xFFD97706); // Readable Amber Gold
  static const Color travel = Color(0xFF0284C7); // Sky Blue
  static const Color government = Color(0xFF475569); // Deep Slate Navy
  static const Color operatorColor = Color(0xFF65A30D); // Fresh Olive Lime
  static const Color suspicious = Color(0xFFB91C1C); // Dark Crimson
  static const Color starred = Color(0xFFD97706); // Amber Gold
  static const Color recent = Color(0xFF0F766E); // Deep Teal
}
