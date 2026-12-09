import 'package:flutter/services.dart';

import '../../domain/entities/sms_entity.dart';
import 'sms_source.dart';

/// Android implementation of [SmsSource] communicating with native Kotlin
/// ContentResolver via MethodChannel.
///
/// Features:
/// - Fast native querying directly from `content://sms/inbox`
/// - Accurate dual-SIM detection via SubscriptionManager
/// - Robust error handling
class AndroidSmsSource implements SmsSource {
  const AndroidSmsSource({
    MethodChannel? channel,
  }) : _channel = channel ?? const MethodChannel('com.example.sms_manager/sms');

  final MethodChannel _channel;

  @override
  Future<List<SmsEntity>> readInbox({
    int? afterSmsId,
    int? beforeSmsId,
    DateTime? minDate,
    int limit = 100,
  }) =>
      _readMessages(
        method: 'getInboxSms',
        afterSmsId: afterSmsId,
        beforeSmsId: beforeSmsId,
        minDate: minDate,
        limit: limit,
        isOutgoing: false,
      );

  @override
  Future<List<SmsEntity>> readSent({
    int? afterSmsId,
    int? beforeSmsId,
    DateTime? minDate,
    int limit = 100,
  }) =>
      _readMessages(
        method: 'getSentSms',
        afterSmsId: afterSmsId,
        beforeSmsId: beforeSmsId,
        minDate: minDate,
        limit: limit,
        isOutgoing: true,
      );

  Future<List<SmsEntity>> _readMessages({
    required String method,
    required int? afterSmsId,
    required int? beforeSmsId,
    required DateTime? minDate,
    required int limit,
    required bool isOutgoing,
  }) async {
    try {
      final arguments = <String, dynamic>{'limit': limit};
      if (afterSmsId != null) {
        arguments['afterId'] = afterSmsId;
      }
      if (beforeSmsId != null) {
        arguments['beforeId'] = beforeSmsId;
      }
      if (minDate != null) {
        arguments['minDate'] = minDate.millisecondsSinceEpoch;
      }

      final result = await _channel.invokeListMethod<Map<dynamic, dynamic>>(
        method,
        arguments,
      );

      if (result == null || result.isEmpty) {
        return const [];
      }

      return result.map((item) {
        final map = Map<String, dynamic>.from(item);
        final id = (map['id'] as num?)?.toInt() ?? 0;
        final address = map['address'] as String? ?? '';
        final body = map['body'] as String? ?? '';
        final dateEpoch = (map['date'] as num?)?.toInt() ?? 0;
        final isRead = isOutgoing ? true : (map['isRead'] as bool? ?? false);
        final simSlot = (map['simSlot'] as num?)?.toInt();

        return SmsEntity(
          smsId: id,
          address: address,
          body: body,
          date: DateTime.fromMillisecondsSinceEpoch(dateEpoch),
          isRead: isRead,
          simSlot: simSlot,
          isOutgoing: isOutgoing,
        );
      }).toList();
    } on PlatformException catch (e) {
      throw Exception('Failed to read SMS ($method): ${e.message}');
    }
  }

  @override
  Future<bool> dialNumber(String phoneNumber) async {
    try {
      final opened = await _channel.invokeMethod<bool>(
        'dialNumber',
        {'phone': phoneNumber},
      );
      return opened ?? false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<int> getInboxCount() async {
    try {
      final count = await _channel.invokeMethod<int>('getInboxCount');
      return count ?? 0;
    } on PlatformException catch (e) {
      throw Exception('Failed to get inbox count: ${e.message}');
    }
  }

  @override
  Future<int?> findRecentSmsId({
    required String address,
    required String body,
    DateTime? minDate,
  }) async {
    try {
      final arguments = <String, dynamic>{
        'address': address,
        'body': body,
        if (minDate != null) 'minDate': minDate.millisecondsSinceEpoch,
      };
      final id = await _channel.invokeMethod<num>('findRecentSmsId', arguments);
      return id?.toInt();
    } on PlatformException {
      return null;
    }
  }
}
