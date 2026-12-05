import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/di/app_dependencies.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/services/category_order_service.dart';
import '../../../../core/theme/app_semantic_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../data/sync/message_sync_service.dart';
import '../../../../domain/entities/category_count.dart';
import '../../../../domain/repositories/message_repository.dart';
import '../widgets/category_grid.dart';
import '../widgets/home_search_bar.dart';

/// Home page displaying category grid with search and quick SIM filters.
///
/// Follows Clean Architecture: UI interacts with [IMessageRepository] streams and
/// [MessageSyncService] without direct database or Android API coupling.
class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    this.repository,
    this.syncService,
    this.categoryOrderService,
  });

  final IMessageRepository? repository;
  final MessageSyncService? syncService;
  final CategoryOrderService? categoryOrderService;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  late final IMessageRepository _repository;
  late final MessageSyncService _syncService;
  late final CategoryOrderService _orderService;
  late List<String> _categoryOrder;

  // Selected SIM card filter: null = all, 1 = SIM 1, 2 = SIM 2
  int? _selectedSim;
  bool _isSyncing = false;
  bool _isEditingOrder = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _repository =
        widget.repository ?? AppDependencies.instance.messageRepository;
    _syncService = widget.syncService ?? AppDependencies.instance.syncService;
    _orderService = widget.categoryOrderService ??
        AppDependencies.instance.categoryOrderService;
    _categoryOrder = _orderService.loadOrder();
    if (!_orderService.isLoaded) {
      _loadCategoryOrder();
    }
    _syncInbox();
  }

  Future<void> _loadCategoryOrder() async {
    await _orderService.load();
    if (!mounted) return;
    setState(() {
      _categoryOrder = _orderService.loadOrder();
    });
  }

  void _onCategoryReorder(int oldIndex, int newIndex) {
    if (oldIndex == newIndex ||
        oldIndex < 0 ||
        newIndex < 0 ||
        oldIndex >= _categoryOrder.length ||
        newIndex >= _categoryOrder.length) {
      return;
    }

    setState(() {
      final moved = _categoryOrder.removeAt(oldIndex);
      _categoryOrder.insert(newIndex, moved);
    });
    _orderService.saveOrder(_categoryOrder);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncInbox();
    }
  }

  Future<void> _syncInbox() async {
    if (_isSyncing) return;
    setState(() => _isSyncing = true);
    try {
      await _syncService.syncInbox();
    } catch (_) {
      // Errors during background sync leave cached DB messages visible.
    } finally {
      if (mounted) {
        setState(() => _isSyncing = false);
      }
    }
  }

  void _openInboxPage() {
    final uri = _selectedSim != null
        ? '${AppRouter.inboxPath}?sim=$_selectedSim'
        : AppRouter.inboxPath;
    context.push(uri);
  }

  void _openDiscountCategory() {
    final simQuery = _selectedSim != null ? '?sim=$_selectedSim' : '';
    context.push('${AppRouter.categoryDetailPath('discount')}$simQuery');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final l10n = context.l10n;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.appName),
        actions: [
          IconButton(
            icon: Icon(
              _isEditingOrder
                  ? Icons.check_circle_rounded
                  : Icons.swap_vert_rounded,
              color: _isEditingOrder ? theme.colorScheme.primary : null,
            ),
            tooltip: _isEditingOrder
                ? l10n.doneEditingTooltip
                : l10n.editOrderTooltip,
            onPressed: () {
              setState(() => _isEditingOrder = !_isEditingOrder);
            },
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
            onPressed: _isSyncing ? null : _syncInbox,
          ),
        ],
      ),
      body: SafeArea(
        child: StreamBuilder<Map<String, CategoryCount>>(
          stream: _repository.watchCategoryCounts(simSlot: _selectedSim),
          builder: (context, snapshot) {
            final counts = snapshot.data ?? const <String, CategoryCount>{};
            var totalMessages = 0;
            var totalUnread = 0;
            for (final entry in counts.entries) {
              if (entry.key == 'recent' || entry.key == 'starred') continue;
              totalMessages += entry.value.total;
              totalUnread += entry.value.unread;
            }
            final discountUnread = counts['discount']?.unread ?? 0;

            final categories = AppConstants.mockCategories.map((cat) {
              final count = counts[cat.id] ?? CategoryCount.zero;
              return cat.copyWith(
                messageCount: count.total,
                unreadCount: count.unread,
              );
            }).toList();
            final orderedCategories =
                _orderService.applyOrder(categories, _categoryOrder);

            return Column(
              children: [
                // Search Bar
                HomeSearchBar(onTap: _openInboxPage),

                // Hero Summary + Inline SIM Selector + Quick Discount Shortcut
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: AlignmentDirectional.topStart,
                        end: AlignmentDirectional.bottomEnd,
                        colors: [semantic.heroStart, semantic.heroEnd],
                      ),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Wrap(
                                spacing: 14,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  _HeroStatItem(
                                    label: l10n.unreadSummaryLabel,
                                    value: l10n.digits(totalUnread),
                                    valueColor: semantic.onHero,
                                    labelColor: semantic.onHeroMuted,
                                  ),
                                  _HeroStatItem(
                                    label: l10n.totalMessagesShortLabel,
                                    value: l10n.digits(totalMessages),
                                    valueColor: semantic.onHero,
                                    labelColor: semantic.onHeroMuted,
                                  ),
                                ],
                              ),
                            ),
                            InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: _openDiscountCategory,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.22),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.local_offer_rounded,
                                      size: 16,
                                      color: semantic.onHero,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      discountUnread > 0
                                          ? '${l10n.homeDiscountShortcut} (${l10n.digits(discountUnread)})'
                                          : l10n.homeDiscountShortcut,
                                      style: AppTextStyles.tabular(
                                        theme.textTheme.labelMedium?.copyWith(
                                          color: semantic.onHero,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _HomeSimPill(
                                label: l10n.allSims,
                                selected: _selectedSim == null,
                                onTap: () => setState(() => _selectedSim = null),
                              ),
                              const SizedBox(width: 8),
                              _HomeSimPill(
                                label: l10n.simCard(1),
                                selected: _selectedSim == 1,
                                onTap: () => setState(() => _selectedSim = 1),
                              ),
                              const SizedBox(width: 8),
                              _HomeSimPill(
                                label: l10n.simCard(2),
                                selected: _selectedSim == 2,
                                onTap: () => setState(() => _selectedSim = 2),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                if (_isEditingOrder)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer.withValues(
                        alpha: 0.55,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.drag_indicator_rounded,
                          size: 18,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.reorderHintBanner,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onPrimaryContainer,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                // Grid of Categories with pull-to-refresh
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _syncInbox,
                    child: CategoryGrid(
                      categories: orderedCategories,
                      selectedSim: _selectedSim,
                      isEditingOrder: _isEditingOrder,
                      onReorder: _onCategoryReorder,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _HeroStatItem extends StatelessWidget {
  const _HeroStatItem({
    required this.label,
    required this.value,
    required this.valueColor,
    required this.labelColor,
  });

  final String label;
  final String value;
  final Color valueColor;
  final Color labelColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: AppTextStyles.tabular(
            theme.textTheme.titleLarge?.copyWith(
              color: valueColor,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: labelColor,
          ),
        ),
      ],
    );
  }
}

class _HomeSimPill extends StatelessWidget {
  const _HomeSimPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: selected
          ? Colors.white
          : Colors.white.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: selected ? const Color(0xFF0F172A) : Colors.white,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}
