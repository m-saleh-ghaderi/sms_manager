import '../entities/category_count.dart';
import '../entities/message_entity.dart';

/// Abstract contract for persisting and querying SMS messages locally.
///
/// Follows Dependency Inversion Principle (DIP):
/// Presentation and sync layers depend on this interface rather than Drift directly.
abstract interface class IMessageRepository {
  /// Maximum number of pinned messages allowed within each category folder.
  static const int maxPinnedPerCategory = 2;

  /// Returns the highest `smsId` stored in the local database for the given
  /// direction ([isOutgoing]), or `null` if empty.
  Future<int?> getLatestSmsId({bool isOutgoing = false});

  /// Inserts or updates a batch of [messages] while preserving user flags
  /// (`isStarred`, `isPinned`, and manual category overrides) on existing rows.
  Future<void> upsertMessages(List<MessageEntity> messages);

  /// Returns total stored message count, optionally filtered by [simSlot].
  Future<int> getTotalCount({int? simSlot});

  /// Watches total stored message count reactively.
  Stream<int> watchTotalCount({int? simSlot});

  /// Watches the latest messages ordered by date descending.
  Stream<List<MessageEntity>> watchLatest({
    int? simSlot,
    int limit = 300,
    String? searchQuery,
  });

  /// Watches messages belonging to [categoryId] (including virtual IDs like
  /// `'recent'` and `'starred'`).
  Stream<List<MessageEntity>> watchByCategory(
    String categoryId, {
    int? simSlot,
    String? bankName,
    String? searchQuery,
  });

  /// Watches starred messages.
  Stream<List<MessageEntity>> watchStarred({
    int? simSlot,
    String? searchQuery,
  });

  /// Watches chronological messages for a specific contact's [normalizedAddress].
  Stream<List<MessageEntity>> watchContactConversation(
    String normalizedAddress, {
    int? simSlot,
    String? searchQuery,
  });

  /// Marks all unread incoming messages in [normalizedAddress] as read.
  Future<void> markConversationAsRead(String normalizedAddress);

  /// Clears pinned flags for all messages belonging to [normalizedAddress].
  Future<void> unpinConversation(String normalizedAddress);

  /// Watches total and unread counts mapped by category ID (including virtual categories).
  Stream<Map<String, CategoryCount>> watchCategoryCounts({int? simSlot});

  /// Watches bank category messages within `[startDate, endDate]` ordered newest-first.
  Stream<List<MessageEntity>> watchBankTransactions({
    int? simSlot,
    String? bankName,
    DateTime? startDate,
    DateTime? endDate,
  });

  /// Watches distinct canonical bank names present in local bank messages.
  ///
  /// When [onlyWithFinancialData] is `true`, only banks having at least one
  /// parsed transaction (`amountRial > 0` and valid `txType`) or parsed balance
  /// are returned (used by `InsightsPage`), keeping `'سایر بانک‌ها'` last.
  Stream<List<String>> watchDistinctBanks({
    int? simSlot,
    bool onlyWithFinancialData = false,
  });

  /// Watches bank messages containing a parsed balance ordered newest-first.
  Stream<List<MessageEntity>> watchBankBalanceMessages({
    int? simSlot,
    String? bankName,
  });

  /// Returns stored `'bank'` messages whose bank metadata (`bankName`) is missing.
  Future<List<MessageEntity>> getBankMessagesNeedingBackfill();

  /// Updates extracted bank metadata (`bankName`, `amountRial`, `txType`,
  /// `balanceRial`, `cardTail`) for a batch of existing rows.
  Future<void> updateBankMetadataBatch(List<MessageEntity> updated);

  /// Deletes messages whose `smsId` falls within `[minSmsId, maxSmsId]` inclusive.
  Future<int> deleteBySmsIdRange(int minSmsId, int maxSmsId);

  /// Sets the starred state for the message with [smsId].
  Future<void> toggleStarred(int smsId, bool isStarred);

  /// Sets the pinned state for the message with [smsId].
  ///
  /// When [isPinned] is `true`, enforces [maxPinnedPerCategory] for the
  /// message's `primaryCategory` and returns `false` if the limit is reached.
  Future<bool> togglePinned(int smsId, bool isPinned);

  /// Marks the message with [smsId] as read locally.
  Future<void> markAsRead(int smsId);

  /// Returns all locally stored messages for classification preview/execution.
  Future<List<MessageEntity>> getAllMessagesForReclassification();

  /// Atomically updates category, bank metadata, and pin overflow across
  /// a batch of reclassified messages.
  Future<void> applyReclassificationBatch(List<MessageEntity> updated);

  /// Updates the primary category for the message with [smsId].
  Future<void> updateCategory(
    int smsId,
    String categoryId, {
    bool userOverride = true,
  });
}
