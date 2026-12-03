import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';
import 'app_semantic_colors.dart';
import 'app_text_styles.dart';

/// Provides light and dark [ThemeData] for the SMS Manager app.
///
/// Built around the Trust Navy & Royal Bank Blue palette with:
/// - Soft Cool-Slate light mode surfaces (`#F6F8FC` / `#FFFFFF`)
/// - Deep-Navy OLED-friendly dark surfaces (`#0B1220` / `#131C2E`)
/// - Vazirmatn typography and [AppSemanticColors] theme extension
abstract final class AppTheme {
  /// Light theme configuration.
  static ThemeData get light => _buildTheme(Brightness.light);

  /// Dark theme configuration.
  static ThemeData get dark => _buildTheme(Brightness.dark);

  static ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final semantic = isDark ? AppSemanticColors.dark : AppSemanticColors.light;

    final baseScheme = ColorScheme.fromSeed(
      seedColor: AppColors.seed,
      brightness: brightness,
    );

    final colorScheme = isDark
        ? baseScheme.copyWith(
            primary: const Color(0xFF60A5FA),
            onPrimary: const Color(0xFF081427),
            primaryContainer: const Color(0xFF1E3A8A),
            onPrimaryContainer: const Color(0xFFDBEAFE),
            secondary: const Color(0xFF2DD4BF),
            onSecondary: const Color(0xFF042F2E),
            secondaryContainer: const Color(0xFF134E4A),
            onSecondaryContainer: const Color(0xFFCCFBF1),
            tertiary: const Color(0xFFA78BFA),
            surface: AppColors.darkBackground,
            surfaceContainerLowest: const Color(0xFF080D18),
            surfaceContainerLow: AppColors.darkCard,
            surfaceContainer: const Color(0xFF182338),
            surfaceContainerHigh: AppColors.darkSurfaceElevated,
            surfaceContainerHighest: const Color(0xFF253452),
            outline: const Color(0xFF64748B),
            outlineVariant: AppColors.darkBorder,
            onSurface: const Color(0xFFF8FAFC),
            onSurfaceVariant: const Color(0xFF94A3B8),
            error: const Color(0xFFF87171),
            errorContainer: const Color(0xFF7F1D1D),
            onErrorContainer: const Color(0xFFFEE2E2),
          )
        : baseScheme.copyWith(
            primary: AppColors.seed,
            onPrimary: Colors.white,
            primaryContainer: const Color(0xFFDBEAFE),
            onPrimaryContainer: const Color(0xFF1E3A8A),
            secondary: AppColors.secondaryTeal,
            onSecondary: Colors.white,
            secondaryContainer: const Color(0xFFCCFBF1),
            onSecondaryContainer: const Color(0xFF115E59),
            tertiary: const Color(0xFF6D28D9),
            surface: AppColors.lightBackground,
            surfaceContainerLowest: AppColors.lightCard,
            surfaceContainerLow: AppColors.lightCard,
            surfaceContainer: AppColors.lightSurfaceMuted,
            surfaceContainerHigh: const Color(0xFFE8EEF6),
            surfaceContainerHighest: AppColors.lightBorder,
            outline: const Color(0xFF64748B),
            outlineVariant: const Color(0xFFCBD5E1),
            onSurface: AppColors.trustNavy,
            onSurfaceVariant: const Color(0xFF475569),
            error: const Color(0xFFDC2626),
            errorContainer: const Color(0xFFFEE2E2),
            onErrorContainer: const Color(0xFF991B1B),
          );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colorScheme.surface,
      textTheme: AppTextStyles.textTheme,
      fontFamily: AppTextStyles.fontFamily,
      extensions: [semantic],

      // ── Card ──
      cardTheme: CardThemeData(
        elevation: 0,
        color: colorScheme.surfaceContainerLow,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: semantic.cardBorder,
            width: 1,
          ),
        ),
      ),

      // ── AppBar ──
      appBarTheme: AppBarTheme(
        centerTitle: true,
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        titleTextStyle: AppTextStyles.textTheme.titleLarge?.copyWith(
          color: colorScheme.onSurface,
          fontWeight: FontWeight.w700,
          fontSize: 18,
        ),
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
          statusBarBrightness: brightness,
        ),
      ),

      // ── BottomSheet & Dialog ──
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colorScheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colorScheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: semantic.cardBorder, width: 0.8),
        ),
      ),

      // ── NavigationBar (bottom) ──
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colorScheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        indicatorColor: colorScheme.primaryContainer,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        height: 70,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected
                ? colorScheme.onPrimaryContainer
                : colorScheme.onSurfaceVariant,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return AppTextStyles.textTheme.labelMedium?.copyWith(
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected
                ? colorScheme.primary
                : colorScheme.onSurfaceVariant,
          );
        }),
      ),

      // ── Input & SearchBar ──
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colorScheme.surfaceContainerLow,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: semantic.cardBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: semantic.cardBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
        ),
      ),
      searchBarTheme: SearchBarThemeData(
        elevation: const WidgetStatePropertyAll(0),
        backgroundColor: WidgetStatePropertyAll(colorScheme.surfaceContainerLow),
        side: WidgetStatePropertyAll(
          BorderSide(color: semantic.cardBorder),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),

      // ── Chips ──
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        side: BorderSide(color: semantic.cardBorder),
        backgroundColor: colorScheme.surfaceContainerLow,
        selectedColor: colorScheme.primaryContainer,
      ),

      // ── Dividers & SnackBar ──
      dividerTheme: DividerThemeData(
        color: semantic.cardBorder.withValues(alpha: isDark ? 0.7 : 0.85),
        thickness: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),

      // ── Buttons (≥48dp touch targets) ──
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontFamily: AppTextStyles.fontFamily,
            fontWeight: FontWeight.w600,
            fontSize: 15,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          side: BorderSide(color: semantic.cardBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontFamily: AppTextStyles.fontFamily,
            fontWeight: FontWeight.w600,
            fontSize: 15,
          ),
        ),
      ),
    );
  }
}
