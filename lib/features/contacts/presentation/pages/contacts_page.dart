import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/config/app_feature_flags.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/di/app_dependencies.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_semantic_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/debug_contacts_sms_seeder.dart';
import '../../../../data/sources/contacts_source.dart';
import '../../../../data/sync/message_sync_service.dart';
import '../../../../domain/entities/contact_conversation.dart';
import '../../../../domain/entities/message_entity.dart';
import '../../../../domain/repositories/message_repository.dart';
import '../../../../domain/usecases/build_contact_conversations.dart';
import '../widgets/contact_conversation_tile.dart';

/// Displays contact SMS conversations grouped by contact/phone number.
///
/// Supports searching by contact name, phone, or message text, dual-SIM
/// filtering, and pinning up to 2 conversations at the top.
class ContactsPage extends StatefulWidget {
  const ContactsPage({
    super.key,
    this.initialSimFilter,
    this.repository,
    this.syncService,
    this.contactsSource,
    this.contactNamesOverride,
  });

  final int? initialSimFilter;
  final IMessageRepository? repository;
  final MessageSyncService? syncService;
  final ContactsSource? contactsSource;
  final Map<String, String>? contactNamesOverride;

  @override
  State<ContactsPage> createState() => _ContactsPageState();
}

class _ContactsPageState extends State<ContactsPage> {
  late final IMessageRepository _repository;
  late final MessageSyncService _syncService;
  late final ContactsSource _contactsSource;

  final TextEditingController _searchController = TextEditingController();
  int? _simFilter;
  String _searchQuery = '';
  bool _isSyncing = false;
  Map<String, String> _contactNames = const {};
  late Stream<List<MessageEntity>> _contactsStream;

  @override
  void initState() {
    super.initState();
    _repository =
        widget.repository ?? AppDependencies.instance.messageRepository;
    _syncService = widget.syncService ?? AppDependencies.instance.syncService;
    _contactsSource =
        widget.contactsSource ?? AppDependencies.instance.contactsSource;
    _simFilter = widget.initialSimFilter;
    _refreshContactsStream();

    if (widget.contactNamesOverride != null) {
      _contactNames = widget.contactNamesOverride!;
    } else {
      _loadContactNames();
      _syncConversations();
    }
  }

  void _refreshContactsStream() {
    _contactsStream = _repository.watchByCategory(
      'contacts',
      simSlot: _simFilter,
    );
  }

  void _selectSim(int? sim) {
    if (_simFilter == sim) return;
    setState(() {
      _simFilter = sim;
      _refreshContactsStream();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadContactNames() async {
    final deviceNames = await _contactsSource.getContactNamesByPhone();
    if (!mounted) return;
    setState(() {
      _contactNames = AppFeatureFlags.enableDebugSmsSeeders
          ? {...DebugContactsSmsSeeder.demoContactNames, ...deviceNames}
          : deviceNames;
    });
  }

  Future<void> _syncConversations() async {
    if (_isSyncing) return;
    setState(() => _isSyncing = true);
    try {
      await Future.wait([
        _syncService.syncInbox(),
        _loadContactNames(),
      ]);
    } catch (_) {
      // Leave cached conversations visible on sync errors.
    } finally {
      if (mounted) {
        setState(() => _isSyncing = false);
      }
    }
  }

  Future<void> _toggleConversationPin(ContactConversation conversation) async {
    if (conversation.isPinned) {
      await _repository.unpinConversation(conversation.normalizedAddress);
      return;
    }

    final allowed = await _repository.togglePinned(
      conversation.lastMessage.smsId,
      true,
    );
    if (!allowed && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(context.l10n.pinLimitReached),
          ),
        );
    }
  }

  Future<void> _handleDebugAction(String action) async {
    final seeder = DebugContactsSmsSeeder(repository: _repository);
    if (action == 'seed') {
      final count = await seeder.seedSampleContactChats();
      if (!mounted) return;
      final l10n = context.l10n;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.contactsDebugSeeded(count))),
      );
    } else if (action == 'clear') {
      final deleted = await seeder.clearDemoData();
      if (!mounted) return;
      final l10n = context.l10n;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.contactsDebugCleared(deleted))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final l10n = context.l10n;
    final contactsMeta = AppConstants.mockCategories.firstWhere(
      (c) => c.id == 'contacts',
    );
    final contactsAccent = AppSemanticColors.readableAccent(
      contactsMeta.color,
      theme.brightness,
    );

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: contactsMeta.color.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(
                contactsMeta.icon,
                size: 17,
                color: contactsAccent,
              ),
            ),
            const SizedBox(width: 8),
            Text(l10n.categoryName(contactsMeta.id, fallbackFa: contactsMeta.name)),
          ],
        ),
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
        actions: [
          if (AppFeatureFlags.enableDebugSmsSeeders)
            PopupMenuButton<String>(
              icon: const Icon(Icons.science_outlined),
              tooltip: l10n.contactsDebugTooltip,
              onSelected: _handleDebugAction,
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'seed',
                  child: Text(l10n.contactsDebugSeed),
                ),
                PopupMenuItem(
                  value: 'clear',
                  child: Text(l10n.contactsDebugClear),
                ),
              ],
            ),
          IconButton(
            icon: _isSyncing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
            tooltip: l10n.syncMessagesTooltip,
            onPressed: _isSyncing ? null : _syncConversations,
          ),
        ],
      ),
      body: StreamBuilder<List<MessageEntity>>(
        stream: _contactsStream,
        builder: (context, snapshot) {
          if (snapshot.hasError && !snapshot.hasData) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      size: 44,
                      color: theme.colorScheme.error,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      l10n.dbReadErrorTitle,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => setState(_refreshContactsStream),
                      icon: const Icon(Icons.refresh),
                      label: Text(l10n.retry),
                    ),
                  ],
                ),
              ),
            );
          }
          final messages = snapshot.data ?? const <MessageEntity>[];
          final conversations = buildContactConversations(
            messages: messages,
            contactNamesByPhone: _contactNames,
            searchQuery: _searchQuery,
          );

          return Column(
            children: [
              // Search bar
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: l10n.contactsSearchHint,
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                  ),
                  onChanged: (val) => setState(() => _searchQuery = val.trim()),
                ),
              ),

              // SIM Filter Chips + count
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
                        onSelected: (_) => _selectSim(null),
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        avatar: const Icon(Icons.sim_card_outlined, size: 16),
                        label: Text(l10n.simCard(1)),
                        selected: _simFilter == 1,
                        onSelected: (_) => _selectSim(1),
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        avatar: const Icon(Icons.sim_card_outlined, size: 16),
                        label: Text(l10n.simCard(2)),
                        selected: _simFilter == 2,
                        onSelected: (_) => _selectSim(2),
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
                          l10n.conversationCountLabel(conversations.length),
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

              const Divider(height: 1),

              Expanded(
                child: RefreshIndicator(
                  onRefresh: _syncConversations,
                  child: _buildListState(theme, l10n, snapshot, conversations),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildListState(
    ThemeData theme,
    AppLocalizations l10n,
    AsyncSnapshot<List<MessageEntity>> snapshot,
    List<ContactConversation> conversations,
  ) {
    if (snapshot.connectionState == ConnectionState.waiting &&
        !snapshot.hasData) {
      return const Center(child: CircularProgressIndicator());
    }

    if (snapshot.hasError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            l10n.contactsLoadError(snapshot.error!),
            style: TextStyle(color: theme.colorScheme.error),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    if (conversations.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.forum_outlined,
                size: 56,
                color: theme.colorScheme.outline,
              ),
              const SizedBox(height: 14),
              Text(
                _searchQuery.isNotEmpty
                    ? l10n.contactsEmptySearchTitle
                    : l10n.contactsEmptyTitle,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                _searchQuery.isNotEmpty
                    ? l10n.contactsEmptySearchSubtitle
                    : l10n.contactsEmptySubtitle,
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
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: conversations.length,
      itemBuilder: (context, index) {
        final conversation = conversations[index];
        return ContactConversationTile(
          conversation: conversation,
          onTogglePin: () => _toggleConversationPin(conversation),
          onTap: () {
            context.push(
              AppRouter.contactChatUri(
                normalizedAddress: conversation.normalizedAddress,
                displayName: conversation.displayName,
                rawAddress: conversation.rawAddress,
                simSlot: _simFilter,
              ),
            );
          },
        );
      },
    );
  }
}
