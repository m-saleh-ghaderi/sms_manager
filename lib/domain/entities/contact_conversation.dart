import 'package:flutter/foundation.dart';

import 'message_entity.dart';

/// Aggregated conversation summary for a single contact thread.
@immutable
class ContactConversation {
  const ContactConversation({
    required this.normalizedAddress,
    required this.displayName,
    required this.rawAddress,
    required this.lastMessage,
    required this.totalCount,
    required this.unreadCount,
    required this.isPinned,
    required this.hasContactName,
  });

  final String normalizedAddress;
  final String displayName;
  final String rawAddress;
  final MessageEntity lastMessage;
  final int totalCount;
  final int unreadCount;
  final bool isPinned;
  final bool hasContactName;
}
