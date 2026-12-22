import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_semantic_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../domain/entities/message_entity.dart';
import '../../../../domain/repositories/message_repository.dart';
import 'message_detail_sheet.dart';
import 'message_tile.dart';

/// Shared searchable, SIM-filterable, DB-backed message list widget.
///
/// Reused by both [RawInboxPage] and [CategoryPage] so filtering, empty states,
/// skeleton loading, pull-to-refresh, and star/pin actions share one
/// implementation.
class MessageListPanel extends StatefulWidget {
  const MessageListPanel({
    super.key,
    required this.repository,
    required this.streamFactory,
    this.streamKey,
    this.initialSimFilter,
    this.emptyTitle,
    this.emptySubtitle,
    this.onRetry,
    this.onRefresh,
    this.onSimChanged,
    this.extraFilterBar,
    this.extraFilterBarBuilder,
    this.messageFilter,
    this.tileDimmedBuilder,
    this.tileStatusBadgeBuilder,
    this.showCategoryBadges = false,
  });

  final IMessageRepository repository;
  final Stream<List<MessageEntity>> Function(
    int? simFilter,
    String searchQuery,
  ) streamFactory;
  final Object? streamKey;
  final int? initialSimFilter;
  final String? emptyTitle;
  final String? emptySubtitle;
  final VoidCallback? onRetry;
  final Future<void> Function()? onRefresh;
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
  final bool showCategoryBadges;

  @override
  State<MessageListPanel> createState() => _MessageListPanelState();
}

class _MessageListPanelState extends State<MessageListPanel> {
  late int? _simFilter;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  late Stream<List<MessageEntity>> _stream;

  @override
  void initState() {
    super.initState();
    _simFilter = widget.initialSimFilter;
    _refreshStream();
  }

  @override
  void didUpdateWidget(covariant MessageListPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.streamKey != widget.streamKey ||
        oldWidget.repository != widget.repository) {
      _refreshStream();
    }
  }

  void _refreshStream() {
    _stream = widget.streamFactory(_simFilter, _searchQuery);
  }

  void _updateSearchQuery(String query) {
    if (_searchQuery == query) return;
    setState(() {
      _searchQuery = query;
      _refreshStream();
    });
  }

  void _updateSimFilter(int? sim) {
    if (_simFilter == sim) return;
    setState(() {
      _simFilter = sim;
      _refreshStream();
    });
    widget.onSimChanged?.call(sim);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final l10n = context.l10n;
    return StreamBuilder<List<MessageEntity>>(
      stream: _stream,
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
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: l10n.searchMessagesHint,
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            _updateSearchQuery('');
                          },
                        )
                      : null,
                ),
                onChanged: (val) => _updateSearchQuery(val.trim()),
              ),
            ),

            // SIM Filter Chips (adaptive height so large font scale never clips)
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 46),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                child: Row(
                  children: [
                    FilterChip(
                      label: Text(l10n.allMessagesChip),
                      selected: _simFilter == null,
                      onSelected: (_) => _updateSimFilter(null),
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      avatar: const Icon(Icons.sim_card_outlined, size: 16),
                      label: Text(l10n.simCard(1)),
                      selected: _simFilter == 1,
                      onSelected: (_) => _updateSimFilter(1),
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      avatar: const Icon(Icons.sim_card_outlined, size: 16),
                      label: Text(l10n.simCard(2)),
                      selected: _simFilter == 2,
                      onSelected: (_) => _updateSimFilter(2),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: semantic.subtleSurface,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        l10n.messageCountLabel(messages.length),
                        style: AppTextStyles.tabular(
                          theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            ?widget.extraFilterBar,
            ?dynamicFilterBar,

            const Divider(height: 1),

            // Message List
            Expanded(
              child: _buildListState(theme, semantic, l10n, snapshot, messages),
            ),
          ],
        );
      },
    );
  }

  Widget _buildListState(
    ThemeData theme,
    AppSemanticColors semantic,
    AppLocalizations l10n,
    AsyncSnapshot<List<MessageEntity>> snapshot,
    List<MessageEntity> messages,
  ) {
    if (snapshot.connectionState == ConnectionState.waiting &&
        !snapshot.hasData) {
      return ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        itemCount: 5,
        itemBuilder: (context, _) => Container(
          height: 104,
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: semantic.cardBorder),
          ),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 120,
                    height: 12,
                    decoration: BoxDecoration(
                      color: semantic.subtleSurface,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  Container(
                    width: 68,
                    height: 12,
                    decoration: BoxDecoration(
                      color: semantic.subtleSurface,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                height: 11,
                decoration: BoxDecoration(
                  color: semantic.subtleSurface,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 8),
              Container(
                width: 210,
                height: 11,
                decoration: BoxDecoration(
                  color: semantic.subtleSurface,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ],
          ),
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
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: semantic.subtleSurface,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.mark_email_read_outlined,
                  size: 36,
                  color: theme.colorScheme.outline,
                ),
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

    final listView = ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: messages.length,
      itemBuilder: (context, index) {
        final message = messages[index];
        final statusBadge = widget.tileStatusBadgeBuilder?.call(
          context,
          message,
        );
        return MessageTile(
          key: ValueKey(message.smsId),
          message: message,
          showCategoryBadge: widget.showCategoryBadges,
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

    if (widget.onRefresh == null) {
      return listView;
    }

    return RefreshIndicator(
      onRefresh: widget.onRefresh!,
      child: listView,
    );
  }
}
