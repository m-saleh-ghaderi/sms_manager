import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sms_manager/core/localization/app_localizations.dart';
import 'package:sms_manager/core/localization/locale_controller.dart';
import 'package:sms_manager/core/theme/app_theme.dart';
import 'package:sms_manager/data/sources/contacts_source.dart';
import 'package:sms_manager/data/sources/sms_source.dart';
import 'package:sms_manager/data/sync/message_sync_service.dart';
import 'package:sms_manager/domain/classifier/discount_offer_extractor.dart';
import 'package:sms_manager/domain/classifier/message_classifier.dart';
import 'package:sms_manager/domain/entities/message_entity.dart';
import 'package:sms_manager/domain/entities/sms_entity.dart';
import 'package:sms_manager/domain/repositories/message_repository.dart';
import 'package:sms_manager/features/discounts/presentation/pages/discounts_page.dart';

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
  Future<int> getInboxCount() async => 0;

  @override
  Future<int?> findRecentSmsId({
    required String address,
    required String body,
    DateTime? minDate,
  }) async =>
      null;

  @override
  Future<bool> dialNumber(String phoneNumber) async => true;
}

class _EmptyContactsSource extends ContactsSource {
  const _EmptyContactsSource();

  @override
  Future<Set<String>> getNormalizedNumbers() async => const {};

  @override
  Future<Map<String, String>> getContactNamesByPhone() async => const {};
}

class _FakeDiscountRepository implements IMessageRepository {
  _FakeDiscountRepository(this._messages);

  final List<MessageEntity> _messages;
  final _controller = StreamController<List<MessageEntity>>.broadcast();

  void dispose() => _controller.close();

  @override
  Stream<List<MessageEntity>> watchByCategory(
    String categoryId, {
    int? simSlot,
    String? bankName,
    String? searchQuery,
  }) async* {
    yield _messages
        .where(
          (m) =>
              m.primaryCategory == categoryId &&
              (simSlot == null || m.simSlot == simSlot),
        )
        .toList();
    yield* _controller.stream;
  }

  @override
  Future<void> markAsRead(int smsId) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final now = DateTime(2026, 12, 9, 12, 0); // 1405/09/18
  const extractor = DiscountOfferExtractor();
  const classifier = MessageClassifier();

  group('DiscountOfferExtractor & Classifier', () {
    test('classifies Toman-amount and code discounts accurately', () {
      final res = classifier.classify(
        body: 'اسنپ: ۵۰ هزار تومان تخفیف سفر اول کد: SNAPP50',
        senderAddress: 'Snapp',
      );
      expect(res.categoryId, 'discount');
    });

    test('extracts brand, topic, promo code, value badge, and non-opt-out URL',
        () {
      final snappBimehMsg = MessageEntity(
        smsId: 1,
        address: '98500030656',
        normalizedAddress: '98500030656',
        body:
            'برای تمدید بیمه‌ات فقط ۵ روز فرصت داری\nاسنپ‌بیمه با تخفیف قسطی کنارته!\nکد تخفیف: NT9K\nلینک خرید:\nl.snpy.ir/5jcdi',
        date: now.subtract(const Duration(days: 1)),
        isRead: false,
        simSlot: 1,
        primaryCategory: 'discount',
      );
      final snappOffer = extractor.extract(snappBimehMsg, now: now);
      expect(snappOffer.brandName, 'اسنپ‌بیمه');
      expect(snappOffer.topic, DiscountTopic.insurance);
      expect(snappOffer.promoCode, 'NT9K');
      expect(snappOffer.actionUrl, 'https://l.snpy.ir/5jcdi');
      expect(snappOffer.isActive, isTrue);

      final azkiMsg = MessageEntity(
        smsId: 2,
        address: 'azki',
        normalizedAddress: 'azki',
        body:
            'تمدید بیمه شخص ثالث ازکی با ۴۰٪ تخفیف\nhttps://w.azki.com/UpmJOG\nلغو 11l.eu/1',
        date: now.subtract(const Duration(days: 2)),
        isRead: true,
        simSlot: 2,
        primaryCategory: 'discount',
      );
      final azkiOffer = extractor.extract(azkiMsg, now: now);
      expect(azkiOffer.brandName, 'ازکی');
      expect(azkiOffer.topic, DiscountTopic.insurance);
      expect(azkiOffer.discountValueLabel, '۴۰٪ تخفیف');
      // Must skip opt-out link 11l.eu/1 and pick the Azki shopping link.
      expect(azkiOffer.actionUrl, 'https://w.azki.com/UpmJOG');

      final maktabMsg = MessageEntity(
        smsId: 3,
        address: '9890001638',
        normalizedAddress: '9890001638',
        body:
            'تخفیف ۸۲% خرید اشتراک یکساله مکتب‌خونه!\nکد: ST-8E80H8TW\nتا فردا\nweurl.co/OpfzN2\nلغو۱۱',
        date: now.subtract(const Duration(hours: 6)),
        isRead: false,
        primaryCategory: 'discount',
      );
      final maktabOffer = extractor.extract(maktabMsg, now: now);
      expect(maktabOffer.brandName, 'مکتب‌خونه');
      expect(maktabOffer.topic, DiscountTopic.digital);
      expect(maktabOffer.promoCode, 'ST-8E80H8TW');
      expect(maktabOffer.discountValueLabel, '۸۲٪ تخفیف');
      expect(maktabOffer.actionUrl, 'https://weurl.co/OpfzN2');
      expect(maktabOffer.isActive, isTrue);
      expect(maktabOffer.isExpiringSoon, isTrue);
    });

    test('marks expired offers and >30-day undated offers as inactive', () {
      final expiredDated = MessageEntity(
        smsId: 10,
        address: 'Digikala',
        normalizedAddress: 'digikala',
        body: 'دیجی‌کالا: ۵۰٪ تخفیف کد: OLD50 تا 1405/09/10',
        date: now.subtract(const Duration(days: 15)),
        isRead: true,
        primaryCategory: 'discount',
      );
      expect(extractor.extract(expiredDated, now: now).isActive, isFalse);

      final staleUndated = MessageEntity(
        smsId: 11,
        address: 'Snapp',
        normalizedAddress: 'snapp',
        body: 'اسنپ: ۳۰٪ تخفیف ویژه کد: STALE30',
        date: now.subtract(const Duration(days: 35)),
        isRead: true,
        primaryCategory: 'discount',
      );
      expect(extractor.extract(staleUndated, now: now).isActive, isFalse);

      final recentUndated = MessageEntity(
        smsId: 12,
        address: 'SnappFood',
        normalizedAddress: 'snappfood',
        body: 'اسنپ‌فود: ۸۰ هزار تومان تخفیف کد: FOOD80',
        date: now.subtract(const Duration(days: 10)),
        isRead: true,
        primaryCategory: 'discount',
      );
      final recentOffer = extractor.extract(recentUndated, now: now);
      expect(recentOffer.isActive, isTrue);
      expect(recentOffer.discountValueLabel, '۸۰ هزار تومان');
    });
  });

  group('DiscountsPage widget flows', () {
    testWidgets(
        'renders active brand cards only, filters by topic/brand/search, copies code, and opens link cleanly on 360px Dark Mode',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      String? copiedText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copiedText =
              (call.arguments as Map<dynamic, dynamic>)['text'] as String?;
        }
        return null;
      });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );

      final openedUrls = <String>[];

      final repo = _FakeDiscountRepository([
        MessageEntity(
          smsId: 1,
          address: 'Digikala',
          normalizedAddress: 'digikala',
          body: 'دیجی‌کالا: ۵۰٪ تخفیف ویژه تا 1405/09/01 کد: EXPIRED50',
          date: now.subtract(const Duration(days: 20)),
          isRead: true,
          primaryCategory: 'discount',
        ),
        MessageEntity(
          smsId: 2,
          address: 'Snapp',
          normalizedAddress: 'snapp',
          body: 'اسنپ: ۳۰٪ تخفیف کد: OLD30',
          date: now.subtract(const Duration(days: 40)),
          isRead: true,
          primaryCategory: 'discount',
        ),
        MessageEntity(
          smsId: 3,
          address: '98500030656',
          normalizedAddress: '98500030656',
          body:
              'اسنپ‌بیمه: ۳۰٪ تخفیف بیمه شخص ثالث فقط ۲ روز دیگه کد تخفیف: NT9K\nl.snpy.ir/5jcdi',
          date: now.subtract(const Duration(days: 1)),
          isRead: false,
          simSlot: 1,
          primaryCategory: 'discount',
        ),
        MessageEntity(
          smsId: 4,
          address: 'Digikala',
          normalizedAddress: 'digikala',
          body: 'دیجی‌کالا: ۲۰٪ تخفیف خرید آنلاین تا پایان آذر ۱۴۰۵ کد: DIGI20',
          date: now.subtract(const Duration(days: 2)),
          isRead: false,
          simSlot: 2,
          primaryCategory: 'discount',
        ),
        MessageEntity(
          smsId: 5,
          address: 'SnappFood',
          normalizedAddress: 'snappfood',
          body: 'اسنپ‌فود: ۱۰۰ هزار تومان تخفیف سفارش غذا',
          date: now.subtract(const Duration(days: 3)),
          isRead: true,
          simSlot: 1,
          primaryCategory: 'discount',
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
            home: DiscountsPage(
              repository: repo,
              syncService: sync,
              nowProvider: () => now,
              onOpenUrl: (url) async {
                openedUrls.add(url);
                return true;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Only the 3 active discounts appear; expired (#1) and >30d undated (#2) stay hidden.
      expect(find.text('۳ تخفیف فعال در پیامک‌ها'), findsOneWidget);
      expect(find.text('کپی کد: EXPIRED50'), findsNothing);
      expect(find.text('کپی کد: OLD30'), findsNothing);
      expect(find.text('کپی کد: NT9K'), findsOneWidget);
      expect(find.text('کپی کد: DIGI20'), findsOneWidget);

      // Copy code directly from card.
      await tester.tap(find.text('کپی کد: NT9K'));
      await tester.pump();
      expect(copiedText, 'NT9K');

      // Open purchase URL directly from card.
      await tester.tap(find.text('مشاهده / خرید'));
      await tester.pump();
      expect(openedUrls, ['https://l.snpy.ir/5jcdi']);

      // Topic filter: بیمه -> hides Digikala & SnappFood.
      final insuranceChip = find.text('بیمه (۱)');
      await tester.ensureVisible(insuranceChip);
      await tester.pumpAndSettle();
      await tester.tap(insuranceChip);
      await tester.pumpAndSettle();
      expect(find.text('کپی کد: NT9K'), findsOneWidget);
      expect(find.text('کپی کد: DIGI20'), findsNothing);

      // Clear topic filter back to همه موضوعات, then search by code.
      final allTopicsChip = find.text('همه موضوعات');
      await tester.ensureVisible(allTopicsChip);
      await tester.pumpAndSettle();
      await tester.tap(allTopicsChip);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'DIGI20');
      await tester.pumpAndSettle();
      expect(find.text('کپی کد: DIGI20'), findsOneWidget);
      expect(find.text('کپی کد: NT9K'), findsNothing);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 5));
    });
  });
}
