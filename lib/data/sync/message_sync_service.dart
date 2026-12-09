import 'package:shared_preferences/shared_preferences.dart';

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

/// Synchronizes SMS messages from the Android inbox into the local database.
///
/// Follows Single Responsibility Principle (SRP):
/// Coordinates reading new messages since the last imported `smsId`,
/// resolving sender types from contacts, classifying with [MessageClassifier],
/// and persisting them via [IMessageRepository].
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
  });

  static const int currentClassifierVersion = 3;
  static const String classifierVersionPrefsKey = 'classifier_rules_version_v1';

  static final Map<int, Future<void>> _activeUpgrades = {};

  final SmsSource smsSource;
  final ContactsSource contactsSource;
  final IMessageRepository messageRepository;
  final MessageClassifier classifier;
  final List<CustomRule> Function()? customRulesProvider;
  final ReclassifyMessagesUseCase? reclassifyUseCase;
  final Future<SharedPreferences> Function()? preferencesProvider;
  final Future<bool> Function()? canReclassifyContacts;

  /// Imports new inbox and sent contact SMS messages into local SQLite.
  ///
  /// Also ensures previously synced bank SMS have extracted bank/balance metadata
  /// and runs one-time classifier rule upgrades when configured.
  /// Returns the total number of synced messages.
  Future<int> syncInbox({int batchLimit = 500}) async {
    await _runClassifierUpgradeIfNeeded();
    await backfillBankMetadata();

    final latestInboxId = await messageRepository.getLatestSmsId(
      isOutgoing: false,
    );
    final latestSentId = await messageRepository.getLatestSmsId(
      isOutgoing: true,
    );

    final inboxMessages = await smsSource.readInbox(
      afterSmsId: latestInboxId,
      limit: batchLimit,
    );
    final sentMessages = await smsSource.readSent(
      afterSmsId: latestSentId,
      limit: batchLimit,
    );

    if (inboxMessages.isEmpty && sentMessages.isEmpty) {
      return 0;
    }

    final contactNumbers = await contactsSource.getNormalizedNumbers();

    final entities = <MessageEntity>[
      ...inboxMessages.map((sms) => _buildEntity(sms, contactNumbers)),
      ...sentMessages
          .where(
            (sms) =>
                detectSenderType(sms.address, contactNumbers) ==
                SenderType.contact,
          )
          .map((sms) => _buildSentContactEntity(sms)),
    ];

    if (entities.isEmpty) {
      return 0;
    }

    await messageRepository.upsertMessages(entities);
    return entities.length;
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
