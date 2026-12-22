import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sms_manager/core/localization/app_localizations.dart';
import 'package:sms_manager/data/sources/sms_source.dart';
import 'package:sms_manager/domain/entities/message_entity.dart';
import 'package:sms_manager/domain/entities/sms_entity.dart';
import 'package:sms_manager/domain/repositories/message_repository.dart';
import 'package:sms_manager/features/contacts/presentation/pages/contact_chat_page.dart';

class _TrackingRepo implements IMessageRepository {
  _TrackingRepo(this.controller);

  final StreamController<List<MessageEntity>> controller;
  int markReadCalls = 0;

  @override
  Stream<List<MessageEntity>> watchContactConversation(
    String normalizedAddress, {
    int? simSlot,
    String? searchQuery,
  }) =>
      controller.stream;

  @override
  Future<void> markConversationAsRead(String normalizedAddress) async {
    markReadCalls++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSmsSource implements SmsSource {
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
}

void main() {
  testWidgets(
    'ContactChatPage schedules markConversationAsRead outside build and renders stream errors',
    (tester) async {
      final controller = StreamController<List<MessageEntity>>.broadcast();
      final repo = _TrackingRepo(controller);

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: const [Locale('fa'), Locale('en')],
          locale: const Locale('fa'),
          home: ContactChatPage(
            normalizedAddress: '09123456789',
            displayName: 'علی',
            repository: repo,
            smsSource: _FakeSmsSource(),
          ),
        ),
      );
      // Initial initState call = 1.
      expect(repo.markReadCalls, 1);

      // Emit an unread incoming message: should mark read once after frame, not spam on rebuilds.
      controller.add([
        MessageEntity(
          smsId: 101,
          address: '09123456789',
          normalizedAddress: '09123456789',
          body: 'سلام',
          date: DateTime(2026, 12, 22, 10),
          isRead: false,
          primaryCategory: 'contacts',
        ),
      ]);
      await tester.pumpAndSettle();
      expect(repo.markReadCalls, 2);

      // Re-emitting the same unread smsId does not re-trigger markConversationAsRead.
      controller.add([
        MessageEntity(
          smsId: 101,
          address: '09123456789',
          normalizedAddress: '09123456789',
          body: 'سلام',
          date: DateTime(2026, 12, 22, 10),
          isRead: false,
          primaryCategory: 'contacts',
        ),
      ]);
      await tester.pumpAndSettle();
      expect(repo.markReadCalls, 2);

      // Stream error surfaces error state with retry button instead of empty state.
      controller.addError(Exception('db boom'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
      expect(find.byIcon(Icons.refresh), findsOneWidget);

      await controller.close();
    },
  );
}
