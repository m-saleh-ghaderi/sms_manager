import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_semantic_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/jalali_date.dart';
import '../../../../domain/entities/financial_insights.dart';

/// Monthly grouped bar chart displaying deposit (credit) vs withdrawal (debit)
/// amounts across Shamsi months, with interactive month selection details.
class MonthlyCashflowBarChart extends StatefulWidget {
  const MonthlyCashflowBarChart({
    super.key,
    required this.months,
    required this.unit,
  });

  final List<MonthlyCashFlow> months;
  final CurrencyUnit unit;

  @override
  State<MonthlyCashflowBarChart> createState() =>
      _MonthlyCashflowBarChartState();
}

class _MonthlyCashflowBarChartState extends State<MonthlyCashflowBarChart> {
  int? _selectedIndex;

  @override
  void didUpdateWidget(covariant MonthlyCashflowBarChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.months.length != oldWidget.months.length ||
        (_selectedIndex != null && _selectedIndex! >= widget.months.length)) {
      _selectedIndex = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final l10n = context.l10n;
    final months = widget.months;

    if (months.isEmpty) {
      return const SizedBox.shrink();
    }

    var maxAmountRial = 0;
    for (final m in months) {
      maxAmountRial = math.max(maxAmountRial, math.max(m.creditRial, m.debitRial));
    }

    final activeIndex = _selectedIndex ??
        (months.lastIndexWhere((m) => m.creditRial > 0 || m.debitRial > 0));
    final selectedMonth = (activeIndex >= 0 && activeIndex < months.length)
        ? months[activeIndex]
        : null;
    final selectedNetRial =
        selectedMonth != null ? selectedMonth.creditRial - selectedMonth.debitRial : 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header & Legend
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 6,
              children: [
                Text(
                  l10n.monthlyChartTitle,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _LegendDot(
                      color: semantic.credit,
                      icon: Icons.arrow_downward_rounded,
                      label: l10n.depositLabel,
                    ),
                    const SizedBox(width: 12),
                    _LegendDot(
                      color: semantic.debit,
                      icon: Icons.arrow_upward_rounded,
                      label: l10n.withdrawalLabel,
                    ),
                  ],
                ),
              ],
            ),

            // Interactive Month Detail Banner
            if (selectedMonth != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: semantic.subtleSurface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: semantic.cardBorder, width: 0.8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            l10n.monthDetailHeader(selectedMonth),
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          selectedNetRial < 0
                              ? '\u200E-${l10n.formatCurrency(selectedNetRial.abs(), widget.unit)}'
                              : '${selectedNetRial > 0 ? '\u200E+' : ''}${l10n.formatCurrency(selectedNetRial, widget.unit)}',
                          style: AppTextStyles.tabular(
                            theme.textTheme.labelMedium?.copyWith(
                              color: selectedNetRial >= 0
                                  ? semantic.credit
                                  : semantic.debit,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 16,
                      runSpacing: 4,
                      children: [
                        Text(
                          '${l10n.depositLabel}: ${l10n.formatCurrency(selectedMonth.creditRial, widget.unit)}',
                          style: AppTextStyles.tabular(
                            theme.textTheme.bodySmall?.copyWith(
                              color: semantic.credit,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          '${l10n.withdrawalLabel}: ${l10n.formatCurrency(selectedMonth.debitRial, widget.unit)}',
                          style: AppTextStyles.tabular(
                            theme.textTheme.bodySmall?.copyWith(
                              color: semantic.debit,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 16),

            if (maxAmountRial == 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: Text(
                    l10n.noChartTransactions,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            else
              _BarChartPlotArea(
                months: months,
                unit: widget.unit,
                maxAmountRial: maxAmountRial,
                selectedIndex: activeIndex,
                onSelectMonth: (index) {
                  setState(() => _selectedIndex = index);
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _BarChartPlotArea extends StatelessWidget {
  const _BarChartPlotArea({
    required this.months,
    required this.unit,
    required this.maxAmountRial,
    required this.selectedIndex,
    required this.onSelectMonth,
  });

  final List<MonthlyCashFlow> months;
  final CurrencyUnit unit;
  final int maxAmountRial;
  final int selectedIndex;
  final ValueChanged<int> onSelectMonth;

  static const double _chartHeight = 168;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final gridColor = semantic.cardBorder;
    final yTicks = [maxAmountRial, maxAmountRial ~/ 2, 0];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Y-Axis Labels
        SizedBox(
          width: 58,
          height: _chartHeight,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: yTicks
                .map(
                  (tick) => Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: Text(
                      context.l10n.formatCompactCurrency(tick, unit),
                      style: AppTextStyles.tabular(
                        theme.textTheme.labelSmall?.copyWith(
                          fontSize: 11.5,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
          ),
        ),

        // Bars + Gridlines
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              const minColumnWidth = 48.0;
              final neededWidth = months.length * minColumnWidth;
              final contentWidth = math.max(constraints.maxWidth, neededWidth);

              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                reverse: true,
                child: SizedBox(
                  width: contentWidth,
                  child: Column(
                    children: [
                      SizedBox(
                        height: _chartHeight,
                        child: Stack(
                          children: [
                            // Grid lines
                            Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: List.generate(
                                3,
                                (_) => Divider(
                                  height: 1,
                                  thickness: 0.9,
                                  color: gridColor,
                                ),
                              ),
                            ),

                            // Grouped Bars
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: List.generate(months.length, (i) {
                                final m = months[i];
                                final isSelected = i == selectedIndex;
                                final creditRatio =
                                    (m.creditRial / maxAmountRial)
                                        .clamp(0.0, 1.0);
                                final debitRatio =
                                    (m.debitRial / maxAmountRial)
                                        .clamp(0.0, 1.0);

                                return Expanded(
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: () => onSelectMonth(i),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                      ),
                                      decoration: isSelected
                                          ? BoxDecoration(
                                              color: theme.colorScheme.primary
                                                  .withValues(alpha: 0.10),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            )
                                          : null,
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          _AnimatedBar(
                                            ratio: creditRatio,
                                            maxHeight: _chartHeight - 6,
                                            color: semantic.credit,
                                          ),
                                          const SizedBox(width: 4),
                                          _AnimatedBar(
                                            ratio: debitRatio,
                                            maxHeight: _chartHeight - 6,
                                            color: semantic.debit,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),

                      // X-Axis Month Labels
                      Row(
                        children: List.generate(months.length, (i) {
                          final m = months[i];
                          final isSelected = i == selectedIndex;
                          return Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(6),
                              onTap: () => onSelectMonth(i),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 2),
                                child: Text(
                                  JalaliDate(m.year, m.month).localizedMonthName(
                                    isPersian: context.l10n.isPersian,
                                  ),
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 11.5,
                                    fontWeight: isSelected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: isSelected
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _AnimatedBar extends StatelessWidget {
  const _AnimatedBar({
    required this.ratio,
    required this.maxHeight,
    required this.color,
  });

  final double ratio;
  final double maxHeight;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final targetHeight = ratio <= 0 ? 3.0 : math.max(8.0, ratio * maxHeight);

    return AnimatedContainer(
      duration: AppSemanticColors.motionDuration(
        context,
        const Duration(milliseconds: 320),
      ),
      curve: Curves.easeOutCubic,
      width: 13,
      height: targetHeight,
      decoration: BoxDecoration(
        color: ratio <= 0 ? color.withValues(alpha: 0.22) : color,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({
    required this.color,
    required this.icon,
    required this.label,
  });

  final Color color;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(5),
          ),
          child: Icon(icon, size: 11, color: color),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
      ],
    );
  }
}
