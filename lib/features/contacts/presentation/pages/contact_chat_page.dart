import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/app_dependencies.dart';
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

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _dialContact() async {
    final opened = await _smsSource.dialNumber(_dialableAddress);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('امکان باز کردن شماره‌گیر وجود ندارد')),
      );
    }
  }

  Future<void> _showSimFilterDialog() async {
    final selected = await showModalBottomSheet<int?>(
      context: context,
      useRootNavigator: true,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Text(
              'فیلتر بر اساس سیم‌کارت',
              style: Theme.of(sheetCtx).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.all_inclusive_rounded),
              title: const Text('همه سیم‌کارت‌ها'),
              trailing:
                  _simFilter == null ? const Icon(Icons.check_rounded) : null,
              onTap: () => Navigator.of(sheetCtx).pop(0),
            ),
            ListTile(
              leading: const Icon(Icons.sim_card_outlined),
              title: const Text('فقط سیم‌کارت ۱'),
              trailing:
                  _simFilter == 1 ? const Icon(Icons.check_rounded) : null,
              onTap: () => Navigator.of(sheetCtx).pop(1),
            ),
            ListTile(
              leading: const Icon(Icons.sim_card_outlined),
              title: const Text('فقط سیم‌کارت ۲'),
              trailing:
                  _simFilter == 2 ? const Icon(Icons.check_rounded) : null,
              onTap: () => Navigator.of(sheetCtx).pop(2),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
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
    final firstDate = allMessages.isNotEmpty
        ? JalaliDate.fromDateTime(allMessages.first.date).formatNumeric()
        : '-';
    final lastDate = allMessages.isNotEmpty
        ? JalaliDate.fromDateTime(allMessages.last.date).formatNumeric()
        : '-';

    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        final theme = Theme.of(sheetCtx);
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
                      tooltip: 'کپی شماره',
                      icon: const Icon(Icons.copy_rounded, size: 20),
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(text: _dialableAddress),
                        );
                        if (!sheetCtx.mounted) return;
                        Navigator.of(sheetCtx).pop();
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('شماره مخاطب کپی شد')),
                        );
                      },
                    ),
                  ],
                ),
                const Divider(height: 24),
                _DetailStatRow(
                  icon: Icons.forum_outlined,
                  label: 'کل پیام‌های گفتگو',
                  value: '${allMessages.length} پیام',
                ),
                _DetailStatRow(
                  icon: Icons.call_received_rounded,
                  label: 'پیام‌های دریافتی',
                  value: '$receivedCount پیام',
                ),
                _DetailStatRow(
                  icon: Icons.call_made_rounded,
                  label: 'پیام‌های ارسالی',
                  value: '$sentCount پیام',
                ),
                _DetailStatRow(
                  icon: Icons.sim_card_outlined,
                  label: 'سیم‌کارت ۱ / سیم‌کارت ۲',
                  value: '$sim1Count / $sim2Count',
                ),
                _DetailStatRow(
                  icon: Icons.calendar_today_outlined,
                  label: 'اولین تا آخرین پیام',
                  value: '$firstDate  تا  $lastDate',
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
                    label: const Text('تماس با مخاطب'),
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

  String _formatDayDivider(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final msgDay = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(msgDay).inDays;

    if (diff == 0) return 'امروز';
    if (diff == 1) return 'دیروز';
    return JalaliDate.fromDateTime(dt).formatWithMonthName();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showSubtitle = _resolvedTitle != _dialableAddress;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_forward),
          onPressed: () => context.pop(),
        ),
        titleSpacing: 0,
        title: Column(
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
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 11.5,
                  ),
                ),
              ),
          ],
        ),
        actions: [
          PopupMenuButton<_ChatMenuAction>(
            icon: const Icon(Icons.more_vert),
            tooltip: 'تنظیمات گفتگو',
            onSelected: _onMenuSelected,
            itemBuilder: (context) => [
              PopupMenuItem(
                value: _ChatMenuAction.search,
                child: Row(
                  children: [
                    const Icon(Icons.search_rounded, size: 20),
                    const SizedBox(width: 10),
                    Text(_showSearchBar ? 'بستن جستجو' : 'جستجو در چت'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: _ChatMenuAction.details,
                child: Row(
                  children: [
                    Icon(Icons.info_outline_rounded, size: 20),
                    SizedBox(width: 10),
                    Text('جزئیات مخاطب'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: _ChatMenuAction.call,
                child: Row(
                  children: [
                    Icon(Icons.call_rounded, size: 20),
                    SizedBox(width: 10),
                    Text('تماس تلفنی'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: _ChatMenuAction.simFilter,
                child: Row(
                  children: [
                    Icon(Icons.sim_card_outlined, size: 20),
                    SizedBox(width: 10),
                    Text('فیلتر سیم‌کارت'),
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
                  hintText: 'جستجو در پیام‌های این چت...',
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
                    label: Text('فقط سیم‌کارت $_simFilter'),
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

                final messages = snapshot.data ?? const <MessageEntity>[];
                if (messages.isEmpty) {
                  return Center(
                    child: Text(
                      _searchQuery.isNotEmpty
                          ? 'نتیجه‌ای برای «$_searchQuery» یافت نشد.'
                          : 'پیامی در این گفتگو ثبت نشده است.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  );
                }

                // Mark newly arrived incoming messages as read if present.
                if (messages.any((m) => !m.isRead && !m.isOutgoing)) {
                  _repository.markConversationAsRead(widget.normalizedAddress);
                }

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
                              _formatDayDivider(message.date),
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
