import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/utils/jalali_date.dart';
import '../../core/utils/phone_normalizer.dart';
import '../../domain/classifier/bank_identifier.dart';
import '../../domain/classifier/message_classifier.dart';
import '../../domain/entities/custom_rule.dart';
import '../../domain/entities/message_entity.dart';
import '../../domain/entities/sms_entity.dart';
import '../../domain/repositories/message_repository.dart';
import '../../domain/usecases/reclassify_messages_usecase.dart';
import '../sources/contacts_source.dart';
import '../sources/sms_event_source.dart';
import '../sources/sms_source.dart';

/// Coverage scope for historical SMS backfill.
enum HistorySyncScope {
  none,
  oneYear,
  all,
}

/// Live progress snapshot for backward historical SMS synchronization.
@immutable
class HistorySyncState {
  const HistorySyncState({
    this.isSyncing = false,
    this.importedCount = 0,
    this.oneYearCompleted = false,
    this.fullHistoryCompleted = false,
    this.scope = HistorySyncScope.none,
  });

  final bool isSyncing;
  final int importedCount;
  final bool oneYearCompleted;
  final bool fullHistoryCompleted;
  final HistorySyncScope scope;

  bool get canLoadOlderHistory => oneYearCompleted && !fullHistoryCompleted;

  HistorySyncState copyWith({
    bool? isSyncing,
    int? importedCount,
    bool? oneYearCompleted,
    bool? fullHistoryCompleted,
    HistorySyncScope? scope,
  }) {
    return HistorySyncState(
      isSyncing: isSyncing ?? this.isSyncing,
      importedCount: importedCount ?? this.importedCount,
      oneYearCompleted: oneYearCompleted ?? this.oneYearCompleted,
      fullHistoryCompleted: fullHistoryCompleted ?? this.fullHistoryCompleted,
      scope: scope ?? this.scope,
    );
  }
}

/// Synchronizes SMS messages from the Android inbox into the local database.
///
/// Follows Single Responsibility Principle (SRP):
/// Coordinates reading new messages since the last imported `smsId`,
/// performing one-time checkpointed backward history sync (`Inbox` and `Sent`
/// contacts), resolving sender types from contacts, classifying with
/// [MessageClassifier], and persisting via [IMessageRepository].
class MessageSyncService {
  const MessageSyncService({
    required this.smsSource,
    required this.contactsSource,
    required this.messageRepository,
    this.classifier = const MessageClassifier(),
    this.customRulesProvider,
    this.reclassifyUseCase,
    this.preferencesProvider,
    this.canReclassifyContacts,
    this.nowProvider,
  });

  static const int currentClassifierVersion = 3;
  static const String classifierVersionPrefsKey = 'classifier_rules_version_v1';

  static const String historyOneYearCompletedPrefsKey =
      'history_one_year_done_v1';
  static const String historyFullCompletedPrefsKey = 'history_full_done_v1';
  static const String historyInboxDoneScopePrefsKey =
      'history_inbox_done_scope_v1';
  static const String historySentDoneScopePrefsKey =
      'history_sent_done_scope_v1';
  static const String historyInboxCursorPrefsKey =
      'history_inbox_cursor_id_v1';
  static const String historySentCursorPrefsKey = 'history_sent_cursor_id_v1';

  static const int _historyChunkSize = 400;

  static final Map<int, Future<void>> _activeUpgrades = {};
  static final Map<int, Future<int>> _activeHistorySyncs = {};
  static final Map<int, ValueNotifier<HistorySyncState>> _historyNotifiers = {};

  final SmsSource smsSource;
  final ContactsSource contactsSource;
  final IMessageRepository messageRepository;
  final MessageClassifier classifier;
  final List<CustomRule> Function()? customRulesProvider;
  final ReclassifyMessagesUseCase? reclassifyUseCase;
  final Future<SharedPreferences> Function()? preferencesProvider;
  final Future<bool> Function()? canReclassifyContacts;
  final DateTime Function()? nowProvider;

  ValueListenable<HistorySyncState> get historySyncState =>
      _historyNotifierFor(messageRepository);

  static ValueNotifier<HistorySyncState> _historyNotifierFor(
    IMessageRepository repository,
  ) {
    return _historyNotifiers.putIfAbsent(
      identityHashCode(repository),
      () => ValueNotifier<HistorySyncState>(const HistorySyncState()),
    );
  }

  /// Loads saved history-completion flags from preferences into [historySyncState].
  Future<HistorySyncState> refreshHistorySyncState() async {
    final notifier = _historyNotifierFor(messageRepository);
    final prefsLoader = preferencesProvider;
    if (prefsLoader == null) return notifier.value;

    final prefs = await prefsLoader();
    final oneYearDone =
        prefs.getBool(historyOneYearCompletedPrefsKey) ?? false;
    final fullDone = prefs.getBool(historyFullCompletedPrefsKey) ?? false;
    final updated = notifier.value.copyWith(
      oneYearCompleted: oneYearDone || fullDone,
      fullHistoryCompleted: fullDone,
    );
    notifier.value = updated;
    return updated;
  }

  /// Default 1-year history lower bound aligned cleanly before `InsightsTimeFilter.lastYear`.
  DateTime oneYearHistoryCutoff() {
    final now = nowProvider?.call() ?? DateTime.now();
    return JalaliDate.fromDateTime(now).startOfMonth.addMonths(-12).toDateTime();
  }

  /// Imports new inbox and sent contact SMS messages into local SQLite, and
  /// performs one-time checkpointed backward history sync up to 1 year back.
  ///
  /// Returns the count of newly imported messages (or newly backfilled count).
  Future<int> syncInbox({
    int batchLimit = 500,
    bool includeHistory = true,
  }) async {
    await _runClassifierUpgradeIfNeeded();
    await backfillBankMetadata();

    final latestInboxId = await messageRepository.getLatestSmsId(
      isOutgoing: false,
    );
    final latestSentId = await messageRepository.getLatestSmsId(
      isOutgoing: true,
    );

    final inboxMessages = await _readForwardOrInitialBatch(
      reader: ({int? afterSmsId, required int limit}) => smsSource.readInbox(
        afterSmsId: afterSmsId,
        limit: limit,
      ),
      afterSmsId: latestInboxId,
      batchLimit: batchLimit,
    );
    final sentMessages = await _readForwardOrInitialBatch(
      reader: ({int? afterSmsId, required int limit}) => smsSource.readSent(
        afterSmsId: afterSmsId,
        limit: limit,
      ),
      afterSmsId: latestSentId,
      batchLimit: batchLimit,
    );

    Set<String>? loadedContacts;
    var newlySyncedCount = 0;

    if (inboxMessages.isNotEmpty || sentMessages.isNotEmpty) {
      loadedContacts = await contactsSource.getNormalizedNumbers();

      final entities = <MessageEntity>[
        ...inboxMessages.map((sms) => _buildEntity(sms, loadedContacts!)),
        ...sentMessages
            .where(
              (sms) =>
                  detectSenderType(sms.address, loadedContacts!) ==
                  SenderType.contact,
            )
            .map((sms) => _buildSentContactEntity(sms)),
      ];

      if (entities.isNotEmpty) {
        await messageRepository.upsertMessages(entities);
        newlySyncedCount = entities.length;
      }
    }

    if (includeHistory && preferencesProvider != null) {
      await _syncOneYearHistoryAfterForward(
        freshInstall: latestInboxId == null && latestSentId == null,
        initialInboxCount: inboxMessages.length,
        initialSentCount: sentMessages.length,
        initialMinInboxId: _minSmsId(inboxMessages),
        initialMinSentId: _minSmsId(sentMessages),
        batchLimit: batchLimit,
        cachedContacts: loadedContacts,
      );
    }

    return newlySyncedCount;
  }

  Future<List<SmsEntity>> _readForwardOrInitialBatch({
    required Future<List<SmsEntity>> Function({
      int? afterSmsId,
      required int limit,
    }) reader,
    required int? afterSmsId,
    required int batchLimit,
  }) async {
    if (afterSmsId == null) {
      return reader(afterSmsId: null, limit: batchLimit);
    }

    final collected = <SmsEntity>[];
    var cursor = afterSmsId;
    while (true) {
      final batch = await reader(afterSmsId: cursor, limit: batchLimit);
      if (batch.isEmpty) break;
      collected.addAll(batch);
      if (batch.length < batchLimit) break;

      final maxId = _maxSmsId(batch);
      if (maxId == null || maxId <= cursor) break;
      cursor = maxId;
    }
    return collected;
  }

  Future<void> _syncOneYearHistoryAfterForward({
    required bool freshInstall,
    required int initialInboxCount,
    required int initialSentCount,
    required int? initialMinInboxId,
    required int? initialMinSentId,
    required int batchLimit,
    Set<String>? cachedContacts,
  }) async {
    final prefsLoader = preferencesProvider;
    if (prefsLoader == null) return;
    final prefs = await prefsLoader();

    if (prefs.getBool(historyOneYearCompletedPrefsKey) ?? false) {
      await refreshHistorySyncState();
      return;
    }

    // If this was a brand-new DB and the first pull returned fewer than batchLimit
    // messages in both folders, the entire phone SMS history is already imported.
    if (freshInstall) {
      if (initialInboxCount < batchLimit &&
          !prefs.containsKey(historyInboxDoneScopePrefsKey)) {
        await prefs.setInt(historyInboxDoneScopePrefsKey, 2);
      } else if (initialMinInboxId != null &&
          !prefs.containsKey(historyInboxCursorPrefsKey)) {
        await prefs.setInt(historyInboxCursorPrefsKey, initialMinInboxId);
      }

      if (initialSentCount < batchLimit &&
          !prefs.containsKey(historySentDoneScopePrefsKey)) {
        await prefs.setInt(historySentDoneScopePrefsKey, 2);
      } else if (initialMinSentId != null &&
          !prefs.containsKey(historySentCursorPrefsKey)) {
        await prefs.setInt(historySentCursorPrefsKey, initialMinSentId);
      }

      if ((prefs.getInt(historyInboxDoneScopePrefsKey) ?? 0) >= 2 &&
          (prefs.getInt(historySentDoneScopePrefsKey) ?? 0) >= 2) {
        await prefs.setBool(historyOneYearCompletedPrefsKey, true);
        await prefs.setBool(historyFullCompletedPrefsKey, true);
        await refreshHistorySyncState();
        return;
      }
    }

    await syncHistory(
      fullHistory: false,
      cachedContacts: cachedContacts,
    );
  }

  /// Synchronizes older SMS (`Inbox` and `Sent` contacts) backwards in bounded
  /// chunks, persisting progress after every batch so completed history is
  /// never re-scanned on future launches.
  Future<int> syncHistory({
    bool fullHistory = false,
    int chunkSize = _historyChunkSize,
    Set<String>? cachedContacts,
  }) async {
    final repoKey = identityHashCode(messageRepository);
    final inFlight = _activeHistorySyncs[repoKey];
    if (inFlight != null) {
      await inFlight;
      if (!fullHistory) return 0;
    }

    if (canReclassifyContacts != null && !(await canReclassifyContacts!())) {
      return 0;
    }

    final prefsLoader = preferencesProvider;
    final prefs = prefsLoader != null ? await prefsLoader() : null;
    final targetScopeInt = fullHistory ? 2 : 1;

    if (prefs != null) {
      final alreadyDone = fullHistory
          ? (prefs.getBool(historyFullCompletedPrefsKey) ?? false)
          : (prefs.getBool(historyOneYearCompletedPrefsKey) ?? false);
      if (alreadyDone) {
        await refreshHistorySyncState();
        return 0;
      }
    }

    final future = _executeHistoryBackfill(
      prefs: prefs,
      fullHistory: fullHistory,
      targetScopeInt: targetScopeInt,
      chunkSize: chunkSize,
      cachedContacts: cachedContacts,
    );

    _activeHistorySyncs[repoKey] = future;
    try {
      return await future;
    } finally {
      if (identical(_activeHistorySyncs[repoKey], future)) {
        _activeHistorySyncs.remove(repoKey);
      }
    }
  }

  Future<int> _executeHistoryBackfill({
    required SharedPreferences? prefs,
    required bool fullHistory,
    required int targetScopeInt,
    required int chunkSize,
    Set<String>? cachedContacts,
  }) async {
    final notifier = _historyNotifierFor(messageRepository);
    final scope = fullHistory ? HistorySyncScope.all : HistorySyncScope.oneYear;
    final minDate = fullHistory ? null : oneYearHistoryCutoff();

    notifier.value = notifier.value.copyWith(
      isSyncing: true,
      importedCount: 0,
      scope: scope,
    );

    var totalImported = 0;
    var contactNumbers = cachedContacts;

    Future<Set<String>> ensureContacts() async {
      return contactNumbers ??= await contactsSource.getNormalizedNumbers();
    }

    try {
      final inboxDoneScope = prefs?.getInt(historyInboxDoneScopePrefsKey) ?? 0;
      if (inboxDoneScope < targetScopeInt) {
        final inboxResult = await _backfillFolder(
          isOutgoing: false,
          minDate: minDate,
          chunkSize: chunkSize,
          initialCursor: prefs?.getInt(historyInboxCursorPrefsKey),
          saveCursor: (id) async {
            if (prefs != null) {
              await prefs.setInt(historyInboxCursorPrefsKey, id);
            }
          },
          reader: ({int? beforeSmsId, DateTime? minDate, required int limit}) =>
              smsSource.readInbox(
            beforeSmsId: beforeSmsId,
            minDate: minDate,
            limit: limit,
          ),
          transformBatch: (batch) async {
            final contacts = await ensureContacts();
            return batch.map((sms) => _buildEntity(sms, contacts)).toList();
          },
          onChunkPersisted: (count) {
            totalImported += count;
            notifier.value = notifier.value.copyWith(importedCount: totalImported);
          },
        );

        if (prefs != null && inboxResult.completed) {
          final doneValue = inboxResult.reachedBeginningOfTable
              ? 2
              : math.max(inboxDoneScope, targetScopeInt);
          await prefs.setInt(historyInboxDoneScopePrefsKey, doneValue);
        }
      }

      final sentDoneScope = prefs?.getInt(historySentDoneScopePrefsKey) ?? 0;
      if (sentDoneScope < targetScopeInt) {
        final sentResult = await _backfillFolder(
          isOutgoing: true,
          minDate: minDate,
          chunkSize: chunkSize,
          initialCursor: prefs?.getInt(historySentCursorPrefsKey),
          saveCursor: (id) async {
            if (prefs != null) {
              await prefs.setInt(historySentCursorPrefsKey, id);
            }
          },
          reader: ({int? beforeSmsId, DateTime? minDate, required int limit}) =>
              smsSource.readSent(
            beforeSmsId: beforeSmsId,
            minDate: minDate,
            limit: limit,
          ),
          transformBatch: (batch) async {
            final contacts = await ensureContacts();
            return batch
                .where(
                  (sms) =>
                      detectSenderType(sms.address, contacts) ==
                      SenderType.contact,
                )
                .map((sms) => _buildSentContactEntity(sms))
                .toList();
          },
          onChunkPersisted: (count) {
            totalImported += count;
            notifier.value = notifier.value.copyWith(importedCount: totalImported);
          },
        );

        if (prefs != null && sentResult.completed) {
          final doneValue = sentResult.reachedBeginningOfTable
              ? 2
              : math.max(sentDoneScope, targetScopeInt);
          await prefs.setInt(historySentDoneScopePrefsKey, doneValue);
        }
      }

      if (prefs != null) {
        final finalInboxScope =
            prefs.getInt(historyInboxDoneScopePrefsKey) ?? 0;
        final finalSentScope = prefs.getInt(historySentDoneScopePrefsKey) ?? 0;
        final oneYearDone = finalInboxScope >= 1 && finalSentScope >= 1;
        final fullDone = finalInboxScope >= 2 && finalSentScope >= 2;
        if (oneYearDone || fullDone) {
          await prefs.setBool(historyOneYearCompletedPrefsKey, true);
        }
        if (fullDone) {
          await prefs.setBool(historyFullCompletedPrefsKey, true);
        }
        notifier.value = HistorySyncState(
          isSyncing: false,
          importedCount: totalImported,
          oneYearCompleted: oneYearDone || fullDone,
          fullHistoryCompleted: fullDone,
          scope: HistorySyncScope.none,
        );
      } else {
        notifier.value = HistorySyncState(
          isSyncing: false,
          importedCount: totalImported,
          oneYearCompleted: true,
          fullHistoryCompleted: fullHistory,
          scope: HistorySyncScope.none,
        );
      }
      return totalImported;
    } catch (_) {
      notifier.value = notifier.value.copyWith(
        isSyncing: false,
        scope: HistorySyncScope.none,
      );
      return totalImported;
    }
  }

  Future<({bool completed, bool reachedBeginningOfTable})> _backfillFolder({
    required bool isOutgoing,
    required DateTime? minDate,
    required int chunkSize,
    required int? initialCursor,
    required Future<void> Function(int cursorId) saveCursor,
    required Future<List<SmsEntity>> Function({
      int? beforeSmsId,
      DateTime? minDate,
      required int limit,
    }) reader,
    required Future<List<MessageEntity>> Function(List<SmsEntity> batch)
        transformBatch,
    required void Function(int persistedCount) onChunkPersisted,
  }) async {
    var cursor = initialCursor;

    while (true) {
      final batch = await reader(
        beforeSmsId: cursor,
        minDate: minDate,
        limit: chunkSize,
      );

      if (batch.isNotEmpty) {
        final entities = await transformBatch(batch);
        if (entities.isNotEmpty) {
          await messageRepository.upsertMessages(entities);
          onChunkPersisted(entities.length);
        }

        final minBatchId = _minSmsId(batch);
        if (minBatchId == null || (cursor != null && minBatchId >= cursor)) {
          return (completed: true, reachedBeginningOfTable: minDate == null);
        }
        cursor = minBatchId;
        await saveCursor(cursor);
      }

      if (batch.length < chunkSize) {
        if (minDate == null) {
          return (completed: true, reachedBeginningOfTable: true);
        }
        // Check cheaply whether any older SMS exists below the 1-year cutoff
        // so the "load older than 1 year" button only appears when needed.
        final olderProbe = await reader(
          beforeSmsId: cursor,
          minDate: null,
          limit: 1,
        );
        return (
          completed: true,
          reachedBeginningOfTable: olderProbe.isEmpty,
        );
      }

      // Yield a microtask/frame tick between chunks so UI streams stay responsive.
      await Future<void>.delayed(Duration.zero);
    }
  }

  static int? _minSmsId(List<SmsEntity> messages) {
    if (messages.isEmpty) return null;
    var minId = messages.first.smsId;
    for (final m in messages.skip(1)) {
      if (m.smsId < minId) minId = m.smsId;
    }
    return minId;
  }

  static int? _maxSmsId(List<SmsEntity> messages) {
    if (messages.isEmpty) return null;
    var maxId = messages.first.smsId;
    for (final m in messages.skip(1)) {
      if (m.smsId > maxId) maxId = m.smsId;
    }
    return maxId;
  }

  Future<void> _runClassifierUpgradeIfNeeded() async {
    final useCase = reclassifyUseCase;
    final prefsLoader = preferencesProvider;
    if (useCase == null || prefsLoader == null) return;

    final repoKey = identityHashCode(messageRepository);
    final inFlight = _activeUpgrades[repoKey];
    if (inFlight != null) {
      await inFlight;
      return;
    }

    final future = () async {
      final prefs = await prefsLoader();
      final savedVersion = prefs.getInt(classifierVersionPrefsKey) ?? 1;
      if (savedVersion >= currentClassifierVersion) return;

      if (canReclassifyContacts != null && !(await canReclassifyContacts!())) {
        return;
      }

      await useCase.execute(
        customRules: customRulesProvider?.call() ?? const <CustomRule>[],
      );
      await prefs.setInt(classifierVersionPrefsKey, currentClassifierVersion);
    }();

    _activeUpgrades[repoKey] = future;
    try {
      await future;
    } catch (_) {
      // Leave upgrade un-stamped on transient failures so next sync retries cleanly.
    } finally {
      if (identical(_activeUpgrades[repoKey], future)) {
        _activeUpgrades.remove(repoKey);
      }
    }
  }

  MessageEntity _buildSentContactEntity(SmsEntity sms) {
    return MessageEntity(
      smsId: sms.smsId,
      address: sms.address,
      normalizedAddress: normalizePhone(sms.address),
      body: sms.body,
      date: sms.date,
      isRead: true,
      simSlot: sms.simSlot,
      isOutgoing: true,
      senderType: SenderType.contact,
      primaryCategory: 'contacts',
    );
  }

  /// Populates `bankName`, `balanceRial`, and `cardTail` for existing `'bank'`
  /// messages stored prior to schema v2.
  Future<int> backfillBankMetadata() async {
    final pending = await messageRepository.getBankMessagesNeedingBackfill();
    if (pending.isEmpty) return 0;

    final updated = pending.map((msg) {
      final result = classifier.classify(
        body: msg.body,
        senderAddress: msg.address,
      );
      final resolvedBank = result.bankName ??
          BankIdentifier.resolveBankName(
            rawBody: msg.body,
            rawAddress: msg.address,
          );
      return msg.copyWith(
        amountRial: result.amountRial ?? msg.amountRial,
        txType: result.txType ?? msg.txType,
        bankName: resolvedBank,
        balanceRial: result.balanceRial ?? msg.balanceRial,
        cardTail: result.cardTail ?? msg.cardTail,
      );
    }).toList();

    await messageRepository.updateBankMetadataBatch(updated);
    return updated.length;
  }

  /// Classifies and persists a single live-received SMS payload immediately.
  Future<MessageEntity> syncSingleMessage(IncomingSmsPayload payload) async {
    final resolvedSmsId = await _resolveIncomingSmsId(payload);
    final contactNumbers = await contactsSource.getNormalizedNumbers();

    final sms = SmsEntity(
      smsId: resolvedSmsId,
      address: payload.address,
      body: payload.body,
      date: payload.date,
      isRead: false,
      simSlot: payload.simSlot,
    );

    final entity = _buildEntity(sms, contactNumbers);
    await messageRepository.upsertMessages([entity]);
    return entity;
  }

  Future<int> _resolveIncomingSmsId(IncomingSmsPayload payload) async {
    final minDate = payload.date.subtract(const Duration(minutes: 1));
    const delays = [
      Duration(milliseconds: 250),
      Duration(milliseconds: 450),
    ];

    for (final delay in delays) {
      await Future<void>.delayed(delay);
      final foundId = await smsSource.findRecentSmsId(
        address: payload.address,
        body: payload.body,
        minDate: minDate,
      );
      if (foundId != null && foundId > 0) {
        return foundId;
      }
    }

    // Fallback temporary negative ID; cleaned up on the next batch syncInbox().
    final millis = payload.date.millisecondsSinceEpoch;
    return millis > 0 ? -millis : -DateTime.now().millisecondsSinceEpoch;
  }

  MessageEntity _buildEntity(SmsEntity sms, Set<String> contactNumbers) {
    final normalized = normalizePhone(sms.address);
    final senderType = detectSenderType(sms.address, contactNumbers);
    final customRules = customRulesProvider?.call() ?? const <CustomRule>[];

    // Evaluate user custom rules first, falling back to 'contacts' or built-in
    // automatic classifier rules.
    final result = classifier.classify(
      body: sms.body,
      senderAddress: sms.address,
      customRules: customRules,
      isContact: senderType == SenderType.contact,
      normalizedSenderAddress: normalized,
    );

    return MessageEntity(
      smsId: sms.smsId,
      address: sms.address,
      normalizedAddress: normalized,
      body: sms.body,
      date: sms.date,
      isRead: sms.isRead,
      simSlot: sms.simSlot,
      senderType: senderType,
      primaryCategory: result.categoryId,
      amountRial: result.amountRial,
      txType: result.txType,
      bankName: result.bankName,
      balanceRial: result.balanceRial,
      cardTail: result.cardTail,
    );
  }
}
