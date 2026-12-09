import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sms_manager/core/utils/debug_discount_sms_seeder.dart';
import 'package:sms_manager/core/utils/jalali_date.dart';
import 'package:sms_manager/data/sources/contacts_source.dart';
import 'package:sms_manager/data/sources/sms_source.dart';
import 'package:sms_manager/data/sync/message_sync_service.dart';
import 'package:sms_manager/domain/classifier/discount_expiry_parser.dart';
import 'package:sms_manager/domain/entities/message_entity.dart';
import 'package:sms_manager/domain/repositories/message_repository.dart';
import 'package:sms_manager/features/category/presentation/pages/category_page.dart';
import 'package:sms_manager/features/inbox/presentation/widgets/message_tile.dart';

class _FakeMessageRepository implements IMessageRepository {
  _FakeMessageRepository(this.messages);

  final List<MessageEntity> messages;

  @override
  Future<void> upsertMessages(List<MessageEntity> incoming) async {
    messages
      ..clear()
      ..addAll(incoming);
  }

  @override
  Stream<List<MessageEntity>> watchByCategory(
    String categoryId, {
    int? simSlot,
    String? bankName,
    String? searchQuery,
  }) {
    final filtered = messages.where((m) {
      if (simSlot != null && m.simSlot != simSlot) return false;
      if (searchQuery != null && searchQuery.isNotEmpty) {
        return m.body.contains(searchQuery) || m.address.contains(searchQuery);
      }
      return true;
    }).toList();
    return Stream.value(filtered);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSmsSource implements SmsSource {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const parser = DiscountExpiryParser();
  // 2026-11-28 corresponds to Jalali 1405/09/07.
  final now = DateTime(2026, 11, 28, 18, 0);

  group('DiscountExpiryParser', () {
    test('parses full and short numeric Jalali dates', () {
      final expired = parser.parse(
        body: 'کد تخفیف ۵۰٪ ویژه تا تاریخ ۱۴۰۵/۰۹/۰۱',
        receivedAt: DateTime(2026, 11, 20),
      );
      expect(expired.hasExpiry, isTrue);
      expect(expired.jalaliExpiry, const JalaliDate(1405, 9, 1));
      expect(expired.isExpiredAt(now), isTrue);

      final active = parser.parse(
        body: 'بن تخفیف تا 05/09/15 معتبر است',
        receivedAt: DateTime(2026, 11, 20),
      );
      expect(active.hasExpiry, isTrue);
      expect(active.jalaliExpiry, const JalaliDate(1405, 9, 15));
      expect(active.isExpiredAt(now), isFalse);
    });

    test('prefers the end date when a range is present', () {
      final range = parser.parse(
        body: 'جشنواره پاییزه از 1405/09/01 تا 1405/09/10 کد: OFF20',
        receivedAt: DateTime(2026, 11, 20),
      );
      expect(range.jalaliExpiry, const JalaliDate(1405, 9, 10));
      expect(range.isExpiredAt(now), isFalse);
    });

    test('parses Persian month-name dates and end-of-month expressions', () {
      final pastNamed = parser.parse(
        body: '۳۰ درصد تخفیف فقط تا ۵ آذر',
        receivedAt: DateTime(2026, 11, 22),
      );
      expect(pastNamed.jalaliExpiry, const JalaliDate(1405, 9, 5));
      expect(pastNamed.isExpiredAt(now), isTrue);

      final endOfMonth = parser.parse(
        body: 'اعتبار کد تخفیف تا پایان آذر ۱۴۰۵',
        receivedAt: DateTime(2026, 11, 22),
      );
      expect(endOfMonth.jalaliExpiry, const JalaliDate(1405, 9, 30));
      expect(endOfMonth.isExpiredAt(now), isFalse);
    });

    test('handles Jalali year rollover from Esfand to Farvardin', () {
      final esfandReceived = const JalaliDate(1404, 12, 25).toDateTime();
      final rollover = parser.parse(
        body: 'عیدی تخفیف ویژه تا ۱۰ فروردین',
        receivedAt: esfandReceived,
      );
      expect(rollover.jalaliExpiry, const JalaliDate(1405, 1, 10));
    });

    test('parses relative expiries anchored to message received date', () {
      final twentyFourHours = parser.parse(
        body: 'کد تخفیف ۵۰ تومانی فقط تا ۲۴ ساعت معتبر است',
        receivedAt: DateTime(2026, 11, 26, 12, 0),
      );
      expect(twentyFourHours.expiresAt, DateTime(2026, 11, 27, 12, 0));
      expect(twentyFourHours.isExpiredAt(now), isTrue);

      final threeDays = parser.parse(
        body: 'مهلت استفاده از بن خرید ۳ روز می‌باشد',
        receivedAt: DateTime(2026, 11, 27, 10, 0),
      );
      expect(threeDays.isExpiredAt(now), isFalse);

      final tonight = parser.parse(
        body: 'تخفیف ویژه فقط تا پایان امشب',
        receivedAt: DateTime(2026, 11, 27, 15, 0),
      );
      expect(tonight.isExpiredAt(now), isTrue);

      final oneWeek = parser.parse(
        body: 'کد تخفیف تا یک هفته فعال است',
        receivedAt: DateTime(2026, 11, 25, 10, 0),
      );
      expect(oneWeek.isExpiredAt(now), isFalse);

      final colloquialRemaining = parser.parse(
        body: 'بیمه شخص ثالث شما تنها ۵ روز دیگه اعتبار داره!',
        receivedAt: DateTime(2026, 11, 26, 10, 0),
      );
      expect(colloquialRemaining.hasExpiry, isTrue);
      expect(colloquialRemaining.isExpiredAt(now), isFalse);

      final colloquialHoursGone = parser.parse(
        body: 'فقط 24 ساعت مونده!',
        receivedAt: DateTime(2026, 11, 26, 12, 0),
      );
      expect(colloquialHoursGone.hasExpiry, isTrue);
      expect(colloquialHoursGone.isExpiredAt(now), isTrue);
    });

    test('treats messages without expiry or unrelated 24h mentions as active',
        () {
      final noExpiry = parser.parse(
        body: 'کد تخفیف ۳۰٪ برای خرید اول: WELCOME30 پشتیبانی ۲۴ ساعته',
        receivedAt: DateTime(2026, 10, 1),
      );
      expect(noExpiry.hasExpiry, isFalse);
      expect(noExpiry.isExpiredAt(now), isFalse);
    });
  });

  group('Discount CategoryPage', () {
    testWidgets('shows filter counts, dims expired tiles, and filters correctly',
        (tester) async {
      final repo = _FakeMessageRepository([
        MessageEntity(
          smsId: 1,
          address: 'Digikala',
          normalizedAddress: 'digikala',
          body: 'کد تخفیف ۵۰٪ تا 1405/09/01',
          date: DateTime(2026, 11, 20),
          isRead: false,
          primaryCategory: 'discount',
        ),
        MessageEntity(
          smsId: 2,
          address: 'SnappFood',
          normalizedAddress: 'snappfood',
          body: 'تخفیف ویژه تا ۱۵ آذر',
          date: DateTime(2026, 11, 25),
          isRead: false,
          primaryCategory: 'discount',
        ),
        MessageEntity(
          smsId: 3,
          address: 'Tapsi',
          normalizedAddress: 'tapsi',
          body: 'کد تخفیف سفر بدون محدودیت زمانی',
          date: DateTime(2026, 11, 10),
          isRead: true,
          primaryCategory: 'discount',
        ),
      ]);

      final syncService = MessageSyncService(
        smsSource: _FakeSmsSource(),
        contactsSource: const ContactsSource(),
        messageRepository: repo,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: CategoryPage(
              categoryId: 'discount',
              repository: repo,
              syncService: syncService,
              nowProvider: () => now,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Filter chips show live counts: 3 total, 2 active (1 dated + 1 undated), 1 expired.
      expect(find.text('همه (۳)'), findsOneWidget);
      expect(find.text('فعال (۲)'), findsOneWidget);
      expect(find.text('منقضی شده (۱)'), findsOneWidget);

      // Expired tile is dimmed with badge; active dated tile shows valid-until badge.
      expect(find.text('منقضی شده • ۱۴۰۵/۰۹/۰۱'), findsOneWidget);
      expect(find.text('معتبر تا ۱۴۰۵/۰۹/۱۵'), findsOneWidget);

      final tilesAll = tester.widgetList<MessageTile>(find.byType(MessageTile)).toList();
      expect(tilesAll.length, 3);
      expect(tilesAll.where((t) => t.isDimmed).length, 1);
      expect(tilesAll.firstWhere((t) => t.message.smsId == 1).isDimmed, isTrue);
      expect(tilesAll.firstWhere((t) => t.message.smsId == 3).isDimmed, isFalse);

      // Switch to Expired filter.
      await tester.tap(find.text('منقضی شده (۱)'));
      await tester.pumpAndSettle();
      expect(find.byType(MessageTile), findsOneWidget);
      expect(find.text('Digikala'), findsOneWidget);
      expect(find.text('SnappFood'), findsNothing);

      // Switch to Active filter.
      await tester.tap(find.text('فعال (۲)'));
      await tester.pumpAndSettle();
      expect(find.byType(MessageTile), findsNWidgets(2));
      expect(find.text('SnappFood'), findsOneWidget);
      expect(find.text('Tapsi'), findsOneWidget);
      expect(find.text('Digikala'), findsNothing);
    });

    test('DebugDiscountSmsSeeder generates 5 expired and 5 active messages',
        () async {
      final repo = _FakeMessageRepository([]);
      final seeder = DebugDiscountSmsSeeder(repository: repo);

      final count = await seeder.seedSampleDiscountData(now: now);

      expect(count, 10);
      expect(repo.messages.length, 10);
      final expiredCount = repo.messages
          .where(
            (m) => parser
                .parse(body: m.body, receivedAt: m.date)
                .isExpiredAt(now),
          )
          .length;
      expect(expiredCount, 5);
    });
  });
}
