import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sms_manager/core/localization/app_localizations.dart';
import 'package:sms_manager/core/localization/locale_controller.dart';
import 'package:sms_manager/core/router/app_router.dart';
import 'package:sms_manager/core/security/biometric_auth_service.dart';
import 'package:sms_manager/core/security/biometric_lock_controller.dart';
import 'package:sms_manager/core/security/pin_hasher.dart';
import 'package:sms_manager/core/theme/theme_controller.dart';
import 'package:sms_manager/features/security/presentation/pages/biometric_lock_screen.dart';
import 'package:sms_manager/features/security/presentation/widgets/pin_dialogs.dart';
import 'package:sms_manager/features/settings/presentation/pages/settings_page.dart';

class _FakeBiometricAuthService implements IBiometricAuthService {
  _FakeBiometricAuthService({
    this.capability = const BiometricCapability(
      hasBiometrics: true,
      hasDeviceCredential: true,
    ),
    this.nextOutcome = BiometricAuthOutcome.success,
  });

  BiometricCapability capability;
  BiometricAuthOutcome nextOutcome;
  int authenticateCalls = 0;

  @override
  Future<BiometricCapability> getCapability() async => capability;

  @override
  Future<BiometricAuthResult> authenticate({
    required String title,
    String subtitle = '',
    String description = '',
  }) async {
    authenticateCalls++;
    return BiometricAuthResult(outcome: nextOutcome);
  }
}

Future<void> _tapPin(WidgetTester tester, String digits) async {
  for (var i = 0; i < digits.length; i++) {
    await tester.tap(find.byKey(ValueKey('pin_key_${digits[i]}')));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PinHasher', () {
    test('hashes with salt, normalizes Persian digits, and rejects wrong PINs', () {
      final salt1 = PinHasher.generateSalt();
      final salt2 = PinHasher.generateSalt();
      expect(salt1, isNot(equals(salt2)));

      final digest = PinHasher.hashPin('1234', salt1);
      expect(digest, isNot(equals('1234')));
      expect(PinHasher.verifyPin('1234', salt1, digest), isTrue);
      expect(PinHasher.verifyPin('۱۲۳۴', salt1, digest), isTrue);
      expect(PinHasher.verifyPin('4321', salt1, digest), isFalse);
      expect(PinHasher.verifyPin('1234', salt2, digest), isFalse);
    });
  });

  group('BiometricLockController', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('persists enabled state, scope, and salted PIN across cold reload', () async {
      final authService = _FakeBiometricAuthService();
      final controller = BiometricLockController(authService: authService);

      await controller.load();
      expect(controller.isEnabled, isFalse);
      expect(controller.scope, BiometricLockScope.financialOnly);
      expect(controller.hasFallbackPin, isFalse);

      await controller.setFallbackPin('2580');
      await controller.setScope(BiometricLockScope.fullApp);
      await controller.setEnabled(true);

      expect(controller.isEnabled, isTrue);
      expect(controller.isSessionUnlocked, isTrue);
      expect(controller.isAppLocked, isFalse);

      // Simulate cold app launch (new controller loading from prefs).
      final coldController = BiometricLockController(authService: authService);
      await coldController.load();

      expect(coldController.isEnabled, isTrue);
      expect(coldController.scope, BiometricLockScope.fullApp);
      expect(coldController.hasFallbackPin, isTrue);
      expect(coldController.isSessionUnlocked, isFalse);
      expect(coldController.isAppLocked, isTrue);
      expect(coldController.isFinancialLocked, isFalse);

      // Wrong PIN stays locked; right PIN unlocks whole running session.
      expect(
        coldController.verifyFallbackPin('0000', unlockOnSuccess: true),
        isFalse,
      );
      expect(coldController.isAppLocked, isTrue);

      expect(
        coldController.verifyFallbackPin('۲۵۸۰', unlockOnSuccess: true),
        isTrue,
      );
      expect(coldController.isSessionUnlocked, isTrue);
      expect(coldController.isAppLocked, isFalse);
    });
  });

  group('Biometric lock Settings & Gates', () {
    late Directory tempDir;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      tempDir = Directory.systemTemp.createTempSync('sms_manager_bio_');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    testWidgets('SettingsPage requires auth to toggle lock and supports PIN setup on sensorless device', (tester) async {
      final themeController = ThemeController(
        initialMode: ThemeMode.light,
        directoryProvider: () async => tempDir,
      );
      final localeController = LocaleController();

      // Case 1: Device WITH biometrics — verify cancelled auth prevents change.
      final fakeAuth = _FakeBiometricAuthService(
        nextOutcome: BiometricAuthOutcome.cancelled,
      );
      final controller = BiometricLockController(authService: fakeAuth);
      await controller.load();

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('fa'),
          supportedLocales: LocaleController.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: SettingsPage(
            themeController: themeController,
            localeController: localeController,
            biometricLockController: controller,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Scroll security tiles comfortably into view above any SnackBar banner.
      await tester.drag(find.byType(ListView), const Offset(0, -250));
      await tester.pumpAndSettle();

      await tester.tap(find.text('قفل بیومتریک'));
      await tester.pumpAndSettle();

      expect(fakeAuth.authenticateCalls, 1);
      expect(controller.isEnabled, isFalse);
      expect(find.text('تأیید هویت انجام نشد؛ تغییری اعمال نگردید.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Allow biometric success -> turns ON lock.
      fakeAuth.nextOutcome = BiometricAuthOutcome.success;
      await tester.tap(find.text('قفل بیومتریک'));
      await tester.pumpAndSettle();

      expect(fakeAuth.authenticateCalls, 2);
      expect(controller.isEnabled, isTrue);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Change scope to fullApp (prompts auth because lock is active).
      await tester.ensureVisible(find.text('محدوده قفل امنیتی'));
      await tester.tap(find.text('محدوده قفل امنیتی'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('کل برنامه'));
      await tester.pumpAndSettle();

      expect(fakeAuth.authenticateCalls, 3);
      expect(controller.scope, BiometricLockScope.fullApp);

      // Toggling OFF when cancelled keeps lock ON.
      fakeAuth.nextOutcome = BiometricAuthOutcome.cancelled;
      await tester.ensureVisible(find.text('قفل بیومتریک'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('قفل بیومتریک'));
      await tester.pumpAndSettle();
      expect(controller.isEnabled, isTrue);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Toggling OFF when verified disables lock.
      fakeAuth.nextOutcome = BiometricAuthOutcome.success;
      await tester.ensureVisible(find.text('قفل بیومتریک'));
      await tester.tap(find.text('قفل بیومتریک'));
      await tester.pumpAndSettle();
      expect(controller.isEnabled, isFalse);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Case 2: Sensorless device (no biometric / no system screen lock) -> prompts 4-digit PIN setup.
      fakeAuth.capability = BiometricCapability.none;
      await tester.ensureVisible(find.text('قفل بیومتریک'));
      await tester.tap(find.text('قفل بیومتریک'));
      await tester.pumpAndSettle();

      expect(find.text('تنظیم پین ۴ رقمی'), findsOneWidget);
      await _tapPin(tester, '1357');
      expect(find.text('تکرار پین ۴ رقمی'), findsOneWidget);
      await _tapPin(tester, '1357');

      expect(controller.hasFallbackPin, isTrue);
      expect(controller.isEnabled, isTrue);
    });

    testWidgets('BiometricFinancialGate hides financial content until unlocked via PIN once per session', (tester) async {
      final fakeAuth = _FakeBiometricAuthService(
        capability: BiometricCapability.none,
      );
      final controller = BiometricLockController(
        authService: fakeAuth,
        initialEnabled: true,
        initialScope: BiometricLockScope.financialOnly,
      );
      await controller.setFallbackPin('4567');

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('fa'),
          supportedLocales: LocaleController.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: BiometricFinancialGate(
            lockController: controller,
            title: 'تراکنش‌ها و آمار مالی',
            autoPrompt: false,
            child: const Scaffold(
              body: Center(child: Text('SECRET_BANK_CONTENT')),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('SECRET_BANK_CONTENT'), findsNothing);
      expect(find.text('بخش مالی قفل است'), findsOneWidget);

      // Enter wrong PIN first
      await _tapPin(tester, '9999');
      expect(find.text('پین واردشده نادرست است'), findsOneWidget);
      expect(find.text('SECRET_BANK_CONTENT'), findsNothing);

      // Enter correct PIN -> unlocks session and reveals child
      await _tapPin(tester, '4567');
      expect(find.text('SECRET_BANK_CONTENT'), findsOneWidget);
      expect(controller.isFinancialLocked, isFalse);
    });

    testWidgets('AppRouter redirects fullApp cold session through /lock until unlocked', (tester) async {
      final fakeAuth = _FakeBiometricAuthService(
        capability: BiometricCapability.none,
      );
      final controller = BiometricLockController(
        authService: fakeAuth,
        initialEnabled: true,
        initialScope: BiometricLockScope.fullApp,
      );
      await controller.setFallbackPin('2468');

      final router = AppRouter.createRouter(
        lockController: controller,
        initialLocation: AppRouter.homePath,
        autoPromptLock: false,
        homeBuilder: (_) => const Scaffold(
          body: Center(child: Text('UNLOCKED_HOME')),
        ),
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        MaterialApp.router(
          locale: const Locale('en'),
          supportedLocales: LocaleController.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          routerConfig: router,
        ),
      );
      await tester.pumpAndSettle();

      // Guard redirects /home -> /lock
      expect(find.text('UNLOCKED_HOME'), findsNothing);
      expect(find.text('App Locked'), findsOneWidget);

      // Unlock with 4-digit PIN -> redirects seamlessly to /home
      await _tapPin(tester, '2468');
      expect(find.text('UNLOCKED_HOME'), findsOneWidget);
      expect(controller.isAppLocked, isFalse);
    });

    testWidgets('BiometricLockScreen Retry re-checks capability instead of bypassing lock', (tester) async {
      final fakeAuth = _FakeBiometricAuthService(
        capability: BiometricCapability.none,
      );
      final controller = BiometricLockController(
        authService: fakeAuth,
        initialEnabled: true,
        initialScope: BiometricLockScope.fullApp,
      );

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          supportedLocales: LocaleController.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: BiometricLockScreen(
            lockController: controller,
            autoPrompt: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(controller.isAppLocked, isTrue);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(controller.isAppLocked, isTrue);

      // Enabling device auth lets Retry reveal biometric authentication (still locked until verified).
      fakeAuth.capability = const BiometricCapability(
        hasBiometrics: true,
        hasDeviceCredential: true,
      );
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.fingerprint_rounded), findsOneWidget);
      expect(controller.isAppLocked, isTrue);

      fakeAuth.nextOutcome = BiometricAuthOutcome.success;
      await tester.tap(find.byIcon(Icons.fingerprint_rounded));
      await tester.pumpAndSettle();
      expect(fakeAuth.authenticateCalls, 1);
      expect(controller.isAppLocked, isFalse);
    });

    testWidgets('verifySecurityForSettingsChange fails closed when auth and PIN are absent', (tester) async {
      final fakeAuth = _FakeBiometricAuthService(
        capability: BiometricCapability.none,
      );
      final controller = BiometricLockController(
        authService: fakeAuth,
        initialEnabled: true,
      );

      late bool result;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          supportedLocales: LocaleController.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  result = await verifySecurityForSettingsChange(
                    context: context,
                    lockController: controller,
                    allowPinSetupIfMissing: false,
                  );
                },
                child: const Text('CHECK'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('CHECK'));
      await tester.pumpAndSettle();
      expect(result, isFalse);
    });

    test('BiometricLockController.load preserves state and flags error on storage failure', () async {
      final controller = BiometricLockController(
        authService: _FakeBiometricAuthService(),
        initialEnabled: true,
        preferencesProvider: () async => throw Exception('prefs failed'),
      );

      await controller.load();
      expect(controller.isEnabled, isTrue);
      expect(controller.isLoadFailed, isTrue);
    });

    testWidgets('AppRouter gates /inbox in financialOnly mode', (tester) async {
      final fakeAuth = _FakeBiometricAuthService(
        capability: BiometricCapability.none,
      );
      final controller = BiometricLockController(
        authService: fakeAuth,
        initialEnabled: true,
        initialScope: BiometricLockScope.financialOnly,
      );
      await controller.setFallbackPin('1357');

      final router = AppRouter.createRouter(
        lockController: controller,
        initialLocation: AppRouter.inboxPath,
        autoPromptLock: false,
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        MaterialApp.router(
          locale: const Locale('en'),
          supportedLocales: LocaleController.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          routerConfig: router,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Financial Section Locked'), findsOneWidget);
      expect(controller.isFinancialLocked, isTrue);
    });
  });
}
