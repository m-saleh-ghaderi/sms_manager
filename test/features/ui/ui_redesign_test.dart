import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sms_manager/core/localization/app_localizations.dart';
import 'package:sms_manager/core/localization/locale_controller.dart';
import 'package:sms_manager/core/permissions/permission_service.dart';
import 'package:sms_manager/core/services/category_order_service.dart';
import 'package:sms_manager/core/theme/app_colors.dart';
import 'package:sms_manager/core/theme/app_semantic_colors.dart';
import 'package:sms_manager/core/theme/app_text_styles.dart';
import 'package:sms_manager/core/theme/app_theme.dart';
import 'package:sms_manager/core/utils/otp_extractor.dart';
import 'package:sms_manager/data/sources/contacts_source.dart';
import 'package:sms_manager/data/sources/sms_source.dart';
import 'package:sms_manager/data/sync/message_sync_service.dart';
import 'package:sms_manager/domain/entities/category_count.dart';
import 'package:sms_manager/domain/entities/message_entity.dart';
import 'package:sms_manager/domain/entities/sms_entity.dart';
import 'package:sms_manager/domain/repositories/message_repository.dart';
import 'package:sms_manager/features/home/presentation/pages/home_page.dart';
import 'package:sms_manager/features/inbox/presentation/widgets/message_tile.dart';
import 'package:sms_manager/features/insights/presentation/pages/insights_page.dart';
import 'package:sms_manager/features/shell/presentation/pages/app_shell.dart';
import 'package:sms_manager/features/splash/presentation/pages/splash_page.dart';

class _DeniedPermissionService implements IPermissionService {
  const _DeniedPermissionService();

  @override
  Future<bool> hasRequiredPermissions() async => false;

  @override
  Future<AppPermissionStatus> requestRequiredPermissions() async =>
      AppPermissionStatus.denied;

  @override
  Future<AppPermissionStatus> requestNotificationPermission() async =>
      AppPermissionStatus.denied;

  @override
  Future<bool> openAppSettingsScreen() async => true;
}

class _EmptySmsSource implements SmsSource {
  const _EmptySmsSource();

  @override
  Future<List<SmsEntity>> readInbox({
    int? afterSmsId,
    int? beforeSmsId,
    DateTime? minDate,
    int limit = 100,
  }) async =>
      const [];

  @override
  Future<List<SmsEntity>> readSent({
    int? afterSmsId,
    int? beforeSmsId,
    DateTime? minDate,
    int limit = 100,
  }) async =>
      const [];

  @override
  Future<bool> dialNumber(String phoneNumber) async => true;

  @override
  Future<int> getInboxCount() async => 0;

  @override
  Future<int?> findRecentSmsId({
    required String address,
    required String body,
    DateTime? minDate,
  }) async =>
      null;
}

class _EmptyContactsSource extends ContactsSource {
  const _EmptyContactsSource();

  @override
  Future<Set<String>> getNormalizedNumbers() async => const {};

  @override
  Future<Map<String, String>> getContactNamesByPhone() async => const {};
}

class _FakeUiRepository implements IMessageRepository {
  _FakeUiRepository(this._messages);

  final List<MessageEntity> _messages;
  final StreamController<void> _changes = StreamController<void>.broadcast();

  void dispose() {
    _changes.close();
  }

  @override
  Future<int?> getLatestSmsId({bool isOutgoing = false}) async => null;

  @override
  Future<List<MessageEntity>> getBankMessagesNeedingBackfill() async => const [];

  @override
  Stream<Map<String, CategoryCount>> watchCategoryCounts({int? simSlot}) async* {
    Map<String, CategoryCount> compute() {
      final filtered = simSlot == null
          ? _messages
          : _messages.where((m) => m.simSlot == simSlot);
      final map = <String, CategoryCount>{};
      for (final msg in filtered) {
        final cur = map[msg.primaryCategory] ?? CategoryCount.zero;
        map[msg.primaryCategory] = CategoryCount(
          total: cur.total + 1,
          unread: cur.unread + (msg.isRead ? 0 : 1),
        );
      }
      return map;
    }

    yield compute();
    await for (final _ in _changes.stream) {
      yield compute();
    }
  }

  @override
  Stream<List<String>> watchDistinctBanks({
    int? simSlot,
    bool onlyWithFinancialData = false,
  }) async* {
    final banks = _messages
        .where(
          (m) =>
              m.primaryCategory == 'bank' &&
              (simSlot == null || m.simSlot == simSlot) &&
              m.bankName != null &&
              (!onlyWithFinancialData ||
                  (m.amountRial != null && m.amountRial! > 0 && m.txType != null) ||
                  m.balanceRial != null),
        )
        .map((m) => m.bankName!)
        .toSet()
        .toList();
    yield banks;
  }

  @override
  Stream<List<MessageEntity>> watchBankBalanceMessages({
    int? simSlot,
    String? bankName,
  }) async* {
    yield _messages
        .where(
          (m) =>
              m.primaryCategory == 'bank' &&
              m.balanceRial != null &&
              (simSlot == null || m.simSlot == simSlot) &&
              (bankName == null || m.bankName == bankName),
        )
        .toList();
  }

  @override
  Stream<List<MessageEntity>> watchBankTransactions({
    int? simSlot,
    String? bankName,
    DateTime? startDate,
    DateTime? endDate,
  }) async* {
    yield _messages
        .where(
          (m) =>
              m.primaryCategory == 'bank' &&
              (simSlot == null || m.simSlot == simSlot) &&
              (bankName == null || m.bankName == bankName) &&
              (startDate == null || !m.date.isBefore(startDate)) &&
              (endDate == null || !m.date.isAfter(endDate)),
        )
        .toList();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Design System & Accessibility Foundations', () {
    test('AppTheme registers Trust Navy light/dark palettes and semantic tokens', () {
      final lightSemantic = AppTheme.light.extension<AppSemanticColors>();
      final darkSemantic = AppTheme.dark.extension<AppSemanticColors>();

      expect(lightSemantic, isNotNull);
      expect(darkSemantic, isNotNull);
      expect(AppTheme.light.scaffoldBackgroundColor, AppColors.lightBackground);
      expect(AppTheme.dark.scaffoldBackgroundColor, AppColors.darkBackground);

      // Bill category accent was fixed from pale yellow (#FDD835) to readable amber.
      final readableBillLight = AppSemanticColors.readableAccent(
        AppColors.bill,
        Brightness.light,
      );
      expect(readableBillLight.computeLuminance(), lessThan(0.25));

      final tabStyle = AppTextStyles.tabular(AppTextStyles.textTheme.bodyMedium);
      expect(tabStyle.fontFeatures, contains(const FontFeature.tabularFigures()));
    });

    test('extractOtpCode extracts Persian & ASCII codes while ignoring card masks & amounts', () {
      expect(extractOtpCode('کد تایید شما: ۴۸۲۹۱۲'), '482912');
      expect(extractOtpCode('Your login OTP is 930124.'), '930124');
      expect(
        extractOtpCode('بانک ملت\nبرداشت 150,000 ریال از کارت *4532'),
        isNull,
      );
    });
  });

  group('Phase 2 & 3 Redesigned Widgets', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets('HomePage renders hero summary, SIM pills, no dead tune icon, and accessible Edit Order mode', (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final repo = _FakeUiRepository([
        MessageEntity(
          smsId: 1,
          address: 'BANK',
          normalizedAddress: 'BANK',
          body: 'واریز 100,000 ریال',
          date: DateTime(2026, 12, 1),
          isRead: false,
          simSlot: 1,
          primaryCategory: 'bank',
        ),
        MessageEntity(
          smsId: 2,
          address: 'SNAPP',
          normalizedAddress: 'SNAPP',
          body: 'کد تخفیف ۵۰ درصدی: OFF50',
          date: DateTime(2026, 12, 1),
          isRead: false,
          simSlot: 2,
          primaryCategory: 'discount',
        ),
      ]);
      addTearDown(repo.dispose);

      final sync = MessageSyncService(
        smsSource: const _EmptySmsSource(),
        contactsSource: const _EmptyContactsSource(),
        messageRepository: repo,
      );
      final orderService = CategoryOrderService();
      await orderService.load();
      final initialFirst = orderService.loadOrder().first;

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.25)),
          child: MaterialApp(
            theme: AppTheme.light,
            locale: const Locale('fa'),
            supportedLocales: LocaleController.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: HomePage(
              repository: repo,
              syncService: sync,
              categoryOrderService: orderService,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Dead tune icon button was removed from HomeSearchBar.
      expect(find.byIcon(Icons.tune), findsNothing);
      expect(find.byIcon(Icons.tune_rounded), findsNothing);
      // Hero summary shows unread/total counts without shortcut pill.
      expect(find.text('خوانده‌نشده'), findsOneWidget);
      expect(find.text('کل پیام‌ها'), findsOneWidget);
      expect(find.textContaining('کد تخفیف'), findsNothing);
      expect(find.textContaining('کدهای تأیید'), findsNothing);

      // Toggle Edit Order mode and move first card down using single-tap accessible button.
      await tester.tap(find.byTooltip('ویرایش ترتیب پوشه‌ها'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('دکمه‌های بالا/پایین'),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('انتقال به پایین').first);
      await tester.pumpAndSettle();
      expect(orderService.loadOrder().first, isNot(equals(initialFirst)));
    });

    testWidgets('MessageTile shows 1-tap OTP copy pill and copies ASCII digits to clipboard', (tester) async {
      String? copiedClipboardText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copiedClipboardText =
              (call.arguments as Map<dynamic, dynamic>)['text'] as String?;
        }
        return null;
      });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );

      final otpMsg = MessageEntity(
        smsId: 42,
        address: 'Vandar',
        normalizedAddress: 'Vandar',
        body: 'کد تایید ورود شما: ۴۸۲۹۱۲',
        date: DateTime(2026, 12, 3, 12, 0),
        isRead: false,
        simSlot: 1,
        primaryCategory: 'otp',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('fa'),
          supportedLocales: LocaleController.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: MessageTile(message: otpMsg),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('کپی کد: ۴۸۲۹۱۲'), findsOneWidget);
      await tester.tap(find.text('کپی کد: ۴۸۲۹۱۲'));
      await tester.pumpAndSettle();

      expect(copiedClipboardText, '482912');
      expect(find.text('کد ۴۸۲۹۱۲ در حافظه کپی شد'), findsOneWidget);
    });

    testWidgets('InsightsPage renders Hero BalanceCard, Chart, and SliverList cleanly on 360px Dark Mode with reduced motion', (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final now = DateTime.now();
      final repo = _FakeUiRepository([
        MessageEntity(
          smsId: 101,
          address: 'BANKMELLAT',
          normalizedAddress: 'BANKMELLAT',
          body: 'بانک ملت واریز 5,000,000 ریال مانده 12,000,000 ریال',
          date: now.subtract(const Duration(days: 2)),
          isRead: true,
          simSlot: 1,
          primaryCategory: 'bank',
          bankName: 'بانک ملت',
          amountRial: 5000000,
          balanceRial: 12000000,
          txType: TransactionType.credit,
          cardTail: '4532',
        ),
      ]);
      addTearDown(repo.dispose);

      final sync = MessageSyncService(
        smsSource: const _EmptySmsSource(),
        contactsSource: const _EmptyContactsSource(),
        messageRepository: repo,
      );

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            theme: AppTheme.dark,
            locale: const Locale('fa'),
            supportedLocales: LocaleController.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: InsightsPage(repository: repo, syncService: sync),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('مجموع کل موجودی بانک‌ها'), findsOneWidget);
      expect(find.text('تراکنش‌های بانکی (۱)'), findsOneWidget);
      expect(find.text('تومان'), findsNothing);
      expect(find.text('ریال'), findsNothing);
      expect(find.textContaining('تومان'), findsWidgets);
      expect(find.text('واریز'), findsWidgets);
      expect(find.text('برداشت'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'InsightsPage hides non-deposit/non-withdrawal bank messages from Transactions list',
        (tester) async {
      final now = DateTime.now();
      final repo = _FakeUiRepository([
        MessageEntity(
          smsId: 201,
          address: 'BANKMELLAT',
          normalizedAddress: 'BANKMELLAT',
          body: 'بانک ملت برداشت 1,000,000 ریال *4532 مانده 8,000,000 ریال',
          date: now.subtract(const Duration(days: 1)),
          isRead: true,
          primaryCategory: 'bank',
          bankName: 'بانک ملت',
          amountRial: 1000000,
          balanceRial: 8000000,
          txType: TransactionType.debit,
          cardTail: '4532',
        ),
        MessageEntity(
          smsId: 202,
          address: 'BANKMELLAT',
          normalizedAddress: 'BANKMELLAT',
          body: 'بانک ملت مانده حساب *4532: 8,500,000 ریال',
          date: now,
          isRead: true,
          primaryCategory: 'bank',
          bankName: 'بانک ملت',
          balanceRial: 8500000,
          cardTail: '4532',
        ),
        MessageEntity(
          smsId: 203,
          address: '985000',
          normalizedAddress: '985000',
          body: 'اطلاعیه غیرمالی بانکی بدون مبلغ',
          date: now,
          isRead: true,
          primaryCategory: 'bank',
          bankName: 'بانک ملت',
        ),
      ]);
      addTearDown(repo.dispose);

      final sync = MessageSyncService(
        smsSource: const _EmptySmsSource(),
        contactsSource: const _EmptyContactsSource(),
        messageRepository: repo,
      );

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            theme: AppTheme.light,
            locale: const Locale('fa'),
            supportedLocales: LocaleController.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: InsightsPage(repository: repo, syncService: sync),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('تراکنش‌های بانکی (۱)'), findsOneWidget);
      expect(find.text('اطلاع‌رسانی بانکی'), findsNothing);
      expect(find.textContaining('اطلاعیه غیرمالی'), findsNothing);
      expect(find.textContaining('۸۵۰,۰۰۰ تومان'), findsWidgets);
    });

    testWidgets('AppShell uses Option 3 gliding top indicator + pulse animation on tap without NavigationBar or page transition', (tester) async {
      final router = GoRouter(
        initialLocation: '/home',
        routes: [
          ShellRoute(
            builder: (context, state, child) => AppShell(child: child),
            routes: [
              GoRoute(
                path: '/home',
                pageBuilder: (_, _) => const NoTransitionPage(
                  child: Center(child: Text('TAB_HOME')),
                ),
              ),
              GoRoute(
                path: '/insights',
                pageBuilder: (_, _) => const NoTransitionPage(
                  child: Center(child: Text('TAB_INSIGHTS')),
                ),
              ),
              GoRoute(
                path: '/discounts',
                pageBuilder: (_, _) => const NoTransitionPage(
                  child: Center(child: Text('TAB_DISCOUNTS')),
                ),
              ),
              GoRoute(
                path: '/settings',
                pageBuilder: (_, _) => const NoTransitionPage(
                  child: Center(child: Text('TAB_SETTINGS')),
                ),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        MaterialApp.router(
          theme: AppTheme.light,
          locale: const Locale('fa'),
          supportedLocales: LocaleController.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          routerConfig: router,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('TAB_HOME'), findsOneWidget);
      expect(find.byType(AnimatedPositionedDirectional), findsOneWidget);

      final initialStart = tester
          .widget<AnimatedPositionedDirectional>(
            find.byType(AnimatedPositionedDirectional),
          )
          .start!;

      await tester.tap(find.text('تراکنش‌ها'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pumpAndSettle();

      expect(find.text('TAB_INSIGHTS'), findsOneWidget);
      final insightsStart = tester
          .widget<AnimatedPositionedDirectional>(
            find.byType(AnimatedPositionedDirectional),
          )
          .start!;
      expect(insightsStart, greaterThan(initialStart));

      await tester.tap(find.text('تخفیفات'));
      await tester.pumpAndSettle();
      expect(find.text('TAB_DISCOUNTS'), findsOneWidget);
      final discountsStart = tester
          .widget<AnimatedPositionedDirectional>(
            find.byType(AnimatedPositionedDirectional),
          )
          .start!;
      expect(discountsStart, greaterThan(insightsStart));

      await tester.tap(find.text('تنظیمات'));
      await tester.pumpAndSettle();

      expect(find.text('TAB_SETTINGS'), findsOneWidget);
      final settingsStart = tester
          .widget<AnimatedPositionedDirectional>(
            find.byType(AnimatedPositionedDirectional),
          )
          .start!;
      expect(settingsStart, greaterThan(discountsStart));
      expect(tester.takeException(), isNull);
    });

    testWidgets('SplashPage loads custom Chida app_logo asset cleanly', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('fa'),
          supportedLocales: LocaleController.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const SplashPage(
            permissionService: _DeniedPermissionService(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();

      expect(find.byType(Image), findsOneWidget);
      expect(find.text('مدیریت پیامک'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
