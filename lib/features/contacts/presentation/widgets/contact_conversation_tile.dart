import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/utils/jalali_date.dart';
import '../../../../domain/entities/contact_conversation.dart';

/// List tile displaying a contact conversation thread with name, avatar,
/// last message preview, Jalali timestamp, unread count, and pin toggle.
class ContactConversationTile extends StatelessWidget {
  const ContactConversationTile({
    super.key,
    required this.conversation,
    required this.onTap,
    required this.onTogglePin,
  });

  final ContactConversation conversation;
  final VoidCallback onTap;
  final VoidCallback onTogglePin;

  static const List<Color> _avatarPalette = [
    Color(0xFF1E88E5),
    Color(0xFF43A047),
    Color(0xFF8E24AA),
    Color(0xFF00897B),
    Color(0xFFF4511E),
    Color(0xFF3949AB),
    Color(0xFF039BE5),
    Color(0xFF6D4C41),
  ];

  Color _avatarColor() {
    final hash = conversation.normalizedAddress.hashCode.abs();
    return _avatarPalette[hash % _avatarPalette.length];
  }

  String _avatarInitial(AppLocalizations l10n) {
    final trimmed = conversation.displayName.trim();
    if (trimmed.isEmpty) return l10n.isPersian ? '؟' : '?';
    final firstRune = trimmed.runes.first;
    final firstChar = String.fromCharCode(firstRune);
    if (RegExp(r'[0-9+]').hasMatch(firstChar)) {
      return '#';
    }
    return firstChar.toUpperCase();
  }

  String _formatLastDate(AppLocalizations l10n, DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final msgDay = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(msgDay).inDays;

    if (diff == 0) {
      return l10n.formatTimeOnly(dt);
    }
    if (diff == 1) {
      return l10n.yesterday;
    }
    return l10n.formatJalali(JalaliDate.fromDateTime(dt));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final last = conversation.lastMessage;
    final hasUnread = conversation.unreadCount > 0;
    final avatarColor = _avatarColor();

    final previewPrefix = last.isOutgoing ? l10n.youPrefix : '';
    final previewText = '$previewPrefix${last.body.replaceAll('\n', ' ').trim()}';

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      elevation: hasUnread ? 1.5 : 0.4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: conversation.isPinned
              ? theme.colorScheme.secondary.withValues(alpha: 0.5)
              : hasUnread
                  ? theme.colorScheme.primary.withValues(alpha: 0.35)
                  : theme.colorScheme.outlineVariant.withValues(alpha: 0.3),
          width: conversation.isPinned || hasUnread ? 1.1 : 0.6,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: avatarColor.withValues(alpha: 0.16),
                child: Text(
                  _avatarInitial(l10n),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: avatarColor,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (conversation.isPinned) ...[
                          Icon(
                            Icons.push_pin_rounded,
                            size: 14,
                            color: theme.colorScheme.secondary,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Text(
                            conversation.displayName,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight:
                                  hasUnread ? FontWeight.bold : FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _formatLastDate(l10n, last.date),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: hasUnread
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                            fontWeight:
                                hasUnread ? FontWeight.bold : FontWeight.normal,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            previewText,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: hasUnread
                                  ? theme.colorScheme.onSurface
                                  : theme.colorScheme.onSurfaceVariant,
                              fontWeight:
                                  hasUnread ? FontWeight.w500 : FontWeight.normal,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (hasUnread) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              l10n.digits(conversation.unreadCount),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onPrimary,
                                fontWeight: FontWeight.bold,
                                fontSize: 10.5,
                              ),
                            ),
                          ),
                        ],
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 30,
                            minHeight: 30,
                          ),
                          tooltip: conversation.isPinned
                              ? l10n.unpinMessageTooltip
                              : l10n.pinConversationTooltip,
                          onPressed: onTogglePin,
                          icon: Icon(
                            conversation.isPinned
                                ? Icons.push_pin_rounded
                                : Icons.push_pin_outlined,
                            size: 17,
                            color: conversation.isPinned
                                ? theme.colorScheme.secondary
                                : theme.colorScheme.outline,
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
    );
  }
}
