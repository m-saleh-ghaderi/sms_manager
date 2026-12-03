import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_semantic_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/bank_colors.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/bank_filter_strip.dart';
import '../../../../domain/entities/message_entity.dart';

/// Card displaying a single persisted bank SMS transaction with its bank's
/// dedicated brand color, Shamsi timestamp, credit/debit icon badge, and SIM tag.
class BankTransactionTile extends StatelessWidget {
  const BankTransactionTile({
    super.key,
    required this.message,
    required this.unit,
    this.onTap,
  });

  final MessageEntity message;
  final CurrencyUnit unit;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final isCredit = message.txType == TransactionType.credit;
    final isDebit = message.txType == TransactionType.debit;

    final txAccentColor = isCredit
        ? semantic.credit
        : isDebit
            ? semantic.debit
            : theme.colorScheme.primary;

    final leadingIcon = isCredit
        ? Icons.arrow_downward_rounded
        : isDebit
            ? Icons.arrow_upward_rounded
            : Icons.account_balance_rounded;

    final dateLabel = context.l10n.formatDateTimeCompact(message.date);

    final amountRial = message.amountRial;
    final formattedValue = amountRial != null && amountRial > 0
        ? context.l10n.formatCurrency(amountRial, unit, includeUnit: false)
        : null;
    final unitText = context.l10n.currencyUnitLabel(unit);
    final amountText = formattedValue != null
        ? '${isCredit ? '\u200E+' : isDebit ? '\u200E-' : ''}$formattedValue $unitText'
        : context.l10n.bankNotificationFallback;

    final displayBankTitle = message.bankName?.trim().isNotEmpty == true
        ? message.bankName!.trim()
        : (message.address.isEmpty ? context.l10n.unknownBank : message.address);
    final bankColor = BankColors.colorFor(displayBankTitle);
    final balanceText = message.balanceRial != null
        ? context.l10n.balanceLine(message.balanceRial!, unit)
        : null;

    return BankAccentCard(
      bankColor: bankColor,
      borderRadius: 16,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: txAccentColor.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(leadingIcon, color: txAccentColor, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      BankNameBadge(bankName: displayBankTitle),
                      if (message.cardTail != null)
                        Text(
                          context.l10n.cardTailLabel(message.cardTail!),
                          style: AppTextStyles.tabular(
                            theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                      if (message.simSlot != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: semantic.subtleSurface,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            context.l10n.simBadge(message.simSlot!),
                            style: AppTextStyles.tabular(
                              theme.textTheme.labelSmall?.copyWith(
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    message.body.replaceAll(RegExp(r'\s+'), ' ').trim(),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        dateLabel,
                        style: AppTextStyles.tabular(
                          theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.outline,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                      if (balanceText != null)
                        Text(
                          balanceText,
                          style: AppTextStyles.tabular(
                            theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.secondary,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  amountText,
                  style: AppTextStyles.tabular(
                    theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: amountRial != null && amountRial > 0
                          ? txAccentColor
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
