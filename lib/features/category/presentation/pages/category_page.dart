import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/config/app_feature_flags.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/di/app_dependencies.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_semantic_colors.dart';
import '../../../../core/utils/debug_discount_sms_seeder.dart';
import '../../../../core/widgets/bank_filter_strip.dart';
import '../../../../data/sync/message_sync_service.dart';
import '../../../../domain/classifier/discount_expiry_parser.dart';
import '../../../../domain/entities/category_info.dart';
import '../../../../domain/entities/message_entity.dart';
import '../../../../domain/repositories/message_repository.dart';
import '../../../inbox/presentation/widgets/message_list_panel.dart';
import '../widgets/discount_filter_strip.dart';

/// Displays locally persisted messages belonging to [categoryId].
///
/// For `'bank'`, provides dynamic horizontal bank filter chips matching
/// the exact bank colors used on the Financial Insights tab.
/// For `'discount'`, detects expiry dates/durations from message text to mark
/// expired offers and let users filter between all, active, and expired items.
class CategoryPage extends StatefulWidget {
  const CategoryPage({
    super.key,
    required this.categoryId,
    this.initialSimFilter,
    this.repository,
    this.syncService,
    this.nowProvider,
  });

  final String categoryId;
  final int? initialSimFilter;
  final IMessageRepository? repository;
  final MessageSyncService? syncService;
  final DateTime Function()? nowProvider;

  @override
  State<CategoryPage> createState() => _CategoryPageState();
}

class _CategoryPageState extends State<CategoryPage> {
  static const DiscountExpiryParser _expiryParser = DiscountExpiryParser();

  late final IMessageRepository _repository;
  late final MessageSyncService _syncService;
  int? _simFilter;
  String? _selectedBank;
  DiscountFilter _discountFilter = DiscountFilter.all;
  final Map<int, ({int bodyHash, DateTime date, DiscountExpiryInfo info})>
      _expiryCache = {};
  Stream<List<String>>? _banksStream;

  DateTime get _now => widget.nowProvider?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _repository =
        widget.repository ?? AppDependencies.instance.messageRepository;
    _syncService = widget.syncService ?? AppDependencies.instance.syncService;
    _simFilter = widget.initialSimFilter;
    if (widget.categoryId == 'bank') {
      _refreshBanksStream();
      _syncService.backfillBankMetadata();
    }
  }

  void _refreshBanksStream() {
    _banksStream = _repository.watchDistinctBanks(simSlot: _simFilter);
  }

  DiscountExpiryInfo _expiryFor(MessageEntity message) {
    final cached = _expiryCache[message.smsId];
    final bodyHash = message.body.hashCode;
    if (cached != null &&
        cached.bodyHash == bodyHash &&
        cached.date == message.date) {
      return cached.info;
    }
    final info = _expiryParser.parse(
      body: message.body,
      receivedAt: message.date,
    );
    _expiryCache[message.smsId] = (
      bodyHash: bodyHash,
      date: message.date,
      info: info,
    );
    return info;
  }

  bool _isDiscountExpired(MessageEntity message, [DateTime? now]) {
    return _expiryFor(message).isExpiredAt(now ?? _now);
  }

  Widget? _discountBadgeFor(MessageEntity message) {
    final info = _expiryFor(message);
    final expired = info.isExpiredAt(_now);
    if (!expired && !info.hasExpiry) return null;
    return DiscountExpiryBadge(
      isExpired: expired,
      jalaliExpiry: info.jalaliExpiry,
    );
  }

  Future<void> _handleDiscountDebugAction(String action) async {
    final seeder = DebugDiscountSmsSeeder(repository: _repository);
    if (action == 'seed') {
      final count = await seeder.seedSampleDiscountData(now: _now);
      if (!mounted) return;
      final l10n = context.l10n;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.discountDebugSeeded(count))),
      );
    } else if (action == 'clear') {
      final deleted = await seeder.clearDemoData();
      if (!mounted) return;
      final l10n = context.l10n;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.discountDebugCleared(deleted))),
      );
    }
  }

  String _emptyTitleFor(
    AppLocalizations l10n,
    String categoryDisplayName,
    String? effectiveBank,
  ) {
    if (effectiveBank != null) {
      return l10n.noBankMessagesFound(l10n.bankName(effectiveBank));
    }
    if (widget.categoryId == 'discount') {
      return switch (_discountFilter) {
        DiscountFilter.active => l10n.discountActiveEmptyTitle,
        DiscountFilter.expired => l10n.discountExpiredEmptyTitle,
        DiscountFilter.all => l10n.categoryEmptyTitle(categoryDisplayName),
      };
    }
    return l10n.categoryEmptyTitle(categoryDisplayName);
  }

  String _emptyMessageForCategory(AppLocalizations l10n, String id) {
    if (id == 'discount') {
      return switch (_discountFilter) {
        DiscountFilter.active => l10n.discountActiveEmptySubtitle,
        DiscountFilter.expired => l10n.discountExpiredEmptySubtitle,
        DiscountFilter.all => l10n.categoryEmptySubtitle(id),
      };
    }
    return l10n.categoryEmptySubtitle(id);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final isBankCategory = widget.categoryId == 'bank';
    final isDiscountCategory = widget.categoryId == 'discount';

    final category = AppConstants.mockCategories.firstWhere(
      (c) => c.id == widget.categoryId,
      orElse: () => CategoryInfo(
        id: widget.categoryId,
        name: l10n.categoryName(widget.categoryId),
        icon: Icons.folder_rounded,
        color: theme.colorScheme.primary,
      ),
    );
    final categoryTitle =
        l10n.categoryName(category.id, fallbackFa: category.name);

    Widget buildPanel({List<String>? banks, String? effectiveBank}) {
      return MessageListPanel(
        repository: _repository,
        initialSimFilter: widget.initialSimFilter,
        emptyTitle: _emptyTitleFor(l10n, categoryTitle, effectiveBank),
        emptySubtitle: _emptyMessageForCategory(l10n, widget.categoryId),
        onSimChanged: (sim) {
          if (_simFilter == sim) return;
          setState(() {
            _simFilter = sim;
            if (widget.categoryId == 'bank') {
              _refreshBanksStream();
            }
          });
        },
        onRefresh: _syncService.syncInbox,
        showCategoryBadges: widget.categoryId == 'starred',
        extraFilterBar: isBankCategory && banks != null && banks.isNotEmpty
            ? Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: BankFilterStrip(
                  banks: banks,
                  selectedBank: effectiveBank,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  onSelectBank: (bank) => setState(() => _selectedBank = bank),
                ),
              )
            : null,
        extraFilterBarBuilder: isDiscountCategory
            ? (_, rawMessages) {
                final now = _now;
                final total = rawMessages.length;
                var expiredCount = 0;
                for (final msg in rawMessages) {
                  if (_isDiscountExpired(msg, now)) {
                    expiredCount++;
                  }
                }
                final activeCount = total - expiredCount;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: DiscountFilterStrip(
                    selectedFilter: _discountFilter,
                    totalCount: total,
                    activeCount: activeCount,
                    expiredCount: expiredCount,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    onSelectFilter: (filter) =>
                        setState(() => _discountFilter = filter),
                  ),
                );
              }
            : null,
        messageFilter: isDiscountCategory && _discountFilter != DiscountFilter.all
            ? (message) {
                final expired = _isDiscountExpired(message);
                return _discountFilter == DiscountFilter.expired
                    ? expired
                    : !expired;
              }
            : null,
        tileDimmedBuilder: isDiscountCategory
            ? (message) => _isDiscountExpired(message)
            : null,
        tileStatusBadgeBuilder: isDiscountCategory
            ? (_, message) => _discountBadgeFor(message)
            : null,
        streamKey: (widget.categoryId, effectiveBank),
        streamFactory: (sim, query) => _repository.watchByCategory(
          widget.categoryId,
          simSlot: sim,
          bankName: effectiveBank,
          searchQuery: query,
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: category.color.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(
                category.icon,
                size: 17,
                color: AppSemanticColors.readableAccent(
                  category.color,
                  theme.brightness,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(categoryTitle),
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
          if (AppFeatureFlags.enableDebugSmsSeeders && isDiscountCategory)
            PopupMenuButton<String>(
              icon: const Icon(Icons.science_outlined),
              tooltip: l10n.discountDebugTooltip,
              onSelected: _handleDiscountDebugAction,
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'seed',
                  child: Text(l10n.discountDebugSeed),
                ),
                PopupMenuItem(
                  value: 'clear',
                  child: Text(l10n.discountDebugClear),
                ),
              ],
            ),
        ],
      ),
      body: isBankCategory
          ? StreamBuilder<List<String>>(
              stream: _banksStream,
              builder: (context, banksSnapshot) {
                if (banksSnapshot.hasError && !banksSnapshot.hasData) {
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
                            onPressed: () => setState(_refreshBanksStream),
                            icon: const Icon(Icons.refresh),
                            label: Text(l10n.retry),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                final banks = banksSnapshot.data ?? const <String>[];
                final effectiveBank =
                    _selectedBank != null && banks.contains(_selectedBank)
                        ? _selectedBank
                        : null;
                return buildPanel(banks: banks, effectiveBank: effectiveBank);
              },
            )
          : buildPanel(),
    );
  }
}
