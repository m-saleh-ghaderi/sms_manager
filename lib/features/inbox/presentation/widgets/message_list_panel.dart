import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../domain/entities/message_entity.dart';
import '../../../../domain/repositories/message_repository.dart';
import 'message_detail_sheet.dart';
import 'message_tile.dart';

/// Shared searchable, SIM-filterable, DB-backed message list widget.
///
/// Reused by both [RawInboxPage] and [CategoryPage] so filtering, empty states,
/// and star/pin actions share a single implementation.
class MessageListPanel extends StatefulWidget {
  const MessageListPanel({
    super.key,
    required this.repository,
    required this.streamFactory,
    this.initialSimFilter,
    this.emptyTitle,
    this.emptySubtitle,
    this.onRetry,
    this.onSimChanged,
    this.extraFilterBar,
    this.extraFilterBarBuilder,
    this.messageFilter,
    this.tileDimmedBuilder,
    this.tileStatusBadgeBuilder,
  });

  final IMessageRepository repository;
  final Stream<List<MessageEntity>> Function(
    int? simFilter,
    String searchQuery,
  ) streamFactory;
  final int? initialSimFilter;
  final String? emptyTitle;
  final String? emptySubtitle;
  final VoidCallback? onRetry;
  final ValueChanged<int?>? onSimChanged;
  final Widget? extraFilterBar;
  final Widget? Function(
    BuildContext context,
    List<MessageEntity> rawMessages,
  )? extraFilterBarBuilder;
  final bool Function(MessageEntity message)? messageFilter;
  final bool Function(MessageEntity message)? tileDimmedBuilder;
  final Widget? Function(BuildContext context, MessageEntity message)?
      tileStatusBadgeBuilder;

  @override
  State<MessageListPanel> createState() => _MessageListPanelState();
}

class _MessageListPanelState extends State<MessageListPanel> {
  late int? _simFilter;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _simFilter = widget.initialSimFilter;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final stream = widget.streamFactory(_simFilter, _searchQuery);

    return StreamBuilder<List<MessageEntity>>(
      stream: stream,
      builder: (context, snapshot) {
        final rawMessages = snapshot.data ?? const <MessageEntity>[];
        final messages = widget.messageFilter == null
            ? rawMessages
            : rawMessages.where(widget.messageFilter!).toList();
        final dynamicFilterBar =
            widget.extraFilterBarBuilder?.call(context, rawMessages);

        return Column(
          children: [
            // Search Bar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: l10n.searchMessagesHint,
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: theme.colorScheme.outlineVariant,
                    ),
                  ),
                  filled: true,
                  fillColor: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.3),
                ),
                onChanged: (val) => setState(() => _searchQuery = val.trim()),
              ),
            ),

            // SIM Filter Chips
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(
                children: [
                  FilterChip(
                    label: Text(l10n.allMessagesChip),
                    selected: _simFilter == null,
                    onSelected: (_) {
                      setState(() => _simFilter = null);
                      widget.onSimChanged?.call(null);
                    },
                  ),
                  const SizedBox(width: 8),
                  FilterChip(
                    avatar: const Icon(Icons.sim_card_outlined, size: 16),
                    label: Text(l10n.simCard(1)),
                    selected: _simFilter == 1,
                    onSelected: (_) {
                      setState(() => _simFilter = 1);
                      widget.onSimChanged?.call(1);
                    },
                  ),
                  const SizedBox(width: 8),
                  FilterChip(
                    avatar: const Icon(Icons.sim_card_outlined, size: 16),
                    label: Text(l10n.simCard(2)),
                    selected: _simFilter == 2,
                    onSelected: (_) {
                      setState(() => _simFilter = 2);
                      widget.onSimChanged?.call(2);
                    },
                  ),
                  const SizedBox(width: 12),
                  Text(
                    l10n.messageCountLabel(messages.length),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),

            ?widget.extraFilterBar,
            ?dynamicFilterBar,

            const Divider(height: 1),

            // Message List
            Expanded(
              child: _buildListState(theme, l10n, snapshot, messages),
            ),
          ],
        );
      },
    );
  }

  Widget _buildListState(
    ThemeData theme,
    AppLocalizations l10n,
    AsyncSnapshot<List<MessageEntity>> snapshot,
    List<MessageEntity> messages,
  ) {
    if (snapshot.connectionState == ConnectionState.waiting &&
        !snapshot.hasData) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(l10n.loadingLocalDb),
          ],
        ),
      );
    }

    if (snapshot.hasError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 48,
                color: theme.colorScheme.error,
              ),
              const SizedBox(height: 12),
              Text(
                l10n.dbReadErrorTitle,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                snapshot.error.toString(),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
                textAlign: TextAlign.center,
              ),
              if (widget.onRetry != null) ...[
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: widget.onRetry,
                  icon: const Icon(Icons.refresh),
                  label: Text(l10n.retry),
                ),
              ],
            ],
          ),
        ),
      );
    }

    if (messages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.mark_email_read_outlined,
                size: 56,
                color: theme.colorScheme.outline,
              ),
              const SizedBox(height: 16),
              Text(
                widget.emptyTitle ?? l10n.noMessagesFoundTitle,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _searchQuery.isNotEmpty
                    ? l10n.noSearchResultsSubtitle
                    : (widget.emptySubtitle ?? l10n.noMessagesDefaultSubtitle),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: messages.length,
      itemBuilder: (context, index) {
        final message = messages[index];
        final statusBadge = widget.tileStatusBadgeBuilder?.call(
          context,
          message,
        );
        return MessageTile(
          message: message,
          isDimmed: widget.tileDimmedBuilder?.call(message) ?? false,
          statusBadge: statusBadge,
          onTap: () => showMessageDetailSheet(
            context: context,
            message: message,
            repository: widget.repository,
            statusBadge: statusBadge,
          ),
          onToggleStar: () => widget.repository.toggleStarred(
            message.smsId,
            !message.isStarred,
          ),
          onTogglePin: () async {
            final allowed = await widget.repository.togglePinned(
              message.smsId,
              !message.isPinned,
            );
            if (!allowed && context.mounted) {
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    content: Text(l10n.pinLimitReached),
                  ),
                );
            }
          },
        );
      },
    );
  }
}
