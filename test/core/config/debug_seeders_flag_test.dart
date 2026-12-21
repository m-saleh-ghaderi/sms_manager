import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sms_manager/core/config/app_feature_flags.dart';
import 'package:sms_manager/core/localization/app_localizations.dart';
import 'package:sms_manager/core/localization/locale_controller.dart';
import 'package:sms_manager/core/theme/app_theme.dart';
import 'package:sms_manager/core/utils/debug_bank_sms_seeder.dart';
import 'package:sms_manager/core/utils/debug_contacts_sms_seeder.dart';
import 'package:sms_manager/core/utils/debug_discount_sms_seeder.dart';
import 'package:sms_manager/core/utils/demo_sms_cleaner.dart';
import 'package:sms_manager/core/utils/phone_normalizer.dart';
import 'package:sms_manager/data/db/app_database.dart';
import 'package:sms_manager/data/repositories/drift_message_repository.dart';
import 'package:sms_manager/data/sources/contacts_source.dart';
import 'package:sms_manager/data/sources/sms_source.dart';
import 'package:sms_manager/data/sync/message_sync_service.dart';
import 'package:sms_manager/domain/entities/category_count.dart';
import 'package:sms_manager/domain/entities/message_entity.dart';
import 'package:sms_manager/domain/entities/sms_entity.dart';
import 'package:sms_manager/domain/repositories/message_repository.dart';
import 'package:sms_manager/features/category/presentation/pages/category_page.dart';
import 'package:sms_manager/features/contacts/presentation/pages/contacts_page.dart';
import 'package:sms_manager/features/insights/presentation/pages/insights_page.dart';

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

class _InMemoryMessageRepository implements IMessageRepository {
  _InMemoryMessageRepository([List<MessageEntity>? initial])
      : _messages = List<MessageEntity>.from(initial ?? const []);

  final List<MessageEntity> _messages;

  @override
  Future<int?> getLatestSmsId({bool isOutgoing = false}) async => null;

  @override
  Future<void> upsertMessages(List<MessageEntity> messages) async {
    _messages.addAll(messages);
  }

  @override
  Future<int> getTotalCount({int? simSlot}) async => _messages.length;

  @override
  Stream<int> watchTotalCount({int? simSlot}) =>
      Stream.value(_messages.length);

  @override
  Stream<List<MessageEntity>> watchLatest({
    int? simSlot,
    int limit = 300,
    String? searchQuery,
  }) =>
      Stream.value(_messages.take(limit).toList());

  @override
  Stream<List<MessageEntity>> watchByCategory(
    String categoryId, {
    int? simSlot,
    String? bankName,
    String? searchQuery,
  }) =>
      Stream.value(
        _messages.where((m) => m.primaryCategory == categoryId).toList(),
      );

  @override
  Stream<List<MessageEntity>> watchStarred({
    int? simSlot,
    String? searchQuery,
  }) =>
      Stream.value(_messages.where((m) => m.isStarred).toList());

  @override
  Stream<List<MessageEntity>> watchContactConversation(
    String normalizedAddress, {
    int? simSlot,
    String? searchQuery,
  }) =>
      Stream.value(
        _messages
            .where((m) => m.normalizedAddress == normalizedAddress)
            .toList(),
      );

  @override
  Future<void> markConversationAsRead(String normalizedAddress) async {}

  @override
  Future<void> unpinConversation(String normalizedAddress) async {}

  @override
  Stream<Map<String, CategoryCount>> watchCategoryCounts({int? simSlot}) =>
      Stream.value(const {});

  @override
  Stream<List<MessageEntity>> watchBankTransactions({
    int? simSlot,
    String? bankName,
    DateTime? startDate,
    DateTime? endDate,
  }) =>
      Stream.value(
        _messages.where((m) => m.primaryCategory == 'bank').toList(),
      );

  @override
  Stream<List<String>> watchDistinctBanks({
    int? simSlot,
    bool onlyWithFinancialData = false,
  }) =>
      Stream.value(const []);

  @override
  Stream<List<MessageEntity>> watchBankBalanceMessages({
    int? simSlot,
    String? bankName,
  }) =>
      Stream.value(const []);

  @override
  Future<List<MessageEntity>> getBankMessagesNeedingBackfill() async =>
      const [];

  @override
  Future<void> updateBankMetadataBatch(List<MessageEntity> updated) async {}

  @override
  Future<int> deleteBySmsIdRange(int minSmsId, int maxSmsId) async => 0;

  @override
  Future<void> toggleStarred(int smsId, bool isStarred) async {}

  @override
  Future<bool> togglePinned(int smsId, bool isPinned) async => true;

  @override
  Future<void> markAsRead(int smsId) async {}

  @override
  Future<List<MessageEntity>> getAllMessagesForReclassification() async =>
      _messages;

  @override
  Future<void> applyReclassificationBatch(List<MessageEntity> updated) async {}

  @override
  Future<void> updateCategory(
    int smsId,
    String categoryId, {
    bool userOverride = true,
  }) async {}
}

Widget _wrapWithApp(Widget home) {
  return MaterialApp(
    theme: AppTheme.light,
    locale: const Locale('fa'),
    supportedLocales: LocaleController.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    home: home,
  );
}

void main() {
  group('AppFeatureFlags & demo DB purge (Drift)', () {
    late AppDatabase db;
    late DriftMessageRepository repo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      repo = DriftMessageRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('enableDebugSmsSeeders defaults to false even in debug test runtime',
        () {
      expect(AppFeatureFlags.enableDebugSmsSeeders, isFalse);
    });

    test(
        'purgeAllDemoSmsData deletes all synthetic seeders without touching real SMS',
        () async {
      final bankCount =
          await DebugBankSmsSeeder(repository: repo).seedSampleBankData();
      final discountCount = await DebugDiscountSmsSeeder(repository: repo)
          .seedSampleDiscountData(now: DateTime(2026, 12, 5));
      final contactCount = await DebugContactsSmsSeeder(repository: repo)
          .seedSampleContactChats(now: DateTime(2026, 12, 5));

      final realBankSms = MessageEntity(
        smsId: 101,
        address: 'BankMelli',
        normalizedAddress: 'bankmelli',
        body: 'برداشت مبلغ 500,000 ریال مانده 12,000,000 ریال',
        date: DateTime(2026, 12, 5, 10, 0),
        isRead: true,
        simSlot: 1,
        senderType: SenderType.service,
        primaryCategory: 'bank',
        amountRial: 500000,
        txType: TransactionType.debit,
        bankName: 'بانک ملی',
        balanceRial: 12000000,
      );
      final realContactSms = MessageEntity(
        smsId: 102,
        address: '09123456789',
        normalizedAddress: '09123456789',
        body: 'پیام واقعی از گوشی',
        date: DateTime(2026, 12, 5, 11, 0),
        isRead: false,
        simSlot: 1,
        senderType: SenderType.contact,
        primaryCategory: 'contacts',
      );
      await repo.upsertMessages([realBankSms, realContactSms]);

      final deleted = await purgeAllDemoSmsData(repo);
      expect(deleted, bankCount + discountCount + contactCount);

      final remaining = await repo.watchLatest(limit: 200).first;
      expect(remaining.map((m) => m.smsId).toList()..sort(), [101, 102]);
    });
  });

  group('Debug SMS UI isolation when feature flag is off', () {
    testWidgets('InsightsPage hides debug science icon by default',
        (tester) async {
      final repo = _InMemoryMessageRepository();
      final sync = MessageSyncService(
        smsSource: const _EmptySmsSource(),
        contactsSource: const _EmptyContactsSource(),
        messageRepository: repo,
      );

      await tester.pumpWidget(
        _wrapWithApp(InsightsPage(repository: repo, syncService: sync)),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.science_outlined), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Discount CategoryPage hides debug science icon by default',
        (tester) async {
      final repo = _InMemoryMessageRepository();
      final sync = MessageSyncService(
        smsSource: const _EmptySmsSource(),
        contactsSource: const _EmptyContactsSource(),
        messageRepository: repo,
      );

      await tester.pumpWidget(
        _wrapWithApp(
          CategoryPage(
            categoryId: 'discount',
            repository: repo,
            syncService: sync,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.science_outlined), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'ContactsPage hides debug science icon and skips demoContactNames fallback',
        (tester) async {
      final repo = _InMemoryMessageRepository([
        MessageEntity(
          smsId: 500,
          address: '09123456789',
          normalizedAddress: '09123456789',
          body: 'سلام، پیام واقعی گوشی',
          date: DateTime(2026, 12, 5, 12, 0),
          isRead: false,
          simSlot: 1,
          senderType: SenderType.contact,
          primaryCategory: 'contacts',
        ),
      ]);
      final sync = MessageSyncService(
        smsSource: const _EmptySmsSource(),
        contactsSource: const _EmptyContactsSource(),
        messageRepository: repo,
      );

      await tester.pumpWidget(
        _wrapWithApp(
          ContactsPage(
            repository: repo,
            syncService: sync,
            contactsSource: const _EmptyContactsSource(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.science_outlined), findsNothing);
      expect(find.text('علی رضایی'), findsNothing);
      expect(find.text('09123456789'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
