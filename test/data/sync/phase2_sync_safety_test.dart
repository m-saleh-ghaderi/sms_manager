import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sms_manager/core/utils/jalali_date.dart';
import 'package:sms_manager/core/utils/phone_normalizer.dart';
import 'package:sms_manager/data/db/app_database.dart';
import 'package:sms_manager/data/repositories/drift_message_repository.dart';
import 'package:sms_manager/data/sources/contacts_source.dart';
import 'package:sms_manager/data/sources/sms_source.dart';
import 'package:sms_manager/data/sync/message_sync_service.dart';
import 'package:sms_manager/domain/entities/message_entity.dart';
import 'package:sms_manager/domain/entities/sms_entity.dart';
import 'package:sms_manager/domain/usecases/reclassify_messages_usecase.dart';

class _OutOfOrderMockSmsSource implements SmsSource {
  _OutOfOrderMockSmsSource({
    required this.inbox,
    this.sent = const [],
    this.gate,
  });

  final List<SmsEntity> inbox;
  final List<SmsEntity> sent;
  Completer<void>? gate;
  int historyReadCalls = 0;

  @override
  Future<List<SmsEntity>> readInbox({
    int? afterSmsId,
    int? beforeSmsId,
    DateTime? minDate,
    int limit = 100,
  }) async {
    if (beforeSmsId != null || (afterSmsId == null && limit < 500)) {
      historyReadCalls++;
    }
    if (gate != null && !gate!.isCompleted) {
      await gate!.future;
    }
    final filtered = inbox.where((m) {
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
  Future<List<SmsEntity>> readSent({
    int? afterSmsId,
    int? beforeSmsId,
    DateTime? minDate,
    int limit = 100,
  }) async {
    return sent.where((m) {
      if (afterSmsId != null && m.smsId <= afterSmsId) return false;
      if (beforeSmsId != null && m.smsId >= beforeSmsId) return false;
      return true;
    }).toList();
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

class _ThrowingContactsSource extends ContactsSource {
  const _ThrowingContactsSource();

  @override
  Future<Set<String>> getNormalizedNumbers() async {
    throw Exception('Simulated ContactsProvider failure');
  }

  @override
  Future<Map<String, String>> getContactNamesByPhone() async => const {};
}

class _StaticContactsSource extends ContactsSource {
  const _StaticContactsSource(this.numbers);

  final Set<String> numbers;

  @override
  Future<Set<String>> getNormalizedNumbers() async => numbers;

  @override
  Future<Map<String, String>> getContactNamesByPhone() async => const {};
}

void main() {
  final now = DateTime(2026, 12, 9, 12, 0);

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

  group('Phase 2 sync & persistence safety', () {
    test('does not permanently skip out-of-order old SMS above newer IDs', () async {
      final inbox = <SmsEntity>[
        SmsEntity(
          smsId: 100,
          address: 'BankMellat',
          body: 'بانک ملت واریز 100,000 ریال',
          date: const JalaliDate(1405, 9, 10).toDateTime(hour: 10),
          isRead: true,
        ),
        // Out-of-order older SMS sitting BETWEEN newer IDs 100 and 102!
        SmsEntity(
          smsId: 101,
          address: 'BankMellat',
          body: 'بانک ملت واریز قدیمی 777,000 ریال',
          date: const JalaliDate(1404, 1, 15).toDateTime(hour: 10),
          isRead: true,
        ),
        SmsEntity(
          smsId: 102,
          address: 'BankMellat',
          body: 'بانک ملت واریز جدید 200,000 ریال',
          date: const JalaliDate(1405, 9, 15).toDateTime(hour: 10),
          isRead: true,
        ),
      ];

      final source = _OutOfOrderMockSmsSource(inbox: inbox);
      final sync = MessageSyncService(
        smsSource: source,
        contactsSource: const _StaticContactsSource({}),
        messageRepository: repo,
        preferencesProvider: SharedPreferences.getInstance,
        nowProvider: () => now,
      );

      await sync.syncHistory(fullHistory: false, chunkSize: 10);
      final afterOneYear = await repo.getAllMessagesForReclassification();
      expect(afterOneYear.map((m) => m.smsId).toSet(), {100, 102});
      expect(sync.historySyncState.value.oneYearCompleted, isTrue);
      expect(sync.historySyncState.value.fullHistoryCompleted, isFalse);

      await sync.syncHistory(fullHistory: true, chunkSize: 10);
      final afterFull = await repo.getAllMessagesForReclassification();
      expect(afterFull.map((m) => m.smsId).toSet(), {100, 101, 102});
      expect(sync.historySyncState.value.fullHistoryCompleted, isTrue);
    });

    test('aborts syncInbox and preserves contacts on ContactsSource failure', () async {
      await repo.upsertMessages([
        MessageEntity(
          smsId: 1,
          address: '09121112233',
          normalizedAddress: '09121112233',
          body: 'سلام',
          date: DateTime(2026, 12, 1),
          isRead: true,
          senderType: SenderType.contact,
          primaryCategory: 'contacts',
        ),
      ]);

      final reclassify = ReclassifyMessagesUseCase(
        repository: repo,
        contactNumbersLoader: const _ThrowingContactsSource().getNormalizedNumbers,
      );
      await reclassify.execute(customRules: const []);
      final afterReclassify = await repo.getAllMessagesForReclassification();
      expect(afterReclassify.single.primaryCategory, 'contacts');

      final sync = MessageSyncService(
        smsSource: _OutOfOrderMockSmsSource(
          inbox: [
            SmsEntity(
              smsId: 2,
              address: '09121112233',
              body: 'پیام جدید',
              date: DateTime(2026, 12, 2),
              isRead: false,
            ),
          ],
          sent: [
            SmsEntity(
              smsId: 3,
              address: '09121112233',
              body: 'پاسخ ارسالی',
              date: DateTime(2026, 12, 2, 12),
              isRead: true,
              isOutgoing: true,
            ),
          ],
        ),
        contactsSource: const _ThrowingContactsSource(),
        messageRepository: repo,
      );

      final count = await sync.syncInbox(includeHistory: false);
      expect(count, 0);
      final rows = await repo.getAllMessagesForReclassification();
      expect(rows.length, 1);
      expect(rows.single.smsId, 1);
    });

    test('backfillBankMetadata skips unchanged manually-categorized bank rows', () async {
      await repo.upsertMessages([
        MessageEntity(
          smsId: 10,
          address: 'RandomSender',
          normalizedAddress: 'randomsender',
          body: 'یادداشت دستی بدون الگوی بانکی',
          date: DateTime(2026, 12, 1),
          isRead: true,
          primaryCategory: 'bank',
          userOverride: true,
        ),
      ]);

      final sync = MessageSyncService(
        smsSource: _OutOfOrderMockSmsSource(inbox: const []),
        contactsSource: const _StaticContactsSource({}),
        messageRepository: repo,
      );

      final firstRun = await sync.backfillBankMetadata();
      expect(firstRun, 1); // bankName populated once with fallback sender label
      final secondRun = await sync.backfillBankMetadata();
      expect(secondRun, 0);
    });

    test('applyReclassificationBatch does not overwrite concurrent userOverride', () async {
      await repo.upsertMessages([
        MessageEntity(
          smsId: 20,
          address: 'BankMelli',
          normalizedAddress: 'bankmelli',
          body: 'بانک ملی واریز 100,000 ریال',
          date: DateTime(2026, 12, 1),
          isRead: true,
          primaryCategory: 'unknown',
          userOverride: false,
        ),
      ]);

      // Simulate user overriding the category right before batch commits.
      await repo.updateCategory(20, 'order', userOverride: true);

      await repo.applyReclassificationBatch([
        MessageEntity(
          smsId: 20,
          address: 'BankMelli',
          normalizedAddress: 'bankmelli',
          body: 'بانک ملی واریز 100,000 ریال',
          date: DateTime(2026, 12, 1),
          isRead: true,
          primaryCategory: 'bank',
          userOverride: false,
        ),
      ]);

      final rows = await repo.getAllMessagesForReclassification();
      expect(rows.single.primaryCategory, 'order');
      expect(rows.single.userOverride, isTrue);
    });

    test('upsertMessages reconciles temp negative IDs safely and preserves duplicate batch flags', () async {
      final baseTime = DateTime(2026, 12, 5, 10, 0);
      await repo.upsertMessages([
        // Synthetic demo row must NOT be deleted or have its star stolen.
        MessageEntity(
          smsId: -900001,
          address: '09121112233',
          normalizedAddress: '09121112233',
          body: 'سلام',
          date: baseTime,
          isRead: true,
          isStarred: true,
          primaryCategory: 'contacts',
        ),
        // Real live temp row from a week earlier with same short text must NOT match.
        MessageEntity(
          smsId: -1700000000000,
          address: '09121112233',
          normalizedAddress: '09121112233',
          body: 'سلام',
          date: baseTime.subtract(const Duration(days: 7)),
          isRead: true,
          isStarred: true,
          primaryCategory: 'contacts',
        ),
      ]);

      await repo.upsertMessages([
        MessageEntity(
          smsId: 50,
          address: '09121112233',
          normalizedAddress: '09121112233',
          body: 'سلام',
          date: baseTime,
          isRead: false,
          primaryCategory: 'contacts',
        ),
      ]);

      final rows = await repo.getAllMessagesForReclassification();
      expect(rows.any((m) => m.smsId == -900001), isTrue);
      expect(rows.any((m) => m.smsId == -1700000000000), isTrue);
      final real = rows.firstWhere((m) => m.smsId == 50);
      expect(real.isStarred, isFalse);

      // Duplicate smsId inside one batch preserves merged isOutgoing/isRead flags.
      await repo.upsertMessages([
        MessageEntity(
          smsId: 60,
          address: '09121112233',
          normalizedAddress: '09121112233',
          body: 'پیام',
          date: baseTime,
          isRead: true,
          isOutgoing: true,
          primaryCategory: 'contacts',
        ),
        MessageEntity(
          smsId: 60,
          address: '09121112233',
          normalizedAddress: '09121112233',
          body: 'پیام',
          date: baseTime,
          isRead: false,
          isOutgoing: false,
          primaryCategory: 'contacts',
        ),
      ]);
      final merged60 = (await repo.getAllMessagesForReclassification())
          .firstWhere((m) => m.smsId == 60);
      expect(merged60.isOutgoing, isTrue);
      expect(merged60.isRead, isTrue);
    });

    test('coalesces concurrent syncHistory calls without duplicate backfill', () async {
      final gate = Completer<void>();
      final source = _OutOfOrderMockSmsSource(
        inbox: [
          SmsEntity(
            smsId: 1,
            address: 'BankMellat',
            body: 'بانک ملت واریز 10,000 ریال',
            date: const JalaliDate(1405, 9, 10).toDateTime(),
            isRead: true,
          ),
        ],
        gate: gate,
      );
      final sync = MessageSyncService(
        smsSource: source,
        contactsSource: const _StaticContactsSource({}),
        messageRepository: repo,
        preferencesProvider: SharedPreferences.getInstance,
        nowProvider: () => now,
      );

      final f1 = sync.syncHistory(fullHistory: false, chunkSize: 10);
      final f2 = sync.syncHistory(fullHistory: false, chunkSize: 10);
      await Future<void>.delayed(Duration.zero);
      gate.complete();

      final r1 = await f1;
      final r2 = await f2;
      expect(r1, 1);
      expect(r2, 0);
      expect(source.historyReadCalls, 1);
    });
  });
}
