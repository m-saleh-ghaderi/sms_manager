import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/di/app_dependencies.dart';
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

  DateTime get _now => widget.nowProvider?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _repository =
        widget.repository ?? AppDependencies.instance.messageRepository;
    _syncService = widget.syncService ?? AppDependencies.instance.syncService;
    _simFilter = widget.initialSimFilter;
    if (widget.categoryId == 'bank') {
      _syncService.backfillBankMetadata();
    }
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
      formattedExpiryDate: info.jalaliExpiry?.formatNumeric(),
    );
  }

  Future<void> _handleDiscountDebugAction(String action) async {
    final seeder = DebugDiscountSmsSeeder(repository: _repository);
    if (action == 'seed') {
      final count = await seeder.seedSampleDiscountData(now: _now);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$count پیامک تخفیف آزمایشی اضافه شد')),
      );
    } else if (action == 'clear') {
      final deleted = await seeder.clearDemoData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$deleted پیامک تخفیف آزمایشی حذف شد')),
      );
    }
  }

  String _emptyTitleFor(CategoryInfo category, String? effectiveBank) {
    if (effectiveBank != null) {
      return 'پیامی از $effectiveBank یافت نشد';
    }
    if (widget.categoryId == 'discount') {
      return switch (_discountFilter) {
        DiscountFilter.active => 'تخفیف فعالی پیدا نشد',
        DiscountFilter.expired => 'تخفیف منقضی‌شده‌ای نیست',
        DiscountFilter.all => 'پیامی در «${category.name}» نیست',
      };
    }
    return 'پیامی در «${category.name}» نیست';
  }

  String _emptyMessageForCategory(String id) {
    if (id == 'discount') {
      return switch (_discountFilter) {
        DiscountFilter.active =>
          'همه تخفیف‌های دارای تاریخ انقضا منقضی شده‌اند.',
        DiscountFilter.expired =>
          'هیچ تخفیف تاریخ‌گذشته‌ای در این بخش ثبت نشده است.',
        DiscountFilter.all => 'هنوز پیامی در این دسته‌بندی ثبت نشده است.',
      };
    }
    return switch (id) {
      'starred' => 'هنوز پیامی را نشان‌دار نکرده‌اید.',
      'contacts' => 'هنوز پیامی از مخاطبین در دیتابیس ثبت نشده است.',
      'unknown' => 'هیچ پیام ناشناسی در دیتابیس ثبت نشده است.',
      _ => 'هنوز پیامی در این دسته‌بندی ثبت نشده است.',
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isBankCategory = widget.categoryId == 'bank';
    final isDiscountCategory = widget.categoryId == 'discount';

    final category = AppConstants.mockCategories.firstWhere(
      (c) => c.id == widget.categoryId,
      orElse: () => CategoryInfo(
        id: widget.categoryId,
        name: 'دسته ${widget.categoryId}',
        icon: Icons.folder_rounded,
        color: theme.colorScheme.primary,
      ),
    );

    Widget buildPanel({List<String>? banks, String? effectiveBank}) {
      return MessageListPanel(
        repository: _repository,
        initialSimFilter: widget.initialSimFilter,
        emptyTitle: _emptyTitleFor(category, effectiveBank),
        emptySubtitle: _emptyMessageForCategory(widget.categoryId),
        onSimChanged: (sim) => setState(() => _simFilter = sim),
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
            CircleAvatar(
              radius: 14,
              backgroundColor: category.color.withValues(alpha: 0.2),
              child: Icon(category.icon, size: 16, color: category.color),
            ),
            const SizedBox(width: 8),
            Text(category.name),
          ],
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_forward), // RTL back arrow
          onPressed: () => context.pop(),
        ),
        actions: [
          if (kDebugMode && isDiscountCategory)
            PopupMenuButton<String>(
              icon: const Icon(Icons.science_outlined),
              tooltip: 'پیامک‌های تخفیف آزمایشی',
              onSelected: _handleDiscountDebugAction,
              itemBuilder: (context) => const [
                PopupMenuItem(
                  value: 'seed',
                  child: Text('تولید ۱۰ پیامک تخفیف نمونه'),
                ),
                PopupMenuItem(
                  value: 'clear',
                  child: Text('حذف پیامک‌های آزمایشی تخفیف'),
                ),
              ],
            ),
        ],
      ),
      body: isBankCategory
          ? StreamBuilder<List<String>>(
              stream: _repository.watchDistinctBanks(simSlot: _simFilter),
              builder: (context, banksSnapshot) {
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
