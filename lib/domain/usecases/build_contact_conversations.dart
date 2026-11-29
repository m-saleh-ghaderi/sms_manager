import '../../core/utils/text_normalizer.dart';
import '../entities/contact_conversation.dart';
import '../entities/message_entity.dart';

/// Groups flat `'contacts'` messages into sorted per-contact conversations.
///
/// Pinned conversations float to the top, followed by newest activity.
/// When [searchQuery] is non-empty, matches against contact display name,
/// phone number, or any message body in the thread.
List<ContactConversation> buildContactConversations({
  required List<MessageEntity> messages,
  required Map<String, String> contactNamesByPhone,
  String searchQuery = '',
}) {
  if (messages.isEmpty) return const [];

  final grouped = <String, List<MessageEntity>>{};
  for (final msg in messages) {
    final key =
        msg.normalizedAddress.isNotEmpty ? msg.normalizedAddress : msg.address;
    grouped.putIfAbsent(key, () => <MessageEntity>[]).add(msg);
  }

  final normalizedQuery = normalizeText(searchQuery);
  final conversations = <ContactConversation>[];

  for (final entry in grouped.entries) {
    final thread = entry.value..sort((a, b) => b.date.compareTo(a.date));
    final latest = thread.first;
    final savedName = contactNamesByPhone[entry.key]?.trim() ?? '';
    final hasContactName = savedName.isNotEmpty;
    final displayName = hasContactName
        ? savedName
        : (latest.address.isNotEmpty ? latest.address : entry.key);

    if (normalizedQuery.isNotEmpty) {
      final matchesHeader = normalizeText(displayName).contains(normalizedQuery) ||
          normalizeText(entry.key).contains(normalizedQuery) ||
          normalizeText(latest.address).contains(normalizedQuery);
      final matchesBody = thread.any(
        (m) => normalizeText(m.body).contains(normalizedQuery),
      );
      if (!matchesHeader && !matchesBody) {
        continue;
      }
    }

    var unread = 0;
    var isPinned = false;
    for (final m in thread) {
      if (!m.isRead && !m.isOutgoing) unread++;
      if (m.isPinned) isPinned = true;
    }

    conversations.add(
      ContactConversation(
        normalizedAddress: entry.key,
        displayName: displayName,
        rawAddress: latest.address.isNotEmpty ? latest.address : entry.key,
        lastMessage: latest,
        totalCount: thread.length,
        unreadCount: unread,
        isPinned: isPinned,
        hasContactName: hasContactName,
      ),
    );
  }

  conversations.sort((a, b) {
    if (a.isPinned != b.isPinned) {
      return a.isPinned ? -1 : 1;
    }
    return b.lastMessage.date.compareTo(a.lastMessage.date);
  });

  return conversations;
}
