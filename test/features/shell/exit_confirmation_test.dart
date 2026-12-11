import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sms_manager/core/localization/app_localizations.dart';
import 'package:sms_manager/core/localization/locale_controller.dart';
import 'package:sms_manager/core/router/app_router.dart';
import 'package:sms_manager/core/theme/app_theme.dart';
import 'package:sms_manager/features/shell/presentation/pages/app_shell.dart';

void main() {
  int systemNavigatorPopCount = 0;

  setUp(() {
    systemNavigatorPopCount = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.pop') {
        systemNavigatorPopCount++;
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  GoRouter buildTestRouter() {
    return GoRouter(
      initialLocation: AppRouter.homePath,
      routes: [
        ShellRoute(
          builder: (context, state, child) => AppShell(child: child),
          routes: [
            GoRoute(
              path: AppRouter.homePath,
              pageBuilder: (_, _) => const NoTransitionPage(
                child: Center(child: Text('TAB_HOME')),
              ),
            ),
            GoRoute(
              path: AppRouter.insightsPath,
              pageBuilder: (_, _) => const NoTransitionPage(
                child: Center(child: Text('TAB_INSIGHTS')),
              ),
            ),
            GoRoute(
              path: AppRouter.discountsPath,
              pageBuilder: (_, _) => const NoTransitionPage(
                child: Center(child: Text('TAB_DISCOUNTS')),
              ),
            ),
            GoRoute(
              path: AppRouter.settingsPath,
              pageBuilder: (_, _) => const NoTransitionPage(
                child: Center(child: Text('TAB_SETTINGS')),
              ),
            ),
          ],
        ),
        GoRoute(
          path: AppRouter.categoryPath,
          builder: (context, state) => Scaffold(
            body: Center(child: Text('DETAIL_${state.pathParameters['id']}')),
          ),
        ),
      ],
    );
  }

  Future<GoRouter> pumpShellApp(
    WidgetTester tester, {
    Locale locale = const Locale('fa'),
  }) async {
    final router = buildTestRouter();
    addTearDown(router.dispose);

    await tester.pumpWidget(
      MaterialApp.router(
        theme: AppTheme.light,
        locale: locale,
        supportedLocales: LocaleController.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        routerConfig: router,
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  group('AppShell exit confirmation', () {
    testWidgets('shows dialog on root back, stays on No, and re-prompts cleanly', (tester) async {
      await pumpShellApp(tester);

      expect(find.text('TAB_HOME'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('خروج از برنامه'), findsOneWidget);
      expect(
        find.text('آیا مطمئن هستید که می‌خواهید از برنامه خارج شوید؟'),
        findsOneWidget,
      );
      expect(find.text('خیر'), findsOneWidget);
      expect(find.text('بله، خروج'), findsOneWidget);
      expect(systemNavigatorPopCount, 0);

      // Tapping No dismisses dialog and stays inside the app.
      await tester.tap(find.text('خیر'));
      await tester.pumpAndSettle();

      expect(find.text('خروج از برنامه'), findsNothing);
      expect(find.text('TAB_HOME'), findsOneWidget);
      expect(systemNavigatorPopCount, 0);

      // Pressing system back while dialog is open dismisses dialog without exiting.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('خروج از برنامه'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('خروج از برنامه'), findsNothing);
      expect(find.text('TAB_HOME'), findsOneWidget);
      expect(systemNavigatorPopCount, 0);
    });

    testWidgets('tapping Yes exits app via SystemNavigator.pop from any shell tab', (tester) async {
      await pumpShellApp(tester);

      await tester.tap(find.text('تنظیمات'));
      await tester.pumpAndSettle();
      expect(find.text('TAB_SETTINGS'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('خروج از برنامه'), findsOneWidget);
      expect(systemNavigatorPopCount, 0);

      await tester.tap(find.text('بله، خروج'));
      await tester.pumpAndSettle();

      expect(systemNavigatorPopCount, 1);
    });

    testWidgets('pops pushed child route normally without showing exit dialog', (tester) async {
      final router = await pumpShellApp(tester);

      router.push(AppRouter.categoryDetailPath('bank'));
      await tester.pumpAndSettle();
      expect(find.text('DETAIL_bank'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('TAB_HOME'), findsOneWidget);
      expect(find.text('خروج از برنامه'), findsNothing);
      expect(systemNavigatorPopCount, 0);

      // Now that we are back at root, pressing back asks to exit.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('خروج از برنامه'), findsOneWidget);
      expect(systemNavigatorPopCount, 0);
    });

    testWidgets('displays English localization strings when locale is en', (tester) async {
      await pumpShellApp(tester, locale: const Locale('en'));

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Exit App'), findsOneWidget);
      expect(
        find.text('Are you sure you want to exit the app?'),
        findsOneWidget,
      );
      expect(find.text('No'), findsOneWidget);
      expect(find.text('Yes, Exit'), findsOneWidget);
    });
  });
}
