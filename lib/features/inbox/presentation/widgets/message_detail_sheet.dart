import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../domain/entities/message_entity.dart';
import '../../../../domain/repositories/message_repository.dart';

/// Opens a draggable bottom sheet displaying full SMS details and user actions.
Future<void> showMessageDetailSheet({
  required BuildContext context,
  required MessageEntity message,
  required IMessageRepository repository,
  Widget? statusBadge,
}) {
  if (!message.isRead) {
    repository.markAsRead(message.smsId);
  }

  var isStarred = message.isStarred;
  var isPinned = message.isPinned;
  String? pinErrorMessage;

  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        final theme = Theme.of(ctx);
        final l10n = ctx.l10n;
        return DraggableScrollableSheet(
          initialChildSize: 0.5,
          minChildSize: 0.3,
          maxChildSize: 0.85,
          expand: false,
          builder: (_, scrollController) => Padding(
            padding: const EdgeInsets.all(20),
            child: ListView(
              controller: scrollController,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        l10n.senderLabel(message.address),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (message.simSlot != null)
                      Chip(
                        label: Text(l10n.simCard(message.simSlot!)),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.receivedAtLabel(message.date),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (statusBadge != null) ...[
                  const SizedBox(height: 10),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: statusBadge,
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    ActionChip(
                      avatar: Icon(
                        isStarred
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        size: 18,
                        color: isStarred ? Colors.amber.shade700 : null,
                      ),
                      label: Text(
                        isStarred ? l10n.starredLabel : l10n.starActionLabel,
                      ),
                      onPressed: () async {
                        final next = !isStarred;
                        await repository.toggleStarred(message.smsId, next);
                        if (!ctx.mounted) return;
                        setSheetState(() => isStarred = next);
                      },
                    ),
                    ActionChip(
                      avatar: Icon(
                        isPinned
                            ? Icons.push_pin_rounded
                            : Icons.push_pin_outlined,
                        size: 18,
                        color: isPinned ? theme.colorScheme.secondary : null,
                      ),
                      label: Text(
                        isPinned ? l10n.pinnedLabel : l10n.pinActionLabel,
                      ),
                      onPressed: () async {
                        final next = !isPinned;
                        final allowed = await repository.togglePinned(
                          message.smsId,
                          next,
                        );
                        if (!ctx.mounted) return;
                        if (allowed) {
                          setSheetState(() {
                            isPinned = next;
                            pinErrorMessage = null;
                          });
                        } else {
                          setSheetState(() {
                            pinErrorMessage = l10n.pinLimitReached;
                          });
                        }
                      },
                    ),
                  ],
                ),
                if (pinErrorMessage != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.errorContainer
                          .withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 18,
                          color: theme.colorScheme.error,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            pinErrorMessage!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onErrorContainer,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const Divider(height: 24),
                SelectableText(
                  message.body,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    height: 1.6,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
