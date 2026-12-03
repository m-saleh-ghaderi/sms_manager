import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_semantic_colors.dart';
import '../../../../core/utils/jalali_date.dart';

/// Filter options shown inside the Discount category screen.
enum DiscountFilter {
  all,
  active,
  expired,
}

/// Horizontal filter strip allowing users to toggle between all, active,
/// and expired discount messages with live item counts.
class DiscountFilterStrip extends StatelessWidget {
  const DiscountFilterStrip({
    super.key,
    required this.selectedFilter,
    required this.totalCount,
    required this.activeCount,
    required this.expiredCount,
    required this.onSelectFilter,
    this.padding = EdgeInsets.zero,
  });

  final DiscountFilter selectedFilter;
  final int totalCount;
  final int activeCount;
  final int expiredCount;
  final ValueChanged<DiscountFilter> onSelectFilter;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final l10n = context.l10n;
    final isDark = theme.brightness == Brightness.dark;

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: padding,
        child: Row(
          children: [
            ChoiceChip(
              avatar: const Icon(Icons.local_offer_rounded, size: 16),
              label: Text(l10n.discountFilterAll(totalCount)),
              selected: selectedFilter == DiscountFilter.all,
              onSelected: (_) => onSelectFilter(DiscountFilter.all),
            ),
            const SizedBox(width: 8),
            ChoiceChip(
              avatar: Icon(
                Icons.check_circle_outline_rounded,
                size: 16,
                color: semantic.credit,
              ),
              label: Text(
                l10n.discountFilterActive(activeCount),
                style: TextStyle(
                  color: selectedFilter == DiscountFilter.active
                      ? semantic.credit
                      : null,
                  fontWeight: selectedFilter == DiscountFilter.active
                      ? FontWeight.bold
                      : FontWeight.w500,
                ),
              ),
              selected: selectedFilter == DiscountFilter.active,
              selectedColor: semantic.credit.withValues(
                alpha: isDark ? 0.22 : 0.12,
              ),
              checkmarkColor: semantic.credit,
              onSelected: (_) => onSelectFilter(DiscountFilter.active),
            ),
            const SizedBox(width: 8),
            ChoiceChip(
              avatar: Icon(
                Icons.event_busy_rounded,
                size: 16,
                color: semantic.debit,
              ),
              label: Text(
                l10n.discountFilterExpired(expiredCount),
                style: TextStyle(
                  color: selectedFilter == DiscountFilter.expired
                      ? semantic.debit
                      : null,
                  fontWeight: selectedFilter == DiscountFilter.expired
                      ? FontWeight.bold
                      : FontWeight.w500,
                ),
              ),
              selected: selectedFilter == DiscountFilter.expired,
              selectedColor: semantic.debit.withValues(
                alpha: isDark ? 0.22 : 0.12,
              ),
              checkmarkColor: semantic.debit,
              onSelected: (_) => onSelectFilter(DiscountFilter.expired),
            ),
          ],
        ),
      ),
    );
  }
}

/// Status badge rendered on discount message tiles and detail sheets.
class DiscountExpiryBadge extends StatelessWidget {
  const DiscountExpiryBadge({
    super.key,
    required this.isExpired,
    this.jalaliExpiry,
  });

  final bool isExpired;
  final JalaliDate? jalaliExpiry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final l10n = context.l10n;
    final isDark = theme.brightness == Brightness.dark;

    final Color fgColor;
    final Color bgColor;
    final Color borderColor;
    final IconData icon;
    final String label;

    if (isExpired) {
      fgColor = semantic.debit;
      bgColor = semantic.debit.withValues(alpha: isDark ? 0.18 : 0.10);
      borderColor = semantic.debit.withValues(alpha: isDark ? 0.42 : 0.28);
      icon = Icons.event_busy_rounded;
      label = l10n.discountExpiredBadge(jalaliExpiry);
    } else {
      fgColor = semantic.credit;
      bgColor = semantic.credit.withValues(alpha: isDark ? 0.18 : 0.10);
      borderColor = semantic.credit.withValues(alpha: isDark ? 0.40 : 0.28);
      icon = Icons.event_available_rounded;
      label = l10n.discountValidBadge(jalaliExpiry);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor, width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fgColor),
          const SizedBox(width: 4),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: fgColor,
              fontWeight: FontWeight.bold,
              fontSize: 11.5,
            ),
          ),
        ],
      ),
    );
  }
}
