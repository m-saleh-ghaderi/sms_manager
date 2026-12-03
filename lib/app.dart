import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/di/app_dependencies.dart';
import 'core/localization/app_localizations.dart';
import 'core/localization/locale_controller.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';

/// Root application widget for SMS Manager.
///
/// Configures:
/// - Bilingual localization (`fa` default RTL & `en` LTR) via [LocaleController]
/// - Material 3 Light & Dark themes with Vazirmatn typography
/// - Reactive theme mode switching via [ThemeController]
/// - Declarative routing with go_router via [AppRouter]
class SmsManagerApp extends StatelessWidget {
  const SmsManagerApp({
    super.key,
    this.themeController,
    this.localeController,
  });

  final ThemeController? themeController;
  final LocaleController? localeController;

  @override
  Widget build(BuildContext context) {
    final activeThemeController =
        themeController ?? AppDependencies.instance.themeController;
    final activeLocaleController =
        localeController ?? AppDependencies.instance.localeController;

    return ListenableBuilder(
      listenable: Listenable.merge([
        activeThemeController,
        activeLocaleController,
      ]),
      builder: (context, _) {
        return MaterialApp.router(
          onGenerateTitle: (context) => context.l10n.appName,
          debugShowCheckedModeBanner: false,

          // ── Localization & Directionality ──
          locale: activeLocaleController.locale,
          supportedLocales: LocaleController.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,

          // ── Themes ──
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: activeThemeController.themeMode,

          // Keep Android status & navigation bars synced on pages without AppBar (e.g. Splash)
          builder: (context, child) {
            final theme = Theme.of(context);
            final isDark = theme.brightness == Brightness.dark;
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                statusBarIconBrightness:
                    isDark ? Brightness.light : Brightness.dark,
                statusBarBrightness: theme.brightness,
                systemNavigationBarColor: theme.colorScheme.surface,
                systemNavigationBarIconBrightness:
                    isDark ? Brightness.light : Brightness.dark,
              ),
              child: child ?? const SizedBox.shrink(),
            );
          },

          // ── Router ──
          routerConfig: AppRouter.router,
        );
      },
    );
  }
}
