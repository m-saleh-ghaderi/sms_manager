import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/app_dependencies.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_semantic_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/jalali_date.dart';
import '../../../../data/sources/sms_source.dart';
import '../../../../domain/entities/message_entity.dart';
import '../../../../domain/repositories/message_repository.dart';
import '../widgets/chat_message_bubble.dart';

enum _ChatMenuAction {
  search,
  details,
  call,
  simFilter,
}

/// Read-only two-way SMS chat history screen for a single contact.
///
/// Shows chronological incoming & outgoing bubbles with date separators,
/// send/receive timestamps, SIM slot badges at bottom-left, and a 3-dot
/// menu for in-chat search, contact details, direct dialing, and SIM filtering.
class ContactChatPage extends StatefulWidget {
  const ContactChatPage({
    super.key,
    required this.normalizedAddress,
    this.displayName,
    this.rawAddress,
    this.initialSimFilter,
    this.repository,
    this.smsSource,
  });

  final String normalizedAddress;
  final String? displayName;
  final String? rawAddress;
  final int? initialSimFilter;
  final IMessageRepository? repository;
  final SmsSource? smsSource;

  @override
  State<ContactChatPage> createState() => _ContactChatPageState();
}

class _ContactChatPageState extends State<ContactChatPage> {
  late final IMessageRepository _repository;
  late final SmsSource _smsSource;

  final TextEditingController _searchController = TextEditingController();
  bool _showSearchBar = false;
  String _searchQuery = '';
  int? _simFilter;
  late Stream<List<MessageEntity>> _conversationStream;
  int? _lastReadMarkMaxSmsId;
  bool _isMarkingRead = false;

  String get _resolvedTitle {
    final name = widget.displayName?.trim() ?? '';
    if (name.isNotEmpty) return name;
    return _dialableAddress;
  }

  String get _dialableAddress {
    final raw = widget.rawAddress?.trim() ?? '';
    return raw.isNotEmpty ? raw : widget.normalizedAddress;
  }

  @override
  void initState() {
    super.initState();
    _repository =
        widget.repository ?? AppDependencies.instance.messageRepository;
    _smsSource = widget.smsSource ?? AppDependencies.instance.smsSource;
    _simFilter = widget.initialSimFilter;
    _refreshStream();
    _repository.markConversationAsRead(widget.normalizedAddress);
  }

  void _refreshStream() {
    _conversationStream = _repository.watchContactConversation(
      widget.normalizedAddress,
      simSlot: _simFilter,
      searchQuery: _searchQuery,
    );
  }

  void _scheduleMarkRead(List<MessageEntity> messages) {
    final unreadIncoming = messages.where((m) => !m.isRead && !m.isOutgoing);
    if (unreadIncoming.isEmpty) return;
    final maxUnreadId = unreadIncoming
        .map((m) => m.smsId)
        .reduce((a, b) => a > b ? a : b);
    if (_isMarkingRead || _lastReadMarkMaxSmsId == maxUnreadId) return;
    _lastReadMarkMaxSmsId = maxUnreadId;
    _isMarkingRead = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await _repository.markConversationAsRead(widget.normalizedAddress);
      } catch (_) {
        // Leave state retryable on next emission if DB write fails transiently.
        if (_lastReadMarkMaxSmsId == maxUnreadId) {
          _lastReadMarkMaxSmsId = null;
        }
      } finally {
        _isMarkingRead = false;
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _dialContact() async {
    final opened = await _smsSource.dialNumber(_dialableAddress);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.dialerUnavailable)),
      );
    }
  }

  Future<void> _showSimFilterDialog() async {
    final selected = await showModalBottomSheet<int?>(
      context: context,
      useRootNavigator: true,
      builder: (sheetCtx) {
        final l10n = sheetCtx.l10n;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              Text(
                l10n.simFilterSheetTitle,
                style: Theme.of(sheetCtx).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(Icons.all_inclusive_rounded),
                title: Text(l10n.simFilterAll),
                trailing:
                    _simFilter == null ? const Icon(Icons.check_rounded) : null,
                onTap: () => Navigator.of(sheetCtx).pop(0),
              ),
              ListTile(
                leading: const Icon(Icons.sim_card_outlined),
                title: Text(l10n.simFilterOnly(1)),
                trailing:
                    _simFilter == 1 ? const Icon(Icons.check_rounded) : null,
                onTap: () => Navigator.of(sheetCtx).pop(1),
              ),
              ListTile(
                leading: const Icon(Icons.sim_card_outlined),
                title: Text(l10n.simFilterOnly(2)),
                trailing:
                    _simFilter == 2 ? const Icon(Icons.check_rounded) : null,
                onTap: () => Navigator.of(sheetCtx).pop(2),
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );

    if (selected == null || !mounted) return;
    setState(() {
      _simFilter = selected == 0 ? null : selected;
      _refreshStream();
    });
  }

  Future<void> _showDetailsSheet() async {
    final allMessages = await _repository
        .watchContactConversation(widget.normalizedAddress)
        .first;
    if (!mounted) return;

    final receivedCount = allMessages.where((m) => !m.isOutgoing).length;
    final sentCount = allMessages.where((m) => m.isOutgoing).length;
    final sim1Count = allMessages.where((m) => m.simSlot == 1).length;
    final sim2Count = allMessages.where((m) => m.simSlot == 2).length;

    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        final theme = Theme.of(sheetCtx);
        final l10n = sheetCtx.l10n;
        final firstDate = allMessages.isNotEmpty
            ? l10n.formatJalali(JalaliDate.fromDateTime(allMessages.first.date))
            : '-';
        final lastDate = allMessages.isNotEmpty
            ? l10n.formatJalali(JalaliDate.fromDateTime(allMessages.last.date))
            : '-';
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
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
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: theme.colorScheme.primaryContainer,
                      child: Icon(
                        Icons.person_rounded,
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _resolvedTitle,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              _dialableAddress,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.copyNumberTooltip,
                      icon: const Icon(Icons.copy_rounded, size: 20),
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(text: _dialableAddress),
                        );
                        if (!sheetCtx.mounted) return;
                        Navigator.of(sheetCtx).pop();
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(l10n.numberCopied)),
                        );
                      },
                    ),
                  ],
                ),
                const Divider(height: 24),
                _DetailStatRow(
                  icon: Icons.forum_outlined,
                  label: l10n.totalChatMessages,
                  value: l10n.messageCountLabel(allMessages.length),
                ),
                _DetailStatRow(
                  icon: Icons.call_received_rounded,
                  label: l10n.receivedMessagesCount,
                  value: l10n.messageCountLabel(receivedCount),
                ),
                _DetailStatRow(
                  icon: Icons.call_made_rounded,
                  label: l10n.sentMessagesCount,
                  value: l10n.messageCountLabel(sentCount),
                ),
                _DetailStatRow(
                  icon: Icons.sim_card_outlined,
                  label: l10n.simSplitLabel,
                  value: l10n.digits('$sim1Count / $sim2Count'),
                ),
                _DetailStatRow(
                  icon: Icons.calendar_today_outlined,
                  label: l10n.firstToLastMessage,
                  value: l10n.dateRangeBetween(firstDate, lastDate),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.of(sheetCtx).pop();
                      _dialContact();
                    },
                    icon: const Icon(Icons.call_rounded),
                    label: Text(l10n.callContact),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _onMenuSelected(_ChatMenuAction action) {
    switch (action) {
      case _ChatMenuAction.search:
        setState(() {
          _showSearchBar = !_showSearchBar;
          if (!_showSearchBar) {
            _searchController.clear();
            _searchQuery = '';
            _refreshStream();
          }
        });
      case _ChatMenuAction.details:
        _showDetailsSheet();
      case _ChatMenuAction.call:
        _dialContact();
      case _ChatMenuAction.simFilter:
        _showSimFilterDialog();
    }
  }

  static bool _isSameCalendarDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  String _formatDayDivider(AppLocalizations l10n, DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final msgDay = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(msgDay).inDays;

    if (diff == 0) return l10n.today;
    if (diff == 1) return l10n.yesterday;
    return l10n.formatMonthDay(JalaliDate.fromDateTime(dt));
  }

  String _avatarInitial(AppLocalizations l10n) {
    final trimmed = _resolvedTitle.trim();
    if (trimmed.isEmpty) return l10n.isPersian ? '؟' : '?';
    final firstChar = String.fromCharCode(trimmed.runes.first);
    if (RegExp(r'[0-9+]').hasMatch(firstChar)) return '#';
    return firstChar.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final l10n = context.l10n;
    final showSubtitle = _resolvedTitle != _dialableAddress;

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(AppRouter.homePath);
            }
          },
        ),
        titleSpacing: 0,
        title: Row(
          children: [
            Hero(
              tag: 'contact_avatar_${widget.normalizedAddress}',
              child: CircleAvatar(
                radius: 18,
                backgroundColor: theme.colorScheme.primaryContainer,
                child: Text(
                  _avatarInitial(l10n),
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _resolvedTitle,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (showSubtitle)
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        _dialableAddress,
                        style: AppTextStyles.tabular(
                          theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.call_rounded),
            tooltip: l10n.chatCallTooltip,
            onPressed: _dialContact,
          ),
          PopupMenuButton<_ChatMenuAction>(
            icon: const Icon(Icons.more_vert),
            tooltip: l10n.chatMenuTooltip,
            onSelected: _onMenuSelected,
            itemBuilder: (context) => [
              PopupMenuItem(
                value: _ChatMenuAction.search,
                child: Row(
                  children: [
                    const Icon(Icons.search_rounded, size: 20),
                    const SizedBox(width: 10),
                    Text(_showSearchBar ? l10n.chatCloseSearch : l10n.chatSearch),
                  ],
                ),
              ),
              PopupMenuItem(
                value: _ChatMenuAction.details,
                child: Row(
                  children: [
                    const Icon(Icons.info_outline_rounded, size: 20),
                    const SizedBox(width: 10),
                    Text(l10n.chatContactDetails),
                  ],
                ),
              ),
              PopupMenuItem(
                value: _ChatMenuAction.call,
                child: Row(
                  children: [
                    const Icon(Icons.call_rounded, size: 20),
                    const SizedBox(width: 10),
                    Text(l10n.chatCall),
                  ],
                ),
              ),
              PopupMenuItem(
                value: _ChatMenuAction.simFilter,
                child: Row(
                  children: [
                    const Icon(Icons.sim_card_outlined, size: 20),
                    const SizedBox(width: 10),
                    Text(l10n.chatSimFilter),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          if (_showSearchBar)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
              child: TextField(
                controller: _searchController,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: l10n.chatSearchHint,
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () {
                      setState(() {
                        _searchController.clear();
                        _searchQuery = '';
                        _showSearchBar = false;
                        _refreshStream();
                      });
                    },
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  isDense: true,
                ),
                onChanged: (value) => setState(() {
                  _searchQuery = value.trim();
                  _refreshStream();
                }),
              ),
            ),

          if (_simFilter != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  Chip(
                    avatar: const Icon(Icons.sim_card_outlined, size: 16),
                    label: Text(l10n.simFilterOnly(_simFilter!)),
                    onDeleted: () => setState(() {
                      _simFilter = null;
                      _refreshStream();
                    }),
                  ),
                ],
              ),
            ),

          Expanded(
            child: StreamBuilder<List<MessageEntity>>(
              stream: _conversationStream,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            size: 40,
                            color: theme.colorScheme.error,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            l10n.dbReadErrorTitle,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: () => setState(_refreshStream),
                            icon: const Icon(Icons.refresh),
                            label: Text(l10n.retry),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final messages = snapshot.data ?? const <MessageEntity>[];
                if (messages.isEmpty) {
                  return Center(
                    child: Text(
                      _searchQuery.isNotEmpty
                          ? l10n.chatSearchEmpty(_searchQuery)
                          : l10n.chatEmpty,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  );
                }

                // Schedule DB mark-as-read safely outside build().
                _scheduleMarkRead(messages);

                final reversed = messages.reversed.toList();

                return ListView.builder(
                  reverse: true,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  itemCount: reversed.length,
                  itemBuilder: (context, index) {
                    final message = reversed[index];
                    final isOldest = index == reversed.length - 1;
                    final showDayHeader = isOldest ||
                        !_isSameCalendarDay(
                          message.date,
                          reversed[index + 1].date,
                        );

                    final bubble = ChatMessageBubble(
                      message: message,
                      highlightQuery: _searchQuery,
                    );

                    if (!showDayHeader) return bubble;

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 10),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.7),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              _formatDayDivider(l10n, message.date),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        bubble,
                      ],
                    );
                  },
                );
              },
            ),
          ),

          // Read-only archive footer bar (respects bottom SafeArea)
          SafeArea(
            top: false,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLow,
                border: Border(top: BorderSide(color: semantic.cardBorder)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.lock_clock_outlined,
                    size: 15,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      l10n.readOnlyChatBanner,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailStatRow extends StatelessWidget {
  const _DetailStatRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 18, color: theme.colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
