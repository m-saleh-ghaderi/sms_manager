import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sms_manager/core/localization/app_localizations.dart';
import 'package:sms_manager/core/localization/locale_controller.dart';
import 'package:sms_manager/core/theme/app_theme.dart';
import 'package:sms_manager/core/utils/jalali_date.dart';
import 'package:sms_manager/core/utils/phone_normalizer.dart';
import 'package:sms_manager/data/db/app_database.dart';
import 'package:sms_manager/data/repositories/drift_message_repository.dart';
import 'package:sms_manager/data/sources/contacts_source.dart';
import 'package:sms_manager/data/sources/sms_source.dart';
import 'package:sms_manager/data/sync/message_sync_service.dart';
import 'package:sms_manager/domain/entities/message_entity.dart';
import 'package:sms_manager/domain/entities/sms_entity.dart';
import 'package:sms_manager/features/insights/presentation/pages/insights_page.dart';

class _PaginatedMockSmsSource implements SmsSource {
  _PaginatedMockSmsSource({
    required this.inbox,
    required this.sent,
  });

  final List<SmsEntity> inbox;
  final List<SmsEntity> sent;

  int inboxHistoryQueries = 0;
  int sentHistoryQueries = 0;
  int? failInboxHistoryOnCall;

  @override
  Future<List<SmsEntity>> readInbox({
    int? afterSmsId,
    int? beforeSmsId,
    DateTime? minDate,
    int limit = 100,
  }) async {
    if (beforeSmsId != null || minDate != null) {
      inboxHistoryQueries++;
      if (failInboxHistoryOnCall != null &&
          inboxHistoryQueries == failInboxHistoryOnCall) {
        throw Exception('Simulated transient IPC read failure');
      }
    }
    return _query(
      inbox,
      afterSmsId: afterSmsId,
      beforeSmsId: beforeSmsId,
      minDate: minDate,
      limit: limit,
    );
  }

  @override
  Future<List<SmsEntity>> readSent({
    int? afterSmsId,
    int? beforeSmsId,
    DateTime? minDate,
    int limit = 100,
  }) async {
    if (beforeSmsId != null || minDate != null) {
      sentHistoryQueries++;
    }
    return _query(
      sent,
      afterSmsId: afterSmsId,
      beforeSmsId: beforeSmsId,
      minDate: minDate,
      limit: limit,
    );
  }

  List<SmsEntity> _query(
    List<SmsEntity> items, {
    int? afterSmsId,
    int? beforeSmsId,
    DateTime? minDate,
    required int limit,
  }) {
    final filtered = items.where((m) {
      if (afterSmsId != null && m.smsId <= afterSmsId) return false;
      if (beforeSmsId != null && m.smsId >= beforeSmsId) return false;
      if (minDate != null && m.date.isBefore(minDate)) return false;
      return true;
    }).toList();

    if (afterSmsId != null && beforeSmsId == null) {
      filtered.sort((a, b) => a.smsId.compareTo(b.smsId));
    } else {
      filtered.sort((a, b) => b.smsId.compareTo(a.smsId));
    }

    return filtered.take(limit).toList();
  }

  @override
  Future<int> getInboxCount() async => inbox.length;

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

class _FixedContactsSource extends ContactsSource {
  const _FixedContactsSource(this.numbers);

  final Set<String> numbers;

  @override
  Future<Set<String>> getNormalizedNumbers() async => numbers;

  @override
  Future<Map<String, String>> getContactNamesByPhone() async => const {};
}

void main() {
  // Reference date: 1405/09/18 (2026-12-09).
  final now = DateTime(2026, 12, 9, 12, 0);

  group('Historical Inbox + Sent chunked backfill', () {
    late AppDatabase db;
    late DriftMessageRepository repo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      repo = DriftMessageRepository(db);
      SharedPreferences.setMockInitialValues({});
    });

    tearDown(() async {
      await db.close();
    });

    test(
        'backfills 1 year across Inbox and Sent once, preserves manual overrides, and loads >1y only on request',
        () async {
      // Build 1,100 inbox SMS spanning:
      // - IDs 1..100: older than 1 year (1404/05/10)
      // - IDs 101..950: past 6 months (1405/05/10..1405/08/20)
      // - IDs 951..1100: current month (1405/09/01..1405/09/18)
      final inbox = <SmsEntity>[];
      for (var id = 1; id <= 100; id++) {
        inbox.add(
          SmsEntity(
            smsId: id,
            address: 'BankMellat',
            body: id == 50
                ? 'بانک ملت واریز 9,000,000 ریال *4532 مانده 20,000,000 ریال'
                : 'اطلاعیه قدیمی شماره $id',
            date: const JalaliDate(1404, 5, 10).toDateTime(hour: 10),
            isRead: true,
            simSlot: 1,
          ),
        );
      }
      for (var id = 101; id <= 950; id++) {
        final month = id <= 400
            ? 5
            : id <= 700
                ? 7
                : 8;
        inbox.add(
          SmsEntity(
            smsId: id,
            address: 'BankMellat',
            body: (id == 300 || id == 600 || id == 850)
                ? 'بانک ملت برداشت 1,500,000 ریال *4532 مانده 15,000,000 ریال'
                : 'پیام تبلیغاتی ماه قبل $id لغو11',
            date: JalaliDate(1405, month, 12).toDateTime(hour: 11),
            isRead: true,
            simSlot: 1,
          ),
        );
      }
      for (var id = 951; id <= 1100; id++) {
        inbox.add(
          SmsEntity(
            smsId: id,
            address: 'BankMellat',
            body: id == 1050
                ? 'بانک ملت واریز 4,000,000 ریال *4532 مانده 30,000,000 ریال'
                : 'خبرنامه آذر $id لغو11',
            date: const JalaliDate(1405, 9, 15).toDateTime(hour: 12),
            isRead: true,
            simSlot: 1,
          ),
        );
      }

      // Build Sent SMS:
      // - ID 4999: older than 1 year (beyond newest 500 sent items)
      // - IDs 5001..5520: within past year (5002..5520 non-contact, 5001 & 5520 contact)
      final sent = <SmsEntity>[
        SmsEntity(
          smsId: 4999,
          address: '09121112233',
          body: 'سلام پیام خیلی قدیمی پارسال',
          date: const JalaliDate(1404, 4, 15).toDateTime(hour: 9),
          isRead: true,
          isOutgoing: true,
          simSlot: 1,
        ),
        SmsEntity(
          smsId: 5001,
          address: '09121112233',
          body: 'سلام پیام آبان',
          date: const JalaliDate(1405, 8, 10).toDateTime(hour: 14),
          isRead: true,
          isOutgoing: true,
          simSlot: 1,
        ),
        for (var id = 5002; id <= 5519; id++)
          SmsEntity(
            smsId: id,
            address: '981000999',
            body: 'ارسالی غیرمخاطب $id نباید ذخیره شود',
            date: const JalaliDate(1405, 8, 11).toDateTime(hour: 14),
            isRead: true,
            isOutgoing: true,
            simSlot: 1,
          ),
        SmsEntity(
          smsId: 5520,
          address: '09121112233',
          body: 'سلام پیام جدید آذر',
          date: const JalaliDate(1405, 9, 15).toDateTime(hour: 14),
          isRead: true,
          isOutgoing: true,
          simSlot: 1,
        ),
      ];

      // Simulate existing APK v1 state: only newest inbox/sent + 1 manually overridden row (850).
      await repo.upsertMessages([
        MessageEntity(
          smsId: 1100,
          address: 'BankMellat',
          normalizedAddress: 'bankmellat',
          body: 'خبرنامه آذر 1100 لغو11',
          date: const JalaliDate(1405, 9, 15).toDateTime(hour: 12),
          isRead: true,
          primaryCategory: 'promo',
        ),
        MessageEntity(
          smsId: 5520,
          address: '09121112233',
          normalizedAddress: '09121112233',
          body: 'سلام پیام جدید آذر',
          date: const JalaliDate(1405, 9, 15).toDateTime(hour: 14),
          isRead: true,
          isOutgoing: true,
          senderType: SenderType.contact,
          primaryCategory: 'contacts',
        ),
        MessageEntity(
          smsId: 850,
          address: 'BankMellat',
          normalizedAddress: 'bankmellat',
          body: 'بانک ملت برداشت 1,500,000 ریال *4532 مانده 15,000,000 ریال',
          date: JalaliDate(1405, 8, 12).toDateTime(hour: 11),
          isRead: true,
          primaryCategory: 'order',
          userOverride: true,
        ),
      ]);

      final source = _PaginatedMockSmsSource(inbox: inbox, sent: sent);
      final sync = MessageSyncService(
        smsSource: source,
        contactsSource: const _FixedContactsSource({'09121112233'}),
        messageRepository: repo,
        preferencesProvider: SharedPreferences.getInstance,
        nowProvider: () => now,
      );

      // 1. First sync imports 1 year backwards across both Inbox and Sent.
      await sync.syncInbox(batchLimit: 500);

      expect(sync.historySyncState.value.oneYearCompleted, isTrue);
      expect(sync.historySyncState.value.fullHistoryCompleted, isFalse);
      expect(sync.historySyncState.value.canLoadOlderHistory, isTrue);

      final allRowsAfter1Year = await repo.getAllMessagesForReclassification();
      // Inbox 101..1100 (1000) + Sent contacts 5001 & 5520 (2) = 1002 rows.
      expect(allRowsAfter1Year.length, 1002);
      expect(allRowsAfter1Year.any((m) => m.smsId == 300), isTrue);
      expect(allRowsAfter1Year.any((m) => m.smsId == 600), isTrue);
      expect(allRowsAfter1Year.any((m) => m.smsId == 50), isFalse);
      expect(allRowsAfter1Year.any((m) => m.smsId == 5001), isTrue);
      expect(allRowsAfter1Year.any((m) => m.smsId == 5520), isTrue);
      expect(allRowsAfter1Year.any((m) => m.smsId == 5002), isFalse);
      expect(allRowsAfter1Year.any((m) => m.smsId == 4999), isFalse);

      // Manual override + cleared bank metadata on 850 must remain preserved.
      final overridden = allRowsAfter1Year.firstWhere((m) => m.smsId == 850);
      expect(overridden.primaryCategory, 'order');
      expect(overridden.userOverride, isTrue);
      expect(overridden.amountRial, isNull);

      // 2. Subsequent syncInbox() MUST NOT re-query historical batches!
      final prevInboxHist = source.inboxHistoryQueries;
      final prevSentHist = source.sentHistoryQueries;
      await sync.syncInbox(batchLimit: 500);
      expect(source.inboxHistoryQueries, prevInboxHist);
      expect(source.sentHistoryQueries, prevSentHist);

      // 3. Explicit user action loads SMS older than 1 year (both Inbox and Sent).
      final olderImported = await sync.syncHistory(fullHistory: true);
      expect(olderImported, 101); // 100 inbox + 1 sent contact (4999)
      expect(sync.historySyncState.value.fullHistoryCompleted, isTrue);
      expect(sync.historySyncState.value.canLoadOlderHistory, isFalse);

      final allRowsAfterFull = await repo.getAllMessagesForReclassification();
      expect(allRowsAfterFull.length, 1103);
      expect(allRowsAfterFull.any((m) => m.smsId == 50), isTrue);
      expect(allRowsAfterFull.any((m) => m.smsId == 4999), isTrue);

      // Subsequent full-history call is a strict no-op.
      final afterFullInboxHist = source.inboxHistoryQueries;
      expect(await sync.syncHistory(fullHistory: true), 0);
      expect(source.inboxHistoryQueries, afterFullInboxHist);
    });

    test('resumes backward backfill strictly from saved cursor after interruption',
        () async {
      final inbox = List.generate(
        900,
        (i) => SmsEntity(
          smsId: i + 1,
          address: 'BankMelli',
          body: 'بانک ملی واریز 100,000 ریال مانده 500,000 ریال',
          date: const JalaliDate(1405, 7, 10).toDateTime(hour: 10),
          isRead: true,
        ),
      );

      final source = _PaginatedMockSmsSource(inbox: inbox, sent: const [])
        ..failInboxHistoryOnCall = 1;

      final sync = MessageSyncService(
        smsSource: source,
        contactsSource: const _FixedContactsSource({}),
        messageRepository: repo,
        preferencesProvider: SharedPreferences.getInstance,
        nowProvider: () => now,
      );

      // Initial sync stores newest 500 (900..401), then history chunk fails gracefully.
      await sync.syncInbox(batchLimit: 500);
      expect(sync.historySyncState.value.oneYearCompleted, isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getInt(MessageSyncService.historyInboxCursorPrefsKey),
        401,
      );

      // Recover on next launch: must resume from cursor 401 and import 400..1.
      source.failInboxHistoryOnCall = null;
      await sync.syncInbox(batchLimit: 500);

      expect(sync.historySyncState.value.oneYearCompleted, isTrue);
      expect(sync.historySyncState.value.fullHistoryCompleted, isTrue);
      expect(await repo.getTotalCount(), 900);
    });

    test('fresh phone with fewer than batchLimit SMS skips backward scan completely',
        () async {
      final inbox = [
        SmsEntity(
          smsId: 1,
          address: 'BankMellat',
          body: 'بانک ملت واریز 100,000 ریال مانده 500,000 ریال',
          date: const JalaliDate(1405, 9, 10).toDateTime(hour: 10),
          isRead: true,
        ),
      ];
      final source = _PaginatedMockSmsSource(inbox: inbox, sent: const []);
      final sync = MessageSyncService(
        smsSource: source,
        contactsSource: const _FixedContactsSource({}),
        messageRepository: repo,
        preferencesProvider: SharedPreferences.getInstance,
        nowProvider: () => now,
      );

      final imported = await sync.syncInbox(batchLimit: 500);
      expect(imported, 1);
      expect(source.inboxHistoryQueries, 0);
      expect(source.sentHistoryQueries, 0);
      expect(sync.historySyncState.value.oneYearCompleted, isTrue);
      expect(sync.historySyncState.value.fullHistoryCompleted, isTrue);
    });
  });

  group('InsightsPage multi-month filter & older history button', () {
    late AppDatabase db;
    late DriftMessageRepository repo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      repo = DriftMessageRepository(db);
      SharedPreferences.setMockInitialValues({
        MessageSyncService.classifierVersionPrefsKey:
            MessageSyncService.currentClassifierVersion,
        MessageSyncService.historyInboxDoneScopePrefsKey: 1,
        MessageSyncService.historySentDoneScopePrefsKey: 1,
        MessageSyncService.historyOneYearCompletedPrefsKey: true,
        MessageSyncService.historyFullCompletedPrefsKey: false,
      });
    });

    tearDown(() async {
      await db.close();
    });

    testWidgets(
        'updates counts across ماه جاری, ۳ ماه اخیر, ۶ ماه اخیر and loads >1y SMS on tap',
        (tester) async {
      final source = _PaginatedMockSmsSource(
        inbox: [
          SmsEntity(
            smsId: 1,
            address: 'BankMellat',
            body: 'بانک ملت واریز 7,000,000 ریال *4532 مانده 20,000,000 ریال',
            date: const JalaliDate(1404, 6, 10).toDateTime(hour: 10),
            isRead: true,
          ),
        ],
        sent: const [],
      );

      await repo.upsertMessages([
        MessageEntity(
          smsId: 10,
          address: 'BankMellat',
          normalizedAddress: 'bankmellat',
          body: 'بانک ملت برداشت 1,000,000 ریال *4532 مانده 8,000,000 ریال',
          date: const JalaliDate(1405, 5, 10).toDateTime(hour: 12), // Mordad (in 6M only)
          isRead: true,
          primaryCategory: 'bank',
          bankName: 'بانک ملت',
          amountRial: 1000000,
          balanceRial: 8000000,
          txType: TransactionType.debit,
          cardTail: '4532',
        ),
        MessageEntity(
          smsId: 11,
          address: 'BankMellat',
          normalizedAddress: 'bankmellat',
          body: 'بانک ملت واریز 2,000,000 ریال *4532 مانده 10,000,000 ریال',
          date: const JalaliDate(1405, 8, 12).toDateTime(hour: 12), // Aban (in 3M & 6M)
          isRead: true,
          primaryCategory: 'bank',
          bankName: 'بانک ملت',
          amountRial: 2000000,
          balanceRial: 10000000,
          txType: TransactionType.credit,
          cardTail: '4532',
        ),
        MessageEntity(
          smsId: 12,
          address: 'BankMellat',
          normalizedAddress: 'bankmellat',
          body: 'بانک ملت واریز 3,000,000 ریال *4532 مانده 13,000,000 ریال',
          date: const JalaliDate(1405, 9, 15).toDateTime(hour: 12), // Earlier Azar
          isRead: true,
          primaryCategory: 'bank',
          bankName: 'بانک ملت',
          amountRial: 3000000,
          balanceRial: 13000000,
          txType: TransactionType.credit,
          cardTail: '4532',
        ),
        MessageEntity(
          smsId: 13,
          address: 'BankMellat',
          normalizedAddress: 'bankmellat',
          body: 'بانک ملت برداشت 500,000 ریال *4532 مانده 12,500,000 ریال',
          date: const JalaliDate(1405, 9, 18).toDateTime(hour: 10), // Today (now)
          isRead: true,
          primaryCategory: 'bank',
          bankName: 'بانک ملت',
          amountRial: 500000,
          balanceRial: 12500000,
          txType: TransactionType.debit,
          cardTail: '4532',
        ),
      ]);

      final sync = MessageSyncService(
        smsSource: source,
        contactsSource: const _FixedContactsSource({}),
        messageRepository: repo,
        preferencesProvider: SharedPreferences.getInstance,
        nowProvider: () => now,
      );

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            theme: AppTheme.light,
            locale: const Locale('fa'),
            supportedLocales: LocaleController.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: InsightsPage(
              repository: repo,
              syncService: sync,
              nowProvider: () => now,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Default (۶ ماه اخیر): Mordad + Aban + Earlier Azar + Today = 4 transactions.
      expect(find.text('تراکنش‌های بانکی (۴)'), findsOneWidget);
      expect(find.text('بارگذاری پیامک‌های قدیمی‌تر از ۱ سال'), findsOneWidget);

      // Tap ۳ ماه اخیر: Aban + Earlier Azar + Today = 3 transactions.
      await tester.tap(find.text('۳ ماه اخیر'));
      await tester.pumpAndSettle();
      expect(find.text('تراکنش‌های بانکی (۳)'), findsOneWidget);

      // Tap ماه جاری: Earlier Azar + Today = 2 transactions.
      await tester.tap(find.text('ماه جاری'));
      await tester.pumpAndSettle();
      expect(find.text('تراکنش‌های بانکی (۲)'), findsOneWidget);

      // Tap امروز: Today only = 1 transaction and single-date label.
      await tester.tap(find.text('امروز'));
      await tester.pumpAndSettle();
      expect(find.text('تراکنش‌های بانکی (۱)'), findsOneWidget);
      expect(find.text('تاریخ: ۱۴۰۵/۰۹/۱۸'), findsOneWidget);

      // Tap "بارگذاری پیامک‌های قدیمی‌تر از ۱ سال" and switch to یک سال اخیر / بازه دلخواه.
      await tester.tap(find.text('بارگذاری پیامک‌های قدیمی‌تر از ۱ سال'));
      await tester.pumpAndSettle();

      // Button disappears after full history completes, and old SMS #1 is now in DB!
      expect(find.text('بارگذاری پیامک‌های قدیمی‌تر از ۱ سال'), findsNothing);
      final allRows = await repo.getAllMessagesForReclassification();
      expect(allRows.any((m) => m.smsId == 1 && m.primaryCategory == 'bank'), isTrue);

      // Unmount widget tree and advance beyond SnackBar & Drift cleanup timers.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 5));
      await db.close();
    });
  });
}
