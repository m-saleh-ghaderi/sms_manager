import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sms_manager/core/constants/app_constants.dart';
import 'package:sms_manager/data/db/app_database.dart';
import 'package:sms_manager/data/repositories/drift_message_repository.dart';
import 'package:sms_manager/domain/entities/message_entity.dart';
import 'package:sms_manager/domain/repositories/message_repository.dart';
import 'package:sms_manager/features/inbox/presentation/widgets/message_list_panel.dart';

class _LimitRejectingRepository implements IMessageRepository {
  _LimitRejectingRepository(this.messages);

  final List<MessageEntity> messages;

  @override
  Stream<List<MessageEntity>> watchLatest({
    int? simSlot,
    int limit = 300,
    String? searchQuery,
  }) =>
      Stream.value(messages);

  @override
  Future<bool> togglePinned(int smsId, bool isPinned) async => !isPinned;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

MessageEntity _msg({
  required int smsId,
  required String category,
  required DateTime date,
}) {
  return MessageEntity(
    smsId: smsId,
    address: 'Sender$smsId',
    normalizedAddress: 'sender$smsId',
    body: 'متن پیام آزمایشی شماره $smsId',
    date: date,
    isRead: true,
    primaryCategory: category,
  );
}

void main() {
  test('AppConstants excludes pinned folder and keeps starred folder', () {
    final ids = AppConstants.mockCategories.map((c) => c.id).toList();
    expect(ids.contains('pinned'), isFalse);
    expect(ids.contains('starred'), isTrue);
  });

  group('DriftMessageRepository pin rules', () {
    late AppDatabase db;
    late DriftMessageRepository repo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      repo = DriftMessageRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('enforces max 2 pinned per category and floats pinned inside folder',
        () async {
      final base = DateTime(2026, 11, 20, 10);
      await repo.upsertMessages([
        _msg(smsId: 1, category: 'discount', date: base),
        _msg(
          smsId: 2,
          category: 'discount',
          date: base.add(const Duration(hours: 1)),
        ),
        _msg(
          smsId: 3,
          category: 'discount',
          date: base.add(const Duration(hours: 2)),
        ),
        _msg(
          smsId: 4,
          category: 'bank',
          date: base.add(const Duration(hours: 3)),
        ),
      ]);

      expect(await repo.togglePinned(1, true), isTrue);
      expect(await repo.togglePinned(2, true), isTrue);

      // 3rd pin in the same category is rejected.
      expect(await repo.togglePinned(3, true), isFalse);

      // Pinning in another category still succeeds independently.
      expect(await repo.togglePinned(4, true), isTrue);

      // Inside 'discount', pinned messages (2, 1) appear above newer unpinned (3).
      final discountMessages = await repo.watchByCategory('discount').first;
      expect(discountMessages.map((m) => m.smsId).toList(), [2, 1, 3]);

      // In general inbox ('watchLatest'), messages remain chronological (4, 3, 2, 1).
      final latestMessages = await repo.watchLatest().first;
      expect(latestMessages.map((m) => m.smsId).toList(), [4, 3, 2, 1]);

      // Unpinning one message frees a slot for message 3.
      expect(await repo.togglePinned(1, false), isTrue);
      expect(await repo.togglePinned(3, true), isTrue);

      final updatedDiscount = await repo.watchByCategory('discount').first;
      expect(updatedDiscount.map((m) => m.smsId).toList(), [3, 2, 1]);

      final counts = await repo.watchCategoryCounts().first;
      expect(counts.containsKey('pinned'), isFalse);
    });
  });

  testWidgets('MessageListPanel shows SnackBar when pin limit is reached',
      (tester) async {
    final repo = _LimitRejectingRepository([
      _msg(smsId: 10, category: 'discount', date: DateTime(2026, 11, 28)),
    ]);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MessageListPanel(
            repository: repo,
            streamFactory: (sim, query) => repo.watchLatest(
              simSlot: sim,
              searchQuery: query,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('پین کردن پیام'));
    await tester.pump();

    expect(
      find.text('حداکثر ۲ پیام قابل پین کردن است'),
      findsOneWidget,
    );
  });
}
