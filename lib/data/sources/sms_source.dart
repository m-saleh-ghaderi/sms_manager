import '../../domain/entities/sms_entity.dart';

/// Abstract contract for reading SMS messages from the device storage.
///
/// Follows Dependency Inversion Principle (DIP):
/// Allows switching between Android ContentResolver, Telephony, or mock data sources
/// without modifying higher layer business logic.
abstract interface class SmsSource {
  /// Reads inbox SMS messages.
  ///
  /// - If [afterSmsId] is provided, only messages with `_id > afterSmsId` are returned.
  /// - If [beforeSmsId] is provided, only messages with `_id < beforeSmsId` are returned.
  /// - If [minDate] is provided, only messages with `date >= minDate` are returned.
  /// - [limit] defines the maximum batch size.
  Future<List<SmsEntity>> readInbox({
    int? afterSmsId,
    int? beforeSmsId,
    DateTime? minDate,
    int limit = 100,
  });

  /// Reads sent SMS messages (`Telephony.Sms.Sent`).
  ///
  /// Supports [afterSmsId], [beforeSmsId], [minDate], and [limit] identical to [readInbox].
  Future<List<SmsEntity>> readSent({
    int? afterSmsId,
    int? beforeSmsId,
    DateTime? minDate,
    int limit = 100,
  });

  /// Returns the total count of messages currently in the Inbox.
  Future<int> getInboxCount();

  /// Looks up the `_id` of a recently received inbox SMS matching [address] and [body].
  ///
  /// Returns `null` if the Android SMS provider has not persisted it yet.
  Future<int?> findRecentSmsId({
    required String address,
    required String body,
    DateTime? minDate,
  });

  /// Opens the device dialer prefilled with [phoneNumber].
  Future<bool> dialNumber(String phoneNumber);
}
