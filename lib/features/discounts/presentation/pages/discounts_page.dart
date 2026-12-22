import 'package:flutter/material.dart';

import '../../../../core/di/app_dependencies.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/services/external_link_launcher.dart';
import '../../../../core/theme/app_semantic_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/bank_colors.dart';
import '../../../../core/utils/text_normalizer.dart';
import '../../../../data/sync/message_sync_service.dart';
import '../../../../domain/classifier/discount_offer_extractor.dart';
import '../../../../domain/entities/message_entity.dart';
import '../../../../domain/repositories/message_repository.dart';
import '../../../category/presentation/widgets/discount_filter_strip.dart';
import '../../../inbox/presentation/widgets/message_detail_sheet.dart';
import '../widgets/discount_offer_card.dart';

/// Sort options for active discount offers.
enum DiscountSortOrder {
  nearestExpiry,
  newest,
}

/// Dedicated bottom-navigation screen surfacing **only currently active**
/// discount offers as brand-focused cards with instant search, topic & store
/// filters, 1-tap promo code copy, and external offer link opening.
class DiscountsPage extends StatefulWidget {
  const DiscountsPage({
    super.key,
    this.repository,
    this.syncService,
    this.nowProvider,
    this.onOpenUrl,
  });

  final IMessageRepository? repository;
  final MessageSyncService? syncService;
  final DateTime Function()? nowProvider;
  final Future<bool> Function(String url)? onOpenUrl;

  @override
  State<DiscountsPage> createState() => _DiscountsPageState();
}

class _DiscountsPageState extends State<DiscountsPage> {
  static const DiscountOfferExtractor _extractor = DiscountOfferExtractor();

  late final IMessageRepository _repository;
  late final MessageSyncService _syncService;
  final TextEditingController _searchController = TextEditingController();

  int? _selectedSim;
  String? _selectedBrand;
  DiscountTopic? _selectedTopic;
  bool _onlyWithCode = false;
  bool _onlyExpiringSoon = false;
  DiscountSortOrder _sortOrder = DiscountSortOrder.nearestExpiry;
  String _searchQuery = '';
  late Stream<List<MessageEntity>> _discountsStream;

  DateTime get _now => widget.nowProvider?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _repository =
        widget.repository ?? AppDependencies.instance.messageRepository;
    _syncService = widget.syncService ?? AppDependencies.instance.syncService;
    _refreshDiscountsStream();
  }

  void _refreshDiscountsStream() {
    _discountsStream = _repository.watchByCategory(
      'discount',
      simSlot: _selectedSim,
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _handleOpenUrl(String url) async {
    final opener = widget.onOpenUrl ?? ExternalLinkLauncher.openUrl;
    final launched = await opener(url);
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.discountOpenLinkFailed)),
      );
    }
  }

  void _clearAllFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _selectedBrand = null;
      _selectedTopic = null;
      _onlyWithCode = false;
      _onlyExpiringSoon = false;
    });
  }

  bool _matchesSearch(
    DiscountOffer offer,
    String normalizedQuery,
    AppLocalizations l10n,
  ) {
    if (normalizedQuery.isEmpty) return true;
    final brandNorm = normalizeText(offer.brandName);
    final topicNorm = normalizeText(l10n.discountTopicLabel(offer.topic));
    final bodyNorm = normalizeText(offer.message.body);
    final spacedBody = normalizeText(offer.message.body, zwnjAsSpace: true);
    final codeNorm = normalizeText(offer.promoCode ?? '');
    final valueNorm = normalizeText(offer.discountValueLabel ?? '');
    final addrNorm = normalizeText(offer.message.address);

    return brandNorm.contains(normalizedQuery) ||
        topicNorm.contains(normalizedQuery) ||
        bodyNorm.contains(normalizedQuery) ||
        spacedBody.contains(normalizedQuery) ||
        codeNorm.contains(normalizedQuery) ||
        valueNorm.contains(normalizedQuery) ||
        addrNorm.contains(normalizedQuery);
  }

  List<DiscountOffer> _sortOffers(List<DiscountOffer> offers) {
    final sorted = [...offers];
    if (_sortOrder == DiscountSortOrder.newest) {
      sorted.sort((a, b) => b.message.date.compareTo(a.message.date));
      return sorted;
    }

    sorted.sort((a, b) {
      final aExp = a.expiry.expiresAt;
      final bExp = b.expiry.expiresAt;
      if (aExp != null && bExp != null) {
        final cmp = aExp.compareTo(bExp);
        return cmp != 0 ? cmp : b.message.date.compareTo(a.message.date);
      }
      if (aExp != null) return -1;
      if (bExp != null) return 1;
      return b.message.date.compareTo(a.message.date);
    });
    return sorted;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final l10n = context.l10n;
    final isDark = theme.brightness == Brightness.dark;
    final now = _now;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.discountsTabTitle),
        actions: [
          PopupMenuButton<DiscountSortOrder>(
            icon: const Icon(Icons.sort_rounded),
            tooltip: l10n.discountsSortTooltip,
            initialValue: _sortOrder,
            onSelected: (order) => setState(() => _sortOrder = order),
            itemBuilder: (context) => [
              PopupMenuItem(
                value: DiscountSortOrder.nearestExpiry,
                child: Text(l10n.discountsSortNearest),
              ),
              PopupMenuItem(
                value: DiscountSortOrder.newest,
                child: Text(l10n.discountsSortNewest),
              ),
            ],
          ),
          PopupMenuButton<int?>(
            icon: Badge(
              isLabelVisible: _selectedSim != null,
              label: Text(
                _selectedSim == null ? '' : l10n.digits(_selectedSim!),
              ),
              child: const Icon(Icons.sim_card_outlined),
            ),
            tooltip: l10n.simFilterTooltip,
            initialValue: _selectedSim,
            onSelected: (sim) {
              if (_selectedSim == sim) return;
              setState(() {
                _selectedSim = sim;
                _refreshDiscountsStream();
              });
            },
            itemBuilder: (context) => [
              PopupMenuItem(value: null, child: Text(l10n.allSims)),
              PopupMenuItem(value: 1, child: Text(l10n.simCard(1))),
              PopupMenuItem(value: 2, child: Text(l10n.simCard(2))),
            ],
          ),
        ],
      ),
      body: StreamBuilder<List<MessageEntity>>(
        stream: _discountsStream,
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
                      onPressed: () => setState(_refreshDiscountsStream),
                      icon: const Icon(Icons.refresh),
                      label: Text(l10n.retry),
                    ),
                  ],
                ),
              ),
            );
          }
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final rawMessages = snapshot.data ?? const <MessageEntity>[];
          final activeOffers = rawMessages
              .map(
                (msg) => _extractor.extract(
                  msg,
                  now: now,
                  isPersian: l10n.isPersian,
                ),
              )
              .where((offer) => offer.isActive)
              .toList();

          // Topic distribution across all active offers.
          final topicCounts = <DiscountTopic, int>{};
          for (final offer in activeOffers) {
            topicCounts[offer.topic] = (topicCounts[offer.topic] ?? 0) + 1;
          }
          final availableTopics = DiscountTopic.values
              .where((t) => (topicCounts[t] ?? 0) > 0)
              .toList();
          final effectiveTopic =
              _selectedTopic != null && availableTopics.contains(_selectedTopic)
                  ? _selectedTopic
                  : null;

          // Brand distribution respects active topic selection so counts stay intuitive.
          final topicScoped = effectiveTopic == null
              ? activeOffers
              : activeOffers.where((o) => o.topic == effectiveTopic).toList();
          final brandCounts = <String, int>{};
          for (final offer in topicScoped) {
            brandCounts[offer.brandName] =
                (brandCounts[offer.brandName] ?? 0) + 1;
          }
          final availableBrands = brandCounts.keys.toList()
            ..sort((a, b) {
              final countCmp = brandCounts[b]!.compareTo(brandCounts[a]!);
              return countCmp != 0 ? countCmp : a.compareTo(b);
            });
          final effectiveBrand =
              _selectedBrand != null && availableBrands.contains(_selectedBrand)
                  ? _selectedBrand
                  : null;

          final normalizedQuery = normalizeText(_searchQuery);
          final hasAnyActiveFilter = normalizedQuery.isNotEmpty ||
              effectiveTopic != null ||
              effectiveBrand != null ||
              _onlyWithCode ||
              _onlyExpiringSoon;

          final filteredOffers = _sortOffers(
            topicScoped.where((offer) {
              if (effectiveBrand != null && offer.brandName != effectiveBrand) {
                return false;
              }
              if (_onlyWithCode && !offer.hasPromoCode) return false;
              if (_onlyExpiringSoon && !offer.isExpiringSoon) return false;
              return _matchesSearch(offer, normalizedQuery, l10n);
            }).toList(),
          );

          return RefreshIndicator(
            onRefresh: _syncService.syncInbox,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Fast Instant Search Input
                        TextField(
                          controller: _searchController,
                          onChanged: (value) =>
                              setState(() => _searchQuery = value),
                          textInputAction: TextInputAction.search,
                          decoration: InputDecoration(
                            hintText: l10n.discountsSearchHint,
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.close_rounded),
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() => _searchQuery = '');
                                    },
                                  )
                                : null,
                            filled: true,
                            fillColor: semantic.subtleSurface,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(
                                color: semantic.cardBorder,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(
                                color: semantic.cardBorder,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),

                        // Active Count Summary + SIM Banner
                        Wrap(
                          spacing: 10,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              l10n.discountsActiveCountSubtitle(
                                activeOffers.length,
                              ),
                              style: AppTextStyles.tabular(
                                theme.textTheme.labelMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (_selectedSim != null)
                              Text(
                                l10n.simFilterBanner(_selectedSim!),
                                style: AppTextStyles.tabular(
                                  theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.primary,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                          ],
                        ),

                        // Topic Category Strip
                        if (availableTopics.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 40),
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  Padding(
                                    padding:
                                        const EdgeInsetsDirectional.only(end: 8),
                                    child: ChoiceChip(
                                      label: Text(l10n.discountsAllTopicsChip),
                                      selected: effectiveTopic == null,
                                      onSelected: (_) =>
                                          setState(() => _selectedTopic = null),
                                    ),
                                  ),
                                  ...List.generate(availableTopics.length, (i) {
                                    final topic = availableTopics[i];
                                    final selected = effectiveTopic == topic;
                                    final count = topicCounts[topic] ?? 0;
                                    return Padding(
                                      padding: EdgeInsetsDirectional.only(
                                        end: i == availableTopics.length - 1
                                            ? 0
                                            : 8,
                                      ),
                                      child: ChoiceChip(
                                        label: Text(
                                          '${l10n.discountTopicLabel(topic)} (${l10n.digits(count)})',
                                        ),
                                        selected: selected,
                                        onSelected: (_) => setState(
                                          () => _selectedTopic =
                                              selected ? null : topic,
                                        ),
                                      ),
                                    );
                                  }),
                                ],
                              ),
                            ),
                          ),
                        ],

                        // Brand Strip (Snapp, Digikala, Azki, etc.)
                        if (availableBrands.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 40),
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  Padding(
                                    padding:
                                        const EdgeInsetsDirectional.only(end: 8),
                                    child: ChoiceChip(
                                      label: Text(
                                        l10n.discountsAllBrandsChip(
                                          topicScoped.length,
                                        ),
                                      ),
                                      selected: effectiveBrand == null,
                                      onSelected: (_) =>
                                          setState(() => _selectedBrand = null),
                                    ),
                                  ),
                                  ...List.generate(availableBrands.length, (i) {
                                    final brand = availableBrands[i];
                                    final count = brandCounts[brand] ?? 0;
                                    final brandColor = BankColors.colorFor(brand);
                                    final readable = BankColors.readableAccent(
                                      brandColor,
                                      theme.brightness,
                                    );
                                    final selected = effectiveBrand == brand;
                                    return Padding(
                                      padding: EdgeInsetsDirectional.only(
                                        end: i == availableBrands.length - 1
                                            ? 0
                                            : 8,
                                      ),
                                      child: ChoiceChip(
                                        avatar: selected
                                            ? null
                                            : Container(
                                                width: 8,
                                                height: 8,
                                                decoration: BoxDecoration(
                                                  color: brandColor,
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                        label: Text(
                                          '$brand (${l10n.digits(count)})',
                                          style: TextStyle(
                                            color: readable,
                                            fontWeight: selected
                                                ? FontWeight.bold
                                                : FontWeight.w600,
                                          ),
                                        ),
                                        selected: selected,
                                        checkmarkColor: readable,
                                        backgroundColor: brandColor.withValues(
                                          alpha: isDark ? 0.18 : 0.11,
                                        ),
                                        selectedColor: brandColor.withValues(
                                          alpha: isDark ? 0.30 : 0.21,
                                        ),
                                        side: BorderSide(
                                          color: brandColor.withValues(
                                            alpha: selected ? 0.65 : 0.28,
                                          ),
                                        ),
                                        onSelected: (_) => setState(
                                          () => _selectedBrand =
                                              selected ? null : brand,
                                        ),
                                      ),
                                    );
                                  }),
                                ],
                              ),
                            ),
                          ),
                        ],

                        // Quick Attribute Chips: With Code / Expiring Soon
                        if (activeOffers.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                FilterChip(
                                  avatar: const Icon(
                                    Icons.confirmation_number_outlined,
                                    size: 16,
                                  ),
                                  label: Text(l10n.discountsHasCodeFilter),
                                  selected: _onlyWithCode,
                                  showCheckmark: false,
                                  onSelected: (v) =>
                                      setState(() => _onlyWithCode = v),
                                ),
                                const SizedBox(width: 8),
                                FilterChip(
                                  avatar: Icon(
                                    Icons.timer_outlined,
                                    size: 16,
                                    color: semantic.warning,
                                  ),
                                  label: Text(l10n.discountsExpiringSoonFilter),
                                  selected: _onlyExpiringSoon,
                                  showCheckmark: false,
                                  onSelected: (v) =>
                                      setState(() => _onlyExpiringSoon = v),
                                ),
                                if (hasAnyActiveFilter) ...[
                                  const SizedBox(width: 8),
                                  TextButton(
                                    onPressed: _clearAllFilters,
                                    child: Text(l10n.discountsClearFilters),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                      ],
                    ),
                  ),
                ),

                if (filteredOffers.isEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    sliver: SliverToBoxAdapter(
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 34,
                            horizontal: 20,
                          ),
                          child: Column(
                            children: [
                              Icon(
                                Icons.local_offer_outlined,
                                size: 42,
                                color: theme.colorScheme.outline,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                activeOffers.isEmpty
                                    ? l10n.discountsEmptyTitle
                                    : l10n.discountsEmptyFilterTitle,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                activeOffers.isEmpty
                                    ? l10n.discountsEmptySubtitle
                                    : l10n.discountsEmptyFilterSubtitle,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              if (activeOffers.isNotEmpty &&
                                  hasAnyActiveFilter) ...[
                                const SizedBox(height: 12),
                                OutlinedButton(
                                  onPressed: _clearAllFilters,
                                  child: Text(l10n.discountsClearFilters),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    sliver: SliverList.builder(
                      itemCount: filteredOffers.length,
                      itemBuilder: (context, index) {
                        final offer = filteredOffers[index];
                        return DiscountOfferCard(
                          key: ValueKey(offer.message.smsId),
                          offer: offer,
                          now: now,
                          onOpenUrl: _handleOpenUrl,
                          onTap: () => showMessageDetailSheet(
                            context: context,
                            message: offer.message,
                            repository: _repository,
                            statusBadge: offer.expiry.hasExpiry
                                ? DiscountExpiryBadge(
                                    isExpired: false,
                                    jalaliExpiry: offer.expiry.jalaliExpiry,
                                  )
                                : null,
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
