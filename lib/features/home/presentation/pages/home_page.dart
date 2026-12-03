import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/di/app_dependencies.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/services/category_order_service.dart';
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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.appName),
        actions: [
          // SIM card filter menu (Requirement: dual-SIM support)
          PopupMenuButton<int?>(
            icon: Badge(
              isLabelVisible: _selectedSim != null,
              label: Text(l10n.digits(_selectedSim ?? '')),
              child: const Icon(Icons.sim_card_outlined),
            ),
            tooltip: l10n.simFilterTooltip,
            initialValue: _selectedSim,
            onSelected: (sim) {
              setState(() {
                _selectedSim = sim;
              });
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: null,
                child: Text(l10n.allSims),
              ),
              PopupMenuItem(
                value: 1,
                child: Text(l10n.simCard(1)),
              ),
              PopupMenuItem(
                value: 2,
                child: Text(l10n.simCard(2)),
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
            onPressed: _isSyncing ? null : _syncInbox,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Search Bar
            HomeSearchBar(
              onTap: _openInboxPage,
            ),

            // Active SIM Indicator banner if filtered
            if (_selectedSim != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Row(
                  children: [
                    Chip(
                      avatar: const Icon(Icons.filter_alt, size: 16),
                      label: Text(l10n.showingSim(_selectedSim!)),
                      onDeleted: () {
                        setState(() {
                          _selectedSim = null;
                        });
                      },
                    ),
                  ],
                ),
              ),

            // Grid of Categories backed by Drift DB Streams
            Expanded(
              child: StreamBuilder<Map<String, CategoryCount>>(
                stream: _repository.watchCategoryCounts(
                  simSlot: _selectedSim,
                ),
                builder: (context, snapshot) {
                  final counts =
                      snapshot.data ?? const <String, CategoryCount>{};
                  final categories = AppConstants.mockCategories.map((cat) {
                    final count = counts[cat.id] ?? CategoryCount.zero;
                    return cat.copyWith(
                      messageCount: count.total,
                      unreadCount: count.unread,
                    );
                  }).toList();
                  final orderedCategories =
                      _orderService.applyOrder(categories, _categoryOrder);

                  return CategoryGrid(
                    categories: orderedCategories,
                    selectedSim: _selectedSim,
                    onReorder: _onCategoryReorder,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
