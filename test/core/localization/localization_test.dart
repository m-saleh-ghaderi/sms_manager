import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sms_manager/core/localization/app_localizations.dart';
import 'package:sms_manager/core/localization/locale_controller.dart';
import 'package:sms_manager/core/theme/theme_controller.dart';
import 'package:sms_manager/core/utils/currency_formatter.dart';
import 'package:sms_manager/core/utils/digit_formatter.dart';
import 'package:sms_manager/core/utils/jalali_date.dart';
import 'package:sms_manager/core/widgets/bank_filter_strip.dart';
import 'package:sms_manager/features/settings/presentation/pages/settings_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('digit_formatter', () {
    test('toPersianDigits converts ASCII and Arabic digits while preserving Latin text', () {
      expect(toPersianDigits('1405/09/13 10:45'), '۱۴۰۵/۰۹/۱۳ ۱۰:۴۵');
      expect(toPersianDigits('٠١٢٣٤٥٦٧٨٩'), '۰۱۲۳۴۵۶۷۸۹');
      expect(toPersianDigits('Code: OFF20% SIM 1'), 'Code: OFF۲۰% SIM ۱');
    });

    test('toEnglishDigits converts Persian and Arabic digits back to ASCII', () {
      expect(toEnglishDigits('۱۴۰۵/۰۹/۱۳'), '1405/09/13');
      expect(toEnglishDigits('٠١٢٣'), '0123');
    });

    test('localizeDigits respects isPersian flag', () {
      expect(localizeDigits('2 پیام', isPersian: true), '۲ پیام');
      expect(localizeDigits('۲ پیام', isPersian: false), '2 پیام');
    });
  });

  group('JalaliDate bilingual formatting', () {
    const sample = JalaliDate(1405, 9, 13);

    test('preserves Shamsi calendar in both languages with appropriate digits and months', () {
      expect(sample.formatNumeric(persianDigits: true), '۱۴۰۵/۰۹/۱۳');
      expect(sample.formatNumeric(persianDigits: false), '1405/09/13');

      expect(sample.localizedMonthName(isPersian: true), 'آذر');
      expect(sample.localizedMonthName(isPersian: false), 'Azar');

      expect(sample.formatWithMonthName(isPersian: true), '۱۳ آذر ۱۴۰۵');
      expect(sample.formatWithMonthName(isPersian: false), '13 Azar 1405');

      expect(sample.formatMonthYear(isPersian: true), 'آذر ۱۴۰۵');
      expect(sample.formatMonthYear(isPersian: false), 'Azar 1405');

      expect(JalaliDate.shortWeekdayNames.length, 7);
      expect(JalaliDate.englishShortWeekdayNames.length, 7);
    });
  });

  group('CurrencyFormatter bilingual formatting', () {
    test('formats Toman and Rial in Persian and English', () {
      expect(
        CurrencyFormatter.format(1500000, CurrencyUnit.toman, isPersian: true),
        '۱۵۰,۰۰۰ تومان',
      );
      expect(
        CurrencyFormatter.format(1500000, CurrencyUnit.toman, isPersian: false),
        '150,000 Toman',
      );
      expect(
        CurrencyFormatter.format(250000, CurrencyUnit.rial, isPersian: false),
        '250,000 Rial',
      );
    });

    test('formats compact chart amounts in Persian and English', () {
      // 20,000,000 Rial == 2,000,000 Toman
      expect(
        CurrencyFormatter.formatCompact(
          20000000,
          CurrencyUnit.toman,
          isPersian: true,
        ),
        '۲ م',
      );
      expect(
        CurrencyFormatter.formatCompact(
          20000000,
          CurrencyUnit.toman,
          isPersian: false,
        ),
        '2M',
      );
    });
  });

  group('AppLocalizations dictionaries', () {
    test('translates bank names, category names, and pin limit notice', () {
      expect(AppLocalizations.fa.bankName('بانک ملت'), 'بانک ملت');
      expect(AppLocalizations.en.bankName('بانک ملت'), 'Bank Mellat');
      expect(AppLocalizations.en.bankName('بلوبانک'), 'BluBank');

      expect(AppLocalizations.fa.categoryName('bank'), 'بانکی');
      expect(AppLocalizations.en.categoryName('bank'), 'Banking');

      expect(
        AppLocalizations.fa.pinLimitReached,
        'حداکثر ۲ پیام قابل پین کردن است',
      );
      expect(
        AppLocalizations.en.pinLimitReached,
        'Maximum 2 pinned items per folder',
      );
    });
  });

  group('LocaleController', () {
    const channel = MethodChannel('com.example.sms_manager/sms_test_locale');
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

    test('defaults to Persian, persists English, restores on reload, and notifies native', () async {
      final controller = LocaleController(channel: channel);
      expect(controller.locale, const Locale('fa'));
      expect(controller.isPersian, isTrue);

      await controller.load();
      expect(
        recordedCalls.last.method,
        'setAppLanguage',
      );
      expect(recordedCalls.last.arguments, {'language': 'fa'});

      await controller.setLocale(const Locale('en'));
      expect(controller.locale, const Locale('en'));
      expect(controller.isPersian, isFalse);
      expect(recordedCalls.last.arguments, {'language': 'en'});

      final reloaded = LocaleController(channel: channel);
      await reloaded.load();
      expect(reloaded.locale, const Locale('en'));
    });
  });

  group('Bilingual UI & Settings switching', () {
    testWidgets('switching language in SettingsPage updates UI and Directionality immediately', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final tempDir = Directory.systemTemp.createTempSync('sms_manager_l10n_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final themeController = ThemeController(
        initialMode: ThemeMode.light,
        directoryProvider: () async => tempDir,
      );
      final localeController = LocaleController(
        channel: const MethodChannel('com.example.sms_manager/sms_test_widget'),
      );

      await tester.pumpWidget(
        ListenableBuilder(
          listenable: Listenable.merge([themeController, localeController]),
          builder: (context, _) {
            return MaterialApp(
              locale: localeController.locale,
              supportedLocales: LocaleController.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: Column(
                children: [
                  const BankNameBadge(bankName: 'بانک ملت'),
                  Expanded(
                    child: SettingsPage(
                      themeController: themeController,
                      localeController: localeController,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      // Default Persian UI & RTL
      expect(find.text('تنظیمات'), findsOneWidget);
      expect(find.text('زبان برنامه'), findsOneWidget);
      expect(find.text('بانک ملت'), findsOneWidget);
      expect(
        Directionality.of(tester.element(find.text('تنظیمات'))),
        TextDirection.rtl,
      );

      // Open language picker sheet and choose English
      await tester.tap(find.text('زبان برنامه'));
      await tester.pumpAndSettle();
      expect(find.text('فارسی (پیش‌فرض)'), findsOneWidget);
      expect(find.text('English'), findsOneWidget);

      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();

      // Immediately switches to English & LTR without restart
      expect(localeController.locale, const Locale('en'));
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('App Language'), findsOneWidget);
      expect(find.text('Bank Mellat'), findsOneWidget);
      expect(
        Directionality.of(tester.element(find.text('Settings'))),
        TextDirection.ltr,
      );
    });
  });
}
