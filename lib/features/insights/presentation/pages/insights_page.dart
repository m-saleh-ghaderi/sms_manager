import 'package:flutter/material.dart';

import '../../../../core/config/app_feature_flags.dart';
import '../../../../core/di/app_dependencies.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_semantic_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/debug_bank_sms_seeder.dart';
import '../../../../core/utils/jalali_date.dart';
import '../../../../core/widgets/bank_filter_strip.dart';
import '../../../../data/sync/message_sync_service.dart';
import '../../../../domain/entities/financial_insights.dart';
import '../../../../domain/entities/message_entity.dart';
import '../../../../domain/repositories/message_repository.dart';
import '../../../../domain/usecases/compute_bank_balances.dart';
import '../../../../domain/usecases/compute_financial_insights.dart';
import '../../../inbox/presentation/widgets/message_detail_sheet.dart';
import '../widgets/bank_balance_card.dart';
import '../widgets/bank_transaction_tile.dart';
import '../widgets/monthly_cashflow_bar_chart.dart';
import '../widgets/shamsi_date_range_dialog.dart';

/// Financial Insights page backed by real `bank` SMS records in Drift SQLite.
///
/// Features:
/// - Dynamic bank filter chips ("همه بانک‌ها" + banks found in user's SMS)
/// - Total or per-bank (with per-card breakdown) balance card
/// - Shamsi time-range presets and custom Shamsi range picker
/// - Amounts formatted consistently in Toman
/// - Dual-SIM filtering (`همه`, `سیم ۱`, `سیم ۲`)
/// - Monthly deposit vs withdrawal bar chart & interactive transaction list
class InsightsPage extends StatefulWidget {
  const InsightsPage({
    super.key,
    this.repository,
    this.syncService,
    this.nowProvider,
  });

  final IMessageRepository? repository;
  final MessageSyncService? syncService;
  final DateTime Function()? nowProvider;

  @override
  State<InsightsPage> createState() => _InsightsPageState();
}

class _InsightsPageState extends State<InsightsPage> {
  late final IMessageRepository _repository;
  late final MessageSyncService _syncService;
  final _calculator = const ComputeFinancialInsights();
  final _balanceCalculator = const ComputeBankBalances();

  InsightsTimeFilter _timeFilter = InsightsTimeFilter.last6Months;
  InsightsTxFilter _txFilter = InsightsTxFilter.all;
  static const CurrencyUnit _currencyUnit = CurrencyUnit.toman;
  String? _selectedBank;
  int? _selectedSim;
  JalaliDate? _customStart;
  JalaliDate? _customEnd;
  late Stream<List<String>> _banksStream;
  Stream<List<MessageEntity>>? _balancesStream;
  int? _cachedBalancesSim;
  String? _cachedBalancesBank;
  Stream<List<MessageEntity>>? _txStream;
  int? _cachedTxSim;
  String? _cachedTxBank;
  DateTime? _cachedTxStart;
  DateTime? _cachedTxEnd;

  @override
  void initState() {
    super.initState();
    _repository =
        widget.repository ?? AppDependencies.instance.messageRepository;
    _syncService = widget.syncService ?? AppDependencies.instance.syncService;
    _refreshBanksStream();
    _syncService.backfillBankMetadata();
    _syncService.refreshHistorySyncState();
  }

  void _refreshBanksStream() {
    _banksStream = _repository.watchDistinctBanks(
      simSlot: _selectedSim,
      onlyWithFinancialData: true,
    );
  }

  Stream<List<MessageEntity>> _getBalancesStream(String? effectiveBank) {
    if (_balancesStream == null ||
        _cachedBalancesSim != _selectedSim ||
        _cachedBalancesBank != effectiveBank) {
      _cachedBalancesSim = _selectedSim;
      _cachedBalancesBank = effectiveBank;
      _balancesStream = _repository.watchBankBalanceMessages(
        simSlot: _selectedSim,
        bankName: effectiveBank,
      );
    }
    return _balancesStream!;
  }

  Stream<List<MessageEntity>> _getTxStream(
    String? effectiveBank,
    InsightsDateRange dateRange,
  ) {
    if (_txStream == null ||
        _cachedTxSim != _selectedSim ||
        _cachedTxBank != effectiveBank ||
        _cachedTxStart != dateRange.start ||
        _cachedTxEnd != dateRange.end) {
      _cachedTxSim = _selectedSim;
      _cachedTxBank = effectiveBank;
      _cachedTxStart = dateRange.start;
      _cachedTxEnd = dateRange.end;
      _txStream = _repository.watchBankTransactions(
        simSlot: _selectedSim,
        bankName: effectiveBank,
        startDate: dateRange.start,
        endDate: dateRange.end,
      );
    }
    return _txStream!;
  }

  void _resetAllStreams() {
    _refreshBanksStream();
    _balancesStream = null;
    _txStream = null;
  }

  Future<void> _loadOlderThanOneYear() async {
    final imported = await _syncService.syncHistory(fullHistory: true);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.l10n.olderHistoryDoneMessage(imported)),
      ),
    );
  }

  Future<void> _onTimeFilterSelected(InsightsTimeFilter filter) async {
    if (filter == InsightsTimeFilter.custom) {
      final picked = await showShamsiDateRangeDialog(
        context,
        initialStart: _customStart,
        initialEnd: _customEnd,
      );
      if (picked == null || !mounted) return;
      setState(() {
        _timeFilter = InsightsTimeFilter.custom;
        _customStart = picked.start;
        _customEnd = picked.end;
      });
      return;
    }

    setState(() => _timeFilter = filter);
  }

  Future<void> _handleDebugSeedAction(String action) async {
    final seeder = DebugBankSmsSeeder(repository: _repository);
    if (action == 'seed') {
      final count = await seeder.seedSampleBankData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.bankDebugSeeded(count))),
      );
    } else if (action == 'clear') {
      final deleted = await seeder.clearDemoData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.bankDebugCleared(deleted))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dateRange = InsightsDateRange.fromFilter(
      _timeFilter,
      now: widget.nowProvider?.call(),
      customStart: _customStart,
      customEnd: _customEnd,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.insightsTitle),
        actions: [
          if (AppFeatureFlags.enableDebugSmsSeeders)
            PopupMenuButton<String>(
              icon: const Icon(Icons.science_outlined),
              tooltip: context.l10n.bankDebugTooltip,
              onSelected: _handleDebugSeedAction,
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'seed',
                  child: Text(context.l10n.bankDebugSeed),
                ),
                PopupMenuItem(
                  value: 'clear',
                  child: Text(context.l10n.bankDebugClear),
                ),
              ],
            ),
          PopupMenuButton<int?>(
            icon: Badge(
              isLabelVisible: _selectedSim != null,
              label: Text(
                _selectedSim == null ? '' : context.l10n.digits(_selectedSim!),
              ),
              child: const Icon(Icons.sim_card_outlined),
            ),
            tooltip: context.l10n.simFilterTooltip,
            initialValue: _selectedSim,
            onSelected: (sim) {
              if (_selectedSim == sim) return;
              setState(() {
                _selectedSim = sim;
                _refreshBanksStream();
              });
            },
            itemBuilder: (context) => [
              PopupMenuItem(value: null, child: Text(context.l10n.allSims)),
              PopupMenuItem(value: 1, child: Text(context.l10n.simCard(1))),
              PopupMenuItem(value: 2, child: Text(context.l10n.simCard(2))),
            ],
          ),
        ],
      ),
      body: StreamBuilder<List<String>>(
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
                      context.l10n.dbReadErrorTitle,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => setState(_resetAllStreams),
                      icon: const Icon(Icons.refresh),
                      label: Text(context.l10n.retry),
                    ),
                  ],
                ),
              ),
            );
          }
          final availableBanks = banksSnapshot.data ?? const <String>[];
          final effectiveBank =
              _selectedBank != null && availableBanks.contains(_selectedBank)
                  ? _selectedBank
                  : null;

          return StreamBuilder<List<MessageEntity>>(
            stream: _getBalancesStream(effectiveBank),
            builder: (context, balanceSnapshot) {
              final balanceMessages =
                  balanceSnapshot.data ?? const <MessageEntity>[];
              final portfolio = _balanceCalculator.compute(balanceMessages);

              return StreamBuilder<List<MessageEntity>>(
                stream: _getTxStream(effectiveBank, dateRange),
                builder: (context, txSnapshot) {
                  if (txSnapshot.hasError && !txSnapshot.hasData) {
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
                              context.l10n.dbReadErrorTitle,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              onPressed: () => setState(_resetAllStreams),
                              icon: const Icon(Icons.refresh),
                              label: Text(context.l10n.retry),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  if (txSnapshot.connectionState == ConnectionState.waiting &&
                      !txSnapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final messages = txSnapshot.data ?? const <MessageEntity>[];
                  final summary =
                      _calculator.compute(messages, range: dateRange);

                  final filteredTransactions = switch (_txFilter) {
                    InsightsTxFilter.all => summary.transactions,
                    InsightsTxFilter.credit => summary.transactions
                        .where((m) => m.txType == TransactionType.credit)
                        .toList(),
                    InsightsTxFilter.debit => summary.transactions
                        .where((m) => m.txType == TransactionType.debit)
                        .toList(),
                  };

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
                                // Dynamic User Bank Filter Strip
                                BankFilterStrip(
                                  banks: availableBanks,
                                  selectedBank: effectiveBank,
                                  onSelectBank: (bank) =>
                                      setState(() => _selectedBank = bank),
                                ),
                                const SizedBox(height: 8),

                                // Shamsi Time Filter Chips (adaptive height)
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minHeight: 44,
                                  ),
                                  child: SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      children: List.generate(
                                        InsightsTimeFilter.values.length,
                                        (index) {
                                          final filter =
                                              InsightsTimeFilter.values[index];
                                          final selected = _timeFilter == filter;
                                          return Padding(
                                            padding: EdgeInsetsDirectional.only(
                                              end: index ==
                                                      InsightsTimeFilter
                                                              .values.length -
                                                          1
                                                  ? 0
                                                  : 8,
                                            ),
                                            child: ChoiceChip(
                                              label: Text(
                                                context.l10n.timeFilterLabel(
                                                  filter,
                                                ),
                                              ),
                                              selected: selected,
                                              avatar: filter ==
                                                      InsightsTimeFilter.custom
                                                  ? const Icon(
                                                      Icons.date_range_rounded,
                                                      size: 16,
                                                    )
                                                  : null,
                                              onSelected: (_) =>
                                                  _onTimeFilterSelected(filter),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),

                                // Active Shamsi Range Label + SIM Indicator
                                Wrap(
                                  spacing: 10,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      context.l10n.dateRangeSummary(
                                        dateRange.startJalali,
                                        dateRange.endJalali,
                                      ),
                                      style: AppTextStyles.tabular(
                                        theme.textTheme.bodySmall?.copyWith(
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                    if (_selectedSim != null)
                                      Text(
                                        context.l10n.simFilterBanner(
                                          _selectedSim!,
                                        ),
                                        style: AppTextStyles.tabular(
                                          theme.textTheme.labelSmall?.copyWith(
                                            color: theme.colorScheme.primary,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                ValueListenableBuilder<HistorySyncState>(
                                  valueListenable: _syncService.historySyncState,
                                  builder: (context, historyState, _) {
                                    if (historyState.isSyncing) {
                                      return Padding(
                                        padding: const EdgeInsets.only(top: 10),
                                        child: Container(
                                          width: double.infinity,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 10,
                                          ),
                                          decoration: BoxDecoration(
                                            color: theme.colorScheme.primaryContainer
                                                .withValues(alpha: 0.45),
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            border: Border.all(
                                              color: theme.colorScheme.primary
                                                  .withValues(alpha: 0.25),
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              const SizedBox(
                                                width: 16,
                                                height: 16,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Text(
                                                  context.l10n
                                                      .historySyncingLabel(
                                                    historyState.importedCount,
                                                    isFull: historyState.scope ==
                                                        HistorySyncScope.all,
                                                  ),
                                                  style: AppTextStyles.tabular(
                                                    theme.textTheme.labelSmall
                                                        ?.copyWith(
                                                      color: theme.colorScheme
                                                          .onSurface,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    }
                                    if (historyState.canLoadOlderHistory) {
                                      return Padding(
                                        padding: const EdgeInsets.only(top: 8),
                                        child: Align(
                                          alignment:
                                              AlignmentDirectional.centerStart,
                                          child: OutlinedButton.icon(
                                            onPressed: _loadOlderThanOneYear,
                                            icon: const Icon(
                                              Icons.history_rounded,
                                              size: 18,
                                            ),
                                            label: Text(
                                              context
                                                  .l10n.loadOlderHistoryButton,
                                            ),
                                          ),
                                        ),
                                      );
                                    }
                                    return const SizedBox.shrink();
                                  },
                                ),
                                const SizedBox(height: 12),

                                // Hero Account / Portfolio Balance Card
                                BankBalanceCard(
                                  portfolio: portfolio,
                                  selectedBank: effectiveBank,
                                  unit: _currencyUnit,
                                  onSelectBank: (bank) =>
                                      setState(() => _selectedBank = bank),
                                ),
                                const SizedBox(height: 12),

                                // Neutral Cash Flow Overview Card
                                _SummaryOverviewCard(
                                  summary: summary,
                                  unit: _currencyUnit,
                                  selectedBank: effectiveBank,
                                ),
                                const SizedBox(height: 14),

                                // Monthly Deposit vs Withdrawal Bar Chart
                                MonthlyCashflowBarChart(
                                  months: summary.monthlyBreakdown,
                                  unit: _currencyUnit,
                                ),
                                const SizedBox(height: 20),

                                // Transactions Section Header + Filter Strip (stacked to avoid truncation)
                                Text(
                                  context.l10n.bankTransactionsHeader(
                                    filteredTransactions.length,
                                  ),
                                  style: AppTextStyles.tabular(
                                    theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minHeight: 42,
                                  ),
                                  child: SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      children: InsightsTxFilter.values
                                          .map((filter) {
                                        final selected = _txFilter == filter;
                                        return Padding(
                                          padding:
                                              const EdgeInsetsDirectional.only(
                                            end: 8,
                                          ),
                                          child: FilterChip(
                                            label: Text(
                                              context.l10n.txFilterLabel(filter),
                                            ),
                                            selected: selected,
                                            showCheckmark: false,
                                            onSelected: (_) => setState(
                                              () => _txFilter = filter,
                                            ),
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                              ],
                            ),
                          ),
                        ),
                        if (filteredTransactions.isEmpty)
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                            sliver: SliverToBoxAdapter(
                              child: Card(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 32,
                                    horizontal: 20,
                                  ),
                                  child: Column(
                                    children: [
                                      Icon(
                                        Icons.account_balance_wallet_outlined,
                                        size: 40,
                                        color: theme.colorScheme.outline,
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        effectiveBank != null
                                            ? context.l10n
                                                .noBankTxInRangeForBank(
                                                context.l10n.bankName(
                                                  effectiveBank,
                                                ),
                                              )
                                            : context.l10n.noBankTxInRange,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                          fontWeight: FontWeight.bold,
                                        ),
                                        textAlign: TextAlign.center,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        context.l10n.changeBankOrRangeHint,
                                        textAlign: TextAlign.center,
                                        style:
                                            theme.textTheme.bodySmall?.copyWith(
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                        ),
                                      ),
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
                              itemCount: filteredTransactions.length,
                              itemBuilder: (context, index) {
                                final msg = filteredTransactions[index];
                                return BankTransactionTile(
                                  key: ValueKey(msg.smsId),
                                  message: msg,
                                  unit: _currencyUnit,
                                  onTap: () => showMessageDetailSheet(
                                    context: context,
                                    message: msg,
                                    repository: _repository,
                                  ),
                                );
                              },
                            ),
                          ),
                      ],
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

class _SummaryOverviewCard extends StatelessWidget {
  const _SummaryOverviewCard({
    required this.summary,
    required this.unit,
    this.selectedBank,
  });

  final FinancialInsightsSummary summary;
  final CurrencyUnit unit;
  final String? selectedBank;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final l10n = context.l10n;
    final netColor = summary.netRial >= 0 ? semantic.credit : semantic.debit;
    final netPrefix = summary.netRial > 0 ? '\u200E+' : '';
    final formattedNet = summary.netRial < 0
        ? '\u200E-${l10n.formatCurrency(summary.netRial.abs(), unit)}'
        : '$netPrefix${l10n.formatCurrency(summary.netRial, unit)}';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              selectedBank != null
                  ? l10n.summaryCardTitleForBank(l10n.bankName(selectedBank!))
                  : l10n.summaryCardTitle,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _StatTile(
                    title: l10n.totalDeposits,
                    amount: l10n.formatCurrency(summary.totalCreditRial, unit),
                    color: semantic.credit,
                    icon: Icons.arrow_downward_rounded,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatTile(
                    title: l10n.totalWithdrawals,
                    amount: l10n.formatCurrency(summary.totalDebitRial, unit),
                    color: semantic.debit,
                    icon: Icons.arrow_upward_rounded,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: semantic.subtleSurface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: semantic.cardBorder, width: 0.8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      l10n.netBalanceWithCount(summary.transactionCount),
                      style: AppTextStyles.tabular(
                        theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    formattedNet,
                    style: AppTextStyles.tabular(
                      theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: netColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.title,
    required this.amount,
    required this.color,
    required this.icon,
  });

  final String title;
  final String amount;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: semantic.subtleSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: semantic.cardBorder, width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            amount,
            style: AppTextStyles.tabular(
              theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
