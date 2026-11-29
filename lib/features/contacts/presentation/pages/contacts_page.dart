import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/di/app_dependencies.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/utils/debug_contacts_sms_seeder.dart';
import '../../../../data/sources/contacts_source.dart';
import '../../../../data/sync/message_sync_service.dart';
import '../../../../domain/entities/contact_conversation.dart';
import '../../../../domain/entities/message_entity.dart';
import '../../../../domain/repositories/message_repository.dart';
import '../../../../domain/usecases/build_contact_conversations.dart';
import '../../../inbox/presentation/widgets/message_detail_sheet.dart';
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

  @override
  void initState() {
    super.initState();
    _repository =
        widget.repository ?? AppDependencies.instance.messageRepository;
    _syncService = widget.syncService ?? AppDependencies.instance.syncService;
    _contactsSource =
        widget.contactsSource ?? AppDependencies.instance.contactsSource;
    _simFilter = widget.initialSimFilter;

    if (widget.contactNamesOverride != null) {
      _contactNames = widget.contactNamesOverride!;
    } else {
      _loadContactNames();
      _syncConversations();
    }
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
      _contactNames = kDebugMode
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
          const SnackBar(
            content: Text(pinLimitReachedMessage),
          ),
        );
    }
  }

  Future<void> _handleDebugAction(String action) async {
    final seeder = DebugContactsSmsSeeder(repository: _repository);
    if (action == 'seed') {
      final count = await seeder.seedSampleContactChats();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$count پیامک گفتگوی آزمایشی اضافه شد')),
      );
    } else if (action == 'clear') {
      final deleted = await seeder.clearDemoData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$deleted پیامک آزمایشی مخاطبین حذف شد')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final contactsMeta = AppConstants.mockCategories.firstWhere(
      (c) => c.id == 'contacts',
    );

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: contactsMeta.color.withValues(alpha: 0.2),
              child: Icon(
                contactsMeta.icon,
                size: 16,
                color: contactsMeta.color,
              ),
            ),
            const SizedBox(width: 8),
            Text(contactsMeta.name),
          ],
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_forward),
          onPressed: () => context.pop(),
        ),
        actions: [
          if (kDebugMode)
            PopupMenuButton<String>(
              icon: const Icon(Icons.science_outlined),
              tooltip: 'گفتگوهای آزمایشی مخاطبین',
              onSelected: _handleDebugAction,
              itemBuilder: (context) => const [
                PopupMenuItem(
                  value: 'seed',
                  child: Text('تولید ۴ گفتگوی آزمایشی مخاطبین'),
                ),
                PopupMenuItem(
                  value: 'clear',
                  child: Text('حذف گفتگوهای آزمایشی مخاطبین'),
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
            tooltip: 'همگام‌سازی پیام‌ها',
            onPressed: _isSyncing ? null : _syncConversations,
          ),
        ],
      ),
      body: StreamBuilder<List<MessageEntity>>(
        stream: _repository.watchByCategory('contacts', simSlot: _simFilter),
        builder: (context, snapshot) {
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
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'جستجو در نام مخاطب، شماره یا متن پیام...',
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

              // SIM Filter Chips + count
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Row(
                  children: [
                    FilterChip(
                      label: const Text('همه پیام‌ها'),
                      selected: _simFilter == null,
                      onSelected: (_) => setState(() => _simFilter = null),
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      avatar: const Icon(Icons.sim_card_outlined, size: 16),
                      label: const Text('سیم‌کارت ۱'),
                      selected: _simFilter == 1,
                      onSelected: (_) => setState(() => _simFilter = 1),
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      avatar: const Icon(Icons.sim_card_outlined, size: 16),
                      label: const Text('سیم‌کارت ۲'),
                      selected: _simFilter == 2,
                      onSelected: (_) => setState(() => _simFilter = 2),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '${conversations.length} گفتگو',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),

              const Divider(height: 1),

              Expanded(
                child: _buildListState(theme, snapshot, conversations),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildListState(
    ThemeData theme,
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
            'خطا در بارگذاری گفتگوها: ${snapshot.error}',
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
                    ? 'گفتگویی پیدا نشد'
                    : 'هنوز گفتگویی با مخاطبین ثبت نشده است',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                _searchQuery.isNotEmpty
                    ? 'عبارت دیگری را جستجو کنید.'
                    : 'پیام‌های ارسالی و دریافتی مخاطبین دفترچه تلفن در اینجا نمایش داده می‌شوند.',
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
