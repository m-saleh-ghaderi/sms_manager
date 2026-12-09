import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sms_manager/core/utils/phone_normalizer.dart';
import 'package:sms_manager/data/db/app_database.dart';
import 'package:sms_manager/data/repositories/drift_message_repository.dart';
import 'package:sms_manager/data/sources/contacts_source.dart';
import 'package:sms_manager/data/sources/sms_source.dart';
import 'package:sms_manager/data/sync/message_sync_service.dart';
import 'package:sms_manager/domain/entities/message_entity.dart';
import 'package:sms_manager/domain/entities/sms_entity.dart';
import 'package:sms_manager/domain/repositories/message_repository.dart';
import 'package:sms_manager/domain/usecases/build_contact_conversations.dart';
import 'package:sms_manager/features/contacts/presentation/pages/contact_chat_page.dart';
import 'package:sms_manager/features/contacts/presentation/pages/contacts_page.dart';

class _StubContactsSource extends ContactsSource {
  const _StubContactsSource(this.numbers);

  final Set<String> numbers;

  @override
  Future<Set<String>> getNormalizedNumbers() async => numbers;

  @override
  Future<Map<String, String>> getContactNamesByPhone() async => {
        for (final n in numbers) n: 'مخاطب $n',
      };
}

class _StubSmsSource implements SmsSource {
  _StubSmsSource({
    this.inbox = const [],
    this.sent = const [],
  });

  final List<SmsEntity> inbox;
  final List<SmsEntity> sent;
  String? lastDialedPhone;

  List<SmsEntity> _queryList(
    List<SmsEntity> items, {
    int? afterSmsId,
    int? beforeSmsId,
    DateTime? minDate,
    int limit = 100,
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
  Future<List<SmsEntity>> readInbox({
    int? afterSmsId,
    int? beforeSmsId,
    DateTime? minDate,
    int limit = 100,
  }) async =>
      _queryList(
        inbox,
        afterSmsId: afterSmsId,
        beforeSmsId: beforeSmsId,
        minDate: minDate,
        limit: limit,
      );

  @override
  Future<List<SmsEntity>> readSent({
    int? afterSmsId,
    int? beforeSmsId,
    DateTime? minDate,
    int limit = 100,
  }) async =>
      _queryList(
        sent,
        afterSmsId: afterSmsId,
        beforeSmsId: beforeSmsId,
        minDate: minDate,
        limit: limit,
      );

  @override
  Future<bool> dialNumber(String phoneNumber) async {
    lastDialedPhone = phoneNumber;
    return true;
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
}

class _InMemoryChatRepository implements IMessageRepository {
  _InMemoryChatRepository(List<MessageEntity> initial)
      : _messages = List<MessageEntity>.from(initial);

  final List<MessageEntity> _messages;
  final StreamController<void> _changes = StreamController<void>.broadcast();

  void dispose() {
    _changes.close();
  }

  void _notify() {
    if (!_changes.isClosed) _changes.add(null);
  }

  List<MessageEntity> _filterContacts({
    String? normalizedAddress,
    int? simSlot,
    String? searchQuery,
  }) {
    final q = searchQuery?.trim() ?? '';
    return _messages.where((m) {
      if (m.primaryCategory != 'contacts') return false;
      if (normalizedAddress != null &&
          m.normalizedAddress != normalizedAddress) {
        return false;
      }
      if (simSlot != null && m.simSlot != simSlot) return false;
      if (q.isNotEmpty && !m.body.contains(q)) return false;
      return true;
    }).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
  }

  @override
  Stream<List<MessageEntity>> watchByCategory(
    String categoryId, {
    int? simSlot,
    String? bankName,
    String? searchQuery,
  }) async* {
    yield _filterContacts(simSlot: simSlot, searchQuery: searchQuery);
    await for (final _ in _changes.stream) {
      yield _filterContacts(simSlot: simSlot, searchQuery: searchQuery);
    }
  }

  @override
  Stream<List<MessageEntity>> watchContactConversation(
    String normalizedAddress, {
    int? simSlot,
    String? searchQuery,
  }) async* {
    yield _filterContacts(
      normalizedAddress: normalizedAddress,
      simSlot: simSlot,
      searchQuery: searchQuery,
    );
    await for (final _ in _changes.stream) {
      yield _filterContacts(
        normalizedAddress: normalizedAddress,
        simSlot: simSlot,
        searchQuery: searchQuery,
      );
    }
  }

  @override
  Future<bool> togglePinned(int smsId, bool isPinned) async {
    final idx = _messages.indexWhere((m) => m.smsId == smsId);
    if (idx == -1) return false;
    if (isPinned) {
      final pinnedCount = _messages
          .where((m) => m.primaryCategory == 'contacts' && m.isPinned)
          .length;
      if (pinnedCount >= IMessageRepository.maxPinnedPerCategory) {
        return false;
      }
    }
    _messages[idx] = _messages[idx].copyWith(isPinned: isPinned);
    _notify();
    return true;
  }

  @override
  Future<void> unpinConversation(String normalizedAddress) async {
    for (var i = 0; i < _messages.length; i++) {
      if (_messages[i].normalizedAddress == normalizedAddress &&
          _messages[i].isPinned) {
        _messages[i] = _messages[i].copyWith(isPinned: false);
      }
    }
    _notify();
  }

  @override
  Future<void> markConversationAsRead(String normalizedAddress) async {
    var changed = false;
    for (var i = 0; i < _messages.length; i++) {
      if (_messages[i].normalizedAddress == normalizedAddress &&
          !_messages[i].isRead) {
        _messages[i] = _messages[i].copyWith(isRead: true);
        changed = true;
      }
    }
    if (changed) _notify();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('buildContactConversations', () {
    test('groups by normalizedAddress, computes unread, and floats pinned', () {
      final t1 = DateTime(2026, 11, 28, 10, 0);
      final t2 = DateTime(2026, 11, 28, 11, 0);
      final t3 = DateTime(2026, 11, 28, 12, 0);

      final messages = [
        MessageEntity(
          smsId: 1,
          address: '09120000001',
          normalizedAddress: '09120000001',
          body: 'سلام اول',
          date: t1,
          isRead: true,
          isPinned: true,
          primaryCategory: 'contacts',
          senderType: SenderType.contact,
        ),
        MessageEntity(
          smsId: 2,
          address: '09120000001',
          normalizedAddress: '09120000001',
          body: 'سلام من',
          date: t2,
          isRead: false,
          isOutgoing: true,
          primaryCategory: 'contacts',
          senderType: SenderType.contact,
        ),
        MessageEntity(
          smsId: 3,
          address: '09120000002',
          normalizedAddress: '09120000002',
          body: 'پیام خوانده نشده',
          date: t3,
          isRead: false,
          primaryCategory: 'contacts',
          senderType: SenderType.contact,
        ),
      ];

      final list = buildContactConversations(
        messages: messages,
        contactNamesByPhone: {
          '09120000001': 'علی',
          '09120000002': 'سارا',
        },
      );

      expect(list.length, 2);
      expect(list[0].displayName, 'علی');
      expect(list[0].isPinned, isTrue);
      expect(list[0].unreadCount, 0);
      expect(list[1].displayName, 'سارا');
      expect(list[1].unreadCount, 1);

      final searched = buildContactConversations(
        messages: messages,
        contactNamesByPhone: const {'09120000001': 'علی', '09120000002': 'سارا'},
        searchQuery: 'خوانده نشده',
      );
      expect(searched.map((c) => c.displayName).toList(), ['سارا']);
    });
  });

  group('Contacts sync & repository (Drift)', () {
    late AppDatabase db;
    late DriftMessageRepository repo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      repo = DriftMessageRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('MessageSyncService imports inbox and sent contact SMS only', () async {
      final smsSource = _StubSmsSource(
        inbox: [
          SmsEntity(
            smsId: 10,
            address: '+989123456789',
            body: 'سلام خوبی؟',
            date: DateTime(2026, 11, 29, 9, 0),
            isRead: false,
            simSlot: 1,
          ),
        ],
        sent: [
          SmsEntity(
            smsId: 11,
            address: '09123456789',
            body: 'ممنون تو چطوری؟',
            date: DateTime(2026, 11, 29, 9, 5),
            isRead: true,
            simSlot: 2,
            isOutgoing: true,
          ),
          SmsEntity(
            smsId: 12,
            address: '1000',
            body: 'لغو 11',
            date: DateTime(2026, 11, 29, 9, 10),
            isRead: true,
            simSlot: 1,
            isOutgoing: true,
          ),
        ],
      );

      final sync = MessageSyncService(
        smsSource: smsSource,
        contactsSource: const _StubContactsSource({'09123456789'}),
        messageRepository: repo,
      );

      final syncedCount = await sync.syncInbox();
      expect(syncedCount, 2);

      expect(await repo.getLatestSmsId(isOutgoing: false), 10);
      expect(await repo.getLatestSmsId(isOutgoing: true), 11);

      final thread = await repo.watchContactConversation('09123456789').first;
      expect(thread.length, 2);
      expect(thread[0].isOutgoing, isFalse);
      expect(thread[0].simSlot, 1);
      expect(thread[1].isOutgoing, isTrue);
      expect(thread[1].simSlot, 2);

      await repo.markConversationAsRead('09123456789');
      final readThread =
          await repo.watchContactConversation('09123456789').first;
      expect(readThread.every((m) => m.isRead), isTrue);
    });
  });

  group('Contacts & Chat UI', () {
    testWidgets('ContactsPage lists threads and enforces max 2 pinned threads',
        (tester) async {
      final now = DateTime(2026, 11, 29, 14, 0);
      final repo = _InMemoryChatRepository([
        MessageEntity(
          smsId: 1,
          address: '09120000001',
          normalizedAddress: '09120000001',
          body: 'سلام علی',
          date: now.subtract(const Duration(minutes: 30)),
          isRead: false,
          isOutgoing: true,
          simSlot: 1,
          senderType: SenderType.contact,
          primaryCategory: 'contacts',
        ),
        MessageEntity(
          smsId: 2,
          address: '09120000002',
          normalizedAddress: '09120000002',
          body: 'پیام سارا',
          date: now.subtract(const Duration(minutes: 20)),
          isRead: false,
          simSlot: 2,
          senderType: SenderType.contact,
          primaryCategory: 'contacts',
        ),
        MessageEntity(
          smsId: 3,
          address: '09120000003',
          normalizedAddress: '09120000003',
          body: 'پیام مهدی',
          date: now.subtract(const Duration(minutes: 10)),
          isRead: true,
          simSlot: 1,
          senderType: SenderType.contact,
          primaryCategory: 'contacts',
        ),
      ]);
      addTearDown(repo.dispose);

      final sync = MessageSyncService(
        smsSource: _StubSmsSource(),
        contactsSource: const _StubContactsSource({}),
        messageRepository: repo,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: ContactsPage(
              repository: repo,
              syncService: sync,
              contactsSource: const _StubContactsSource({}),
              contactNamesOverride: const {
                '09120000001': 'علی رضایی',
                '09120000002': 'سارا محمدی',
                '09120000003': 'مهدی کریمی',
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('علی رضایی'), findsOneWidget);
      expect(find.text('شما: سلام علی'), findsOneWidget);
      expect(find.text('۳ گفتگو'), findsOneWidget);

      await tester.tap(find.byTooltip('پین کردن گفتگو').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('پین کردن گفتگو').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('پین کردن گفتگو').first);
      await tester.pump();

      expect(
        find.text('حداکثر ۲ پیام قابل پین کردن است'),
        findsOneWidget,
      );
    });

    testWidgets(
        'ContactChatPage shows chat bubbles with bottom-left SIM, timestamps, and 3-dot menu',
        (tester) async {
      final smsSource = _StubSmsSource();
      final repo = _InMemoryChatRepository([
        MessageEntity(
          smsId: 101,
          address: '09123456789',
          normalizedAddress: '09123456789',
          body: 'سلام، جلسه کی هست؟',
          date: DateTime(2026, 11, 28, 10, 15),
          isRead: false,
          simSlot: 1,
          isOutgoing: false,
          senderType: SenderType.contact,
          primaryCategory: 'contacts',
        ),
        MessageEntity(
          smsId: 102,
          address: '09123456789',
          normalizedAddress: '09123456789',
          body: 'ساعت ۱۱ دفتر هستم.',
          date: DateTime(2026, 11, 29, 14, 30),
          isRead: true,
          simSlot: 2,
          isOutgoing: true,
          senderType: SenderType.contact,
          primaryCategory: 'contacts',
        ),
      ]);
      addTearDown(repo.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: ContactChatPage(
              normalizedAddress: '09123456789',
              displayName: 'علی رضایی',
              rawAddress: '09123456789',
              repository: repo,
              smsSource: smsSource,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('علی رضایی'), findsOneWidget);
      expect(find.text('09123456789'), findsOneWidget);
      expect(find.text('سلام، جلسه کی هست؟'), findsOneWidget);
      expect(find.text('ساعت ۱۱ دفتر هستم.'), findsOneWidget);
      expect(find.text('سیم ۱'), findsOneWidget);
      expect(find.text('سیم ۲'), findsOneWidget);

      final updated = await repo.watchContactConversation('09123456789').first;
      expect(updated.every((m) => m.isRead), isTrue);

      // Verify SIM badge sits at the physical left corner of the bubble.
      final sim2Rect = tester.getRect(find.text('سیم ۲'));
      final bubbleRect = tester.getRect(find.text('ساعت ۱۱ دفتر هستم.'));
      expect(sim2Rect.left, lessThanOrEqualTo(bubbleRect.left + 32));

      // Open 3-dot menu and test Contact Details.
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('جزئیات مخاطب'));
      await tester.pumpAndSettle();
      expect(find.text('کل پیام‌های گفتگو'), findsOneWidget);
      expect(find.text('۲ پیام'), findsOneWidget);

      // Call directly from Details sheet.
      await tester.tap(find.text('تماس با مخاطب'));
      await tester.pumpAndSettle();
      expect(smsSource.lastDialedPhone, '09123456789');

      // Open 3-dot menu and test Search inside chat.
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('جستجو در چت'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'دفتر');
      await tester.pumpAndSettle();

      expect(find.text('سلام، جلسه کی هست؟'), findsNothing);
      expect(find.text('ساعت ۱۱ دفتر هستم.'), findsOneWidget);
    });
  });
}
