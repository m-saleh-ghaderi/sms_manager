import 'package:flutter/foundation.dart';

import '../../core/utils/phone_normalizer.dart';
import '../classifier/message_classifier.dart';
import '../entities/custom_rule.dart';
import '../entities/message_entity.dart';
import '../repositories/message_repository.dart';

/// Summary of a dry-run preview or completed batch reclassification pass.
@immutable
class ReclassificationReport {
  const ReclassificationReport({
    required this.totalScanned,
    required this.movedCount,
    required this.metadataUpdatedCount,
    required this.matchedByCustomRuleCount,
    required this.skippedManualCount,
    required this.targetCategoryCounts,
  });

  final int totalScanned;
  final int movedCount;
  final int metadataUpdatedCount;
  final int matchedByCustomRuleCount;
  final int skippedManualCount;
  final Map<String, int> targetCategoryCounts;
}

/// Re-evaluates all locally persisted messages against the latest contact list,
/// user [CustomRule]s, and [MessageClassifier], while preserving single-message
/// manual overrides (`userOverride == true`) and outgoing chat items.
class ReclassifyMessagesUseCase {
  const ReclassifyMessagesUseCase({
    required this.repository,
    this.classifier = const MessageClassifier(),
    this.contactNumbersLoader,
  });

  final IMessageRepository repository;
  final MessageClassifier classifier;
  final Future<Set<String>> Function()? contactNumbersLoader;

  Future<ReclassificationReport> preview({
    required List<CustomRule> customRules,
  }) =>
      _run(customRules: customRules, dryRun: true);

  Future<ReclassificationReport> execute({
    required List<CustomRule> customRules,
  }) =>
      _run(customRules: customRules, dryRun: false);

  Future<ReclassificationReport> _run({
    required List<CustomRule> customRules,
    required bool dryRun,
  }) async {
    final allMessages = await repository.getAllMessagesForReclassification();
    if (allMessages.isEmpty) {
      return const ReclassificationReport(
        totalScanned: 0,
        movedCount: 0,
        metadataUpdatedCount: 0,
        matchedByCustomRuleCount: 0,
        skippedManualCount: 0,
        targetCategoryCounts: {},
      );
    }

    var contactsLoaded = false;
    var contactNumbers = const <String>{};
    if (contactNumbersLoader != null) {
      try {
        contactNumbers = await contactNumbersLoader!();
        contactsLoaded = true;
      } catch (_) {
        contactsLoaded = false;
      }
    }

    final toUpdate = <MessageEntity>[];
    var movedCount = 0;
    var metadataUpdatedCount = 0;
    var matchedByCustomRuleCount = 0;
    var skippedManualCount = 0;
    final targetCounts = <String, int>{};

    for (final msg in allMessages) {
      if (msg.userOverride) {
        skippedManualCount++;
        continue;
      }

      // Sent SMS messages belong exclusively to contact conversation timelines.
      if (msg.isOutgoing) {
        continue;
      }

      final normalizedAddr = msg.normalizedAddress.isNotEmpty
          ? msg.normalizedAddress
          : normalizePhone(msg.address);

      final resolvedSenderType = contactsLoaded
          ? detectSenderType(msg.address, contactNumbers)
          : msg.senderType;
      final isContact = resolvedSenderType == SenderType.contact;

      final result = classifier.classify(
        body: msg.body,
        senderAddress: msg.address,
        customRules: customRules,
        isContact: isContact,
        normalizedSenderAddress: normalizedAddr,
      );

      if (result.matchedByCustomRule) {
        matchedByCustomRuleCount++;
      }

      final categoryChanged = msg.primaryCategory != result.categoryId;
      final isBankTarget = result.categoryId == 'bank';
      final nextAmount = isBankTarget ? result.amountRial : null;
      final nextTxType = isBankTarget ? result.txType : null;
      final nextBankName = isBankTarget ? result.bankName : null;
      final nextBalance = isBankTarget ? result.balanceRial : null;
      final nextCardTail = isBankTarget ? result.cardTail : null;

      final metadataChanged = msg.senderType != resolvedSenderType ||
          msg.amountRial != nextAmount ||
          msg.txType != nextTxType ||
          msg.bankName != nextBankName ||
          msg.balanceRial != nextBalance ||
          msg.cardTail != nextCardTail;

      if (categoryChanged) {
        movedCount++;
        targetCounts[result.categoryId] =
            (targetCounts[result.categoryId] ?? 0) + 1;
      } else if (metadataChanged) {
        metadataUpdatedCount++;
      }

      if (categoryChanged || metadataChanged) {
        toUpdate.add(
          MessageEntity(
            id: msg.id,
            smsId: msg.smsId,
            address: msg.address,
            normalizedAddress: normalizedAddr,
            body: msg.body,
            date: msg.date,
            isRead: msg.isRead,
            simSlot: msg.simSlot,
            isOutgoing: msg.isOutgoing,
            senderType: resolvedSenderType,
            primaryCategory: result.categoryId,
            isStarred: msg.isStarred,
            isPinned: msg.isPinned,
            amountRial: nextAmount,
            txType: nextTxType,
            bankName: nextBankName,
            balanceRial: nextBalance,
            cardTail: nextCardTail,
            userOverride: false,
          ),
        );
      }
    }

    if (!dryRun && toUpdate.isNotEmpty) {
      await repository.applyReclassificationBatch(toUpdate);
    }

    return ReclassificationReport(
      totalScanned: allMessages.length,
      movedCount: movedCount,
      metadataUpdatedCount: metadataUpdatedCount,
      matchedByCustomRuleCount: matchedByCustomRuleCount,
      skippedManualCount: skippedManualCount,
      targetCategoryCounts: Map.unmodifiable(targetCounts),
    );
  }
}
