import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_semantic_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/bank_colors.dart';
import '../../../../core/utils/currency_formatter.dart';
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
    final semantic = context.semanticColors;
    final l10n = context.l10n;
    final isSingleBank = selectedBank != null;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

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

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [semantic.heroStart, semantic.heroEnd],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.14),
        ),
        boxShadow: [
          BoxShadow(
            color: semantic.heroStart.withValues(alpha: 0.18),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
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
                        color: semantic.onHeroMuted,
                      ),
                      Text(
                        isSingleBank
                            ? l10n.singleBankBalanceTitle
                            : l10n.portfolioBalanceTitle,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: semantic.onHero,
                        ),
                      ),
                      if (isSingleBank)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            l10n.bankName(selectedBank!),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: semantic.onHero,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                CurrencyUnitToggle(
                  unit: unit,
                  onUnitChanged: onUnitChanged,
                  onHeroSurface: true,
                ),
              ],
            ),
            const SizedBox(height: 14),

            if (!hasData)
              Text(
                isSingleBank
                    ? l10n.noBalanceSmsForBank(l10n.bankName(selectedBank!))
                    : l10n.noBalanceSmsAll,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: semantic.onHeroMuted,
                ),
              )
            else ...[
              Text(
                l10n.formatCurrency(displayBalanceRial, unit),
                style: AppTextStyles.tabular(
                  theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: semantic.onHero,
                  ),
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
                      l10n.banksWithBalanceCount(portfolio.banks.length),
                      style: AppTextStyles.tabular(
                        theme.textTheme.labelSmall?.copyWith(
                          color: semantic.onHeroMuted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  if (latestUpdate != null)
                    Text(
                      l10n.lastUpdateLabel(latestUpdate),
                      style: AppTextStyles.tabular(
                        theme.textTheme.labelSmall?.copyWith(
                          color: semantic.onHeroMuted,
                        ),
                      ),
                    ),
                ],
              ),

              // Portfolio mode ("همه بانک‌ها"): frosted per-bank breakdown cards
              if (!isSingleBank && portfolio.banks.isNotEmpty) ...[
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = (portfolio.banks.length == 1 ||
                            constraints.maxWidth < 280 ||
                            textScale > 1.35)
                        ? 1
                        : 2;
                    const spacing = 8.0;
                    final tileWidth =
                        (constraints.maxWidth - spacing * (columns - 1)) /
                            columns;

                    return Wrap(
                      spacing: spacing,
                      runSpacing: spacing,
                      children: portfolio.banks.map((bank) {
                        final bankColor = BankColors.colorFor(bank.bankName);
                        final dotColor =
                            Color.lerp(bankColor, Colors.white, 0.35) ??
                                bankColor;

                        return SizedBox(
                          width: tileWidth,
                          child: Material(
                            color: Colors.white.withValues(alpha: 0.11),
                            borderRadius: BorderRadius.circular(12),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: onSelectBank == null
                                  ? null
                                  : () => onSelectBank!(bank.bankName),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.18),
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
                                            color: dotColor,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            l10n.bankName(bank.bankName),
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                              color: semantic.onHeroMuted,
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
                                      l10n.formatCurrency(
                                        bank.totalBalanceRial,
                                        unit,
                                      ),
                                      style: AppTextStyles.tabular(
                                        theme.textTheme.labelMedium?.copyWith(
                                          color: semantic.onHero,
                                          fontWeight: FontWeight.w700,
                                        ),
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

              // Single bank mode: per-card breakdown frosted pills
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
                        ? l10n.cardTailLabel(card.cardTail!)
                        : l10n.otherAccounts;
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.18),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$cardLabel:',
                            style: AppTextStyles.tabular(
                              theme.textTheme.labelSmall?.copyWith(
                                color: semantic.onHeroMuted,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            l10n.formatCurrency(card.balanceRial, unit),
                            style: AppTextStyles.tabular(
                              theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: semantic.onHero,
                              ),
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
    this.onHeroSurface = false,
  });

  final CurrencyUnit unit;
  final ValueChanged<CurrencyUnit> onUnitChanged;
  final bool onHeroSurface;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: onHeroSurface
            ? Colors.white.withValues(alpha: 0.14)
            : theme.colorScheme.surface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(20),
      ),
      padding: const EdgeInsets.all(3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _UnitPill(
            label: context.l10n.currencyUnitLabel(CurrencyUnit.toman),
            selected: unit == CurrencyUnit.toman,
            onHeroSurface: onHeroSurface,
            onTap: () => onUnitChanged(CurrencyUnit.toman),
          ),
          _UnitPill(
            label: context.l10n.currencyUnitLabel(CurrencyUnit.rial),
            selected: unit == CurrencyUnit.rial,
            onHeroSurface: onHeroSurface,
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
    required this.onHeroSurface,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool onHeroSurface;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selectedBg =
        onHeroSurface ? Colors.white : theme.colorScheme.primary;
    final selectedFg =
        onHeroSurface ? const Color(0xFF0F172A) : theme.colorScheme.onPrimary;
    final unselectedFg =
        onHeroSurface ? Colors.white.withValues(alpha: 0.85) : theme.colorScheme.onSurface;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppSemanticColors.motionDuration(
            context,
            const Duration(milliseconds: 180),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? selectedBg : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: selected ? selectedFg : unselectedFg,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }
}
