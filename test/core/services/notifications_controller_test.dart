import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sms_manager/core/localization/app_localizations.dart';
import 'package:sms_manager/core/localization/locale_controller.dart';
import 'package:sms_manager/core/permissions/permission_service.dart';
import 'package:sms_manager/core/services/notifications_controller.dart';
import 'package:sms_manager/core/theme/theme_controller.dart';
import 'package:sms_manager/features/settings/presentation/pages/settings_page.dart';

class _FakePermissionService implements IPermissionService {
  AppPermissionStatus nextNotifStatus = AppPermissionStatus.granted;
  int notifRequestCalls = 0;
  int openSettingsCalls = 0;

  @override
  Future<bool> hasRequiredPermissions() async => true;

  @override
  Future<AppPermissionStatus> requestRequiredPermissions() async =>
      AppPermissionStatus.granted;

  @override
  Future<AppPermissionStatus> requestNotificationPermission() async {
    notifRequestCalls++;
    return nextNotifStatus;
  }

  @override
  Future<bool> openAppSettingsScreen() async {
    openSettingsCalls++;
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('NotificationsController', () {
    const channel = MethodChannel('com.example.sms_manager/sms_notif_test');
    final recordedCalls = <MethodCall>[];

    setUp(() {
      recordedCalls.clear();
      SharedPreferences.setMockInitialValues({});
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recordedCalls.add(call);
        return null;
      });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('defaults to false, persists updates, and syncs to Android native prefs', () async {
      final controller = NotificationsController(channel: channel);
      expect(controller.isEnabled, isFalse);

      await controller.load();
      expect(controller.isEnabled, isFalse);
      expect(recordedCalls.last.method, 'setNotificationsEnabled');
      expect(recordedCalls.last.arguments, {'enabled': false});

      await controller.setEnabled(true);
      expect(controller.isEnabled, isTrue);
      expect(recordedCalls.last.arguments, {'enabled': true});

      final reloaded = NotificationsController(channel: channel);
      await reloaded.load();
      expect(reloaded.isEnabled, isTrue);

      await reloaded.setEnabled(false);
      expect(reloaded.isEnabled, isFalse);
      expect(recordedCalls.last.arguments, {'enabled': false});
    });
  });

  group('SettingsPage notification toggle', () {
    late Directory tempDir;
    const channel = MethodChannel('com.example.sms_manager/sms_notif_widget');
    final recordedCalls = <MethodCall>[];

    setUp(() {
      recordedCalls.clear();
      SharedPreferences.setMockInitialValues({});
      tempDir = Directory.systemTemp.createTempSync('sms_manager_notif_');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recordedCalls.add(call);
        return null;
      });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    testWidgets('starts OFF by default, handles denied/permanentlyDenied/granted, and turns OFF cleanly', (tester) async {
      final themeController = ThemeController(
        initialMode: ThemeMode.light,
        directoryProvider: () async => tempDir,
      );
      final localeController = LocaleController();
      final notifController = NotificationsController(channel: channel);
      final fakePermissions = _FakePermissionService();

      await notifController.load();

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('fa'),
          supportedLocales: LocaleController.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: SettingsPage(
            themeController: themeController,
            localeController: localeController,
            notificationsController: notifController,
            permissionService: fakePermissions,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('اعلان‌ها'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(notifController.isEnabled, isFalse);
      expect(
        find.text('خاموش — هیچ اعلانی روی گوشی نمایش داده نمی‌شود'),
        findsOneWidget,
      );

      // 1. Denied -> stays OFF
      fakePermissions.nextNotifStatus = AppPermissionStatus.denied;
      await tester.tap(find.text('اعلان‌ها'));
      await tester.pumpAndSettle();
      expect(notifController.isEnabled, isFalse);
      expect(
        find.text('برای فعال‌سازی اعلان‌ها، اجازه ارسال اعلان لازم است.'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // 2. Permanently denied -> stays OFF and shows App Settings button
      fakePermissions.nextNotifStatus = AppPermissionStatus.permanentlyDenied;
      await tester.ensureVisible(find.text('اعلان‌ها'));
      await tester.tap(find.text('اعلان‌ها'));
      await tester.pumpAndSettle();
      expect(notifController.isEnabled, isFalse);
      expect(find.text('باز کردن تنظیمات برنامه'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // 3. Granted -> enables notifications and syncs native
      fakePermissions.nextNotifStatus = AppPermissionStatus.granted;
      await tester.ensureVisible(find.text('اعلان‌ها'));
      await tester.tap(find.text('اعلان‌ها'));
      await tester.pumpAndSettle();
      expect(notifController.isEnabled, isTrue);
      expect(recordedCalls.last.arguments, {'enabled': true});
      expect(find.text('اعلان‌های پیامک فعال شد'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // 4. Turn back OFF -> immediately disables without re-requesting permission
      final prevReqCount = fakePermissions.notifRequestCalls;
      await tester.ensureVisible(find.text('اعلان‌ها'));
      await tester.tap(find.text('اعلان‌ها'));
      await tester.pumpAndSettle();
      expect(fakePermissions.notifRequestCalls, prevReqCount);
      expect(notifController.isEnabled, isFalse);
      expect(recordedCalls.last.arguments, {'enabled': false});
    });
  });
}
