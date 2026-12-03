import 'package:flutter/material.dart';

import '../../../../core/theme/bank_colors.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/bank_filter_strip.dart';
import '../../../../domain/entities/financial_insights.dart';

/// Displays either the combined portfolio balance with small color-coded
/// per-bank cards ("همه بانک‌ها") or a selected bank's latest balance & cards
/// inside a neutral container card.
class BankBalanceCard extends StatelessWidget {
  const BankBalanceCard({
    super.key,
    required this.portfolio,
    required this.unit,
    required this.onUnitChanged,
    this.selectedBank,
    this.onSelectBank,
  });

  final PortfolioBalanceSummary portfolio;
  final CurrencyUnit unit;
  final ValueChanged<CurrencyUnit> onUnitChanged;
  final String? selectedBank;
  final ValueChanged<String?>? onSelectBank;


  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isSingleBank = selectedBank != null;

    BankBalanceSummary? singleBankSummary;
    if (isSingleBank) {
      for (final b in portfolio.banks) {
        if (b.bankName == selectedBank) {
          singleBankSummary = b;
          break;
        }
      }
    }

    final hasData = isSingleBank
        ? singleBankSummary != null
        : portfolio.hasAnyBalance;
    final displayBalanceRial = isSingleBank
        ? (singleBankSummary?.totalBalanceRial ?? 0)
        : portfolio.totalBalanceRial;
    final latestUpdate = isSingleBank
        ? singleBankSummary?.latestUpdate
        : portfolio.latestUpdate;

    return Card(
      elevation: 0,
      color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.55),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: theme.colorScheme.secondary.withValues(alpha: 0.25),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header row + Currency Unit Switcher
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Icon(
                        Icons.account_balance_wallet_rounded,
                        size: 20,
                        color: theme.colorScheme.secondary,
                      ),
                      Text(
                        isSingleBank
                            ? context.l10n.singleBankBalanceTitle
                            : context.l10n.portfolioBalanceTitle,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.onSecondaryContainer,
                        ),
                      ),
                      if (isSingleBank)
                        BankNameBadge(bankName: selectedBank!),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                CurrencyUnitToggle(
                  unit: unit,
                  onUnitChanged: onUnitChanged,
                ),
              ],
            ),
            const SizedBox(height: 12),

            if (!hasData)
              Text(
                isSingleBank
                    ? context.l10n.noBalanceSmsForBank(
                        context.l10n.bankName(selectedBank!),
                      )
                    : context.l10n.noBalanceSmsAll,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else ...[
              Text(
                context.l10n.formatCurrency(displayBalanceRial, unit),
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.onSecondaryContainer,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (!isSingleBank)
                    Text(
                      context.l10n.banksWithBalanceCount(portfolio.banks.length),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSecondaryContainer
                            .withValues(alpha: 0.85),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  if (latestUpdate != null)
                    Text(
                      context.l10n.lastUpdateLabel(latestUpdate),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),

              // Portfolio mode ("همه بانک‌ها"): small soft colored cards per bank (Image-1 pill style)
              if (!isSingleBank && portfolio.banks.isNotEmpty) ...[
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = portfolio.banks.length == 1 ? 1 : 2;
                    const spacing = 8.0;
                    final tileWidth =
                        (constraints.maxWidth - spacing * (columns - 1)) /
                            columns;

                    return Wrap(
                      spacing: spacing,
                      runSpacing: spacing,
                      children: portfolio.banks.map((bank) {
                        final bankColor = BankColors.colorFor(bank.bankName);
                        final accentText = BankColors.readableAccent(
                          bankColor,
                          theme.brightness,
                        );

                        return SizedBox(
                          width: tileWidth,
                          child: Material(
                            color: bankColor.withValues(
                              alpha: isDark ? 0.18 : 0.11,
                            ),
                            borderRadius: BorderRadius.circular(10),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: onSelectBank == null
                                  ? null
                                  : () => onSelectBank!(bank.bankName),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: bankColor.withValues(
                                      alpha: isDark ? 0.40 : 0.28,
                                    ),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          width: 8,
                                          height: 8,
                                          decoration: BoxDecoration(
                                            color: bankColor,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            context.l10n.bankName(bank.bankName),
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                              color:
                                                  theme.colorScheme.onSurface,
                                              fontWeight: FontWeight.w600,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      context.l10n.formatCurrency(
                                        bank.totalBalanceRial,
                                        unit,
                                      ),
                                      style:
                                          theme.textTheme.labelMedium?.copyWith(
                                        color: accentText,
                                        fontWeight: FontWeight.bold,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
              ],

              // Single bank mode: neutral per-card breakdown pills
              if (isSingleBank &&
                  singleBankSummary != null &&
                  (singleBankSummary.cards.length > 1 ||
                      singleBankSummary.cards.first.cardTail != null)) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: singleBankSummary.cards.map((card) {
                    final cardLabel = card.cardTail != null
                        ? context.l10n.cardTailLabel(card.cardTail!)
                        : context.l10n.otherAccounts;
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface.withValues(alpha: 0.78),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$cardLabel:',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            context.l10n.formatCurrency(card.balanceRial, unit),
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// Shared Toman / Rial segmented pill toggle.
class CurrencyUnitToggle extends StatelessWidget {
  const CurrencyUnitToggle({
    super.key,
    required this.unit,
    required this.onUnitChanged,
  });

  final CurrencyUnit unit;
  final ValueChanged<CurrencyUnit> onUnitChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(20),
      ),
      padding: const EdgeInsets.all(2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _UnitPill(
            label: context.l10n.currencyUnitLabel(CurrencyUnit.toman),
            selected: unit == CurrencyUnit.toman,
            onTap: () => onUnitChanged(CurrencyUnit.toman),
          ),
          _UnitPill(
            label: context.l10n.currencyUnitLabel(CurrencyUnit.rial),
            selected: unit == CurrencyUnit.rial,
            onTap: () => onUnitChanged(CurrencyUnit.rial),
          ),
        ],
      ),
    );
  }
}

class _UnitPill extends StatelessWidget {
  const _UnitPill({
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
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? theme.colorScheme.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: selected
                ? theme.colorScheme.onPrimary
                : theme.colorScheme.onSurface,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}
