import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_semantic_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../domain/entities/message_entity.dart';

/// Chat-style message bubble for a contact conversation.
///
/// Displays sent (`isOutgoing`) vs received styling, message body with optional
/// search highlight, send/receive date & time, and a SIM slot badge positioned
/// strictly in the bottom-left corner of the bubble.
class ChatMessageBubble extends StatelessWidget {
  const ChatMessageBubble({
    super.key,
    required this.message,
    this.highlightQuery = '',
  });

  final MessageEntity message;
  final String highlightQuery;

  TextSpan _buildHighlightedBody(
    ThemeData theme,
    AppSemanticColors semantic,
    Color textColor,
  ) {
    final baseStyle = theme.textTheme.bodyMedium?.copyWith(
      color: textColor,
      height: 1.48,
    );
    final query = highlightQuery.trim();
    if (query.isEmpty) {
      return TextSpan(text: message.body, style: baseStyle);
    }

    final lowerBody = message.body.toLowerCase();
    final lowerQuery = query.toLowerCase();
    final spans = <TextSpan>[];
    var start = 0;

    while (true) {
      final index = lowerBody.indexOf(lowerQuery, start);
      if (index == -1) {
        if (start < message.body.length) {
          spans.add(TextSpan(text: message.body.substring(start)));
        }
        break;
      }
      if (index > start) {
        spans.add(TextSpan(text: message.body.substring(start, index)));
      }
      spans.add(
        TextSpan(
          text: message.body.substring(index, index + query.length),
          style: baseStyle?.copyWith(
            backgroundColor: semantic.searchHighlight,
            fontWeight: FontWeight.bold,
          ),
        ),
      );
      start = index + query.length;
    }

    return TextSpan(style: baseStyle, children: spans);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final l10n = context.l10n;
    final isOutgoing = message.isOutgoing;
    final maxWidth = MediaQuery.sizeOf(context).width * 0.78;

    final bubbleColor = isOutgoing
        ? theme.colorScheme.primaryContainer
        : theme.colorScheme.surfaceContainerLow;
    final textColor = isOutgoing
        ? theme.colorScheme.onPrimaryContainer
        : theme.colorScheme.onSurface;
    final metaColor = isOutgoing
        ? theme.colorScheme.onPrimaryContainer.withValues(alpha: 0.75)
        : theme.colorScheme.onSurfaceVariant;

    final radius = BorderRadius.only(
      topLeft: const Radius.circular(16),
      topRight: const Radius.circular(16),
      bottomLeft: Radius.circular(isOutgoing ? 16 : 4),
      bottomRight: Radius.circular(isOutgoing ? 4 : 16),
    );

    return Align(
      alignment: isOutgoing ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: maxWidth, minWidth: 96),
        margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: radius,
          border: Border.all(
            color: isOutgoing
                ? theme.colorScheme.primary.withValues(alpha: 0.25)
                : semantic.cardBorder,
            width: 0.9,
          ),
        ),
        child: InkWell(
          borderRadius: radius,
          onLongPress: () async {
            await Clipboard.setData(ClipboardData(text: message.body));
            HapticFeedback.selectionClick();
            if (!context.mounted) return;
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(l10n.messageCopied),
                  duration: const Duration(seconds: 2),
                ),
              );
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text.rich(
                  _buildHighlightedBody(theme, semantic, textColor),
                  textAlign: TextAlign.start,
                ),
                const SizedBox(height: 8),
                // Bottom metadata row: LTR forces SIM badge into physical bottom-left
                // and send/receive timestamp onto the bottom-right of every bubble.
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (message.simSlot != null)
                        _SimCornerBadge(
                          simSlot: message.simSlot!,
                          isOutgoing: isOutgoing,
                        )
                      else
                        const SizedBox.shrink(),
                      const SizedBox(width: 10),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isOutgoing
                                ? Icons.call_made_rounded
                                : Icons.call_received_rounded,
                            size: 12,
                            color: metaColor,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            l10n.formatDateTimeNumeric(message.date),
                            style: AppTextStyles.tabular(
                              theme.textTheme.labelSmall?.copyWith(
                                color: metaColor,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SimCornerBadge extends StatelessWidget {
  const _SimCornerBadge({
    required this.simSlot,
    required this.isOutgoing,
  });

  final int simSlot;
  final bool isOutgoing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final isSimOne = simSlot == 1;
    final bgColor = isSimOne
        ? theme.colorScheme.primary.withValues(alpha: isOutgoing ? 0.16 : 0.12)
        : theme.colorScheme.tertiary.withValues(alpha: isOutgoing ? 0.18 : 0.14);
    final fgColor =
        isSimOne ? theme.colorScheme.primary : theme.colorScheme.tertiary;

    return Directionality(
      textDirection: l10n.isPersian ? TextDirection.rtl : TextDirection.ltr,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.sim_card_outlined, size: 11, color: fgColor),
            const SizedBox(width: 3),
            Text(
              l10n.simBadge(simSlot),
              style: theme.textTheme.labelSmall?.copyWith(
                color: fgColor,
                fontWeight: FontWeight.bold,
                fontSize: 10,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
