import 'package:flutter/material.dart';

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
    final isDark = theme.brightness == Brightness.dark;

    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: padding,
        children: [
          ChoiceChip(
            avatar: const Icon(Icons.local_offer_rounded, size: 16),
            label: Text('همه ($totalCount)'),
            selected: selectedFilter == DiscountFilter.all,
            onSelected: (_) => onSelectFilter(DiscountFilter.all),
          ),
          const SizedBox(width: 8),
          ChoiceChip(
            avatar: Icon(
              Icons.check_circle_outline_rounded,
              size: 16,
              color: selectedFilter == DiscountFilter.active
                  ? Colors.green.shade700
                  : Colors.green.shade600,
            ),
            label: Text(
              'فعال ($activeCount)',
              style: TextStyle(
                color: selectedFilter == DiscountFilter.active
                    ? (isDark ? Colors.green.shade300 : Colors.green.shade800)
                    : null,
                fontWeight: selectedFilter == DiscountFilter.active
                    ? FontWeight.bold
                    : FontWeight.w500,
              ),
            ),
            selected: selectedFilter == DiscountFilter.active,
            selectedColor:
                Colors.green.withValues(alpha: isDark ? 0.25 : 0.14),
            checkmarkColor:
                isDark ? Colors.green.shade300 : Colors.green.shade800,
            onSelected: (_) => onSelectFilter(DiscountFilter.active),
          ),
          const SizedBox(width: 8),
          ChoiceChip(
            avatar: Icon(
              Icons.event_busy_rounded,
              size: 16,
              color: theme.colorScheme.error,
            ),
            label: Text(
              'منقضی شده ($expiredCount)',
              style: TextStyle(
                color: selectedFilter == DiscountFilter.expired
                    ? theme.colorScheme.error
                    : null,
                fontWeight: selectedFilter == DiscountFilter.expired
                    ? FontWeight.bold
                    : FontWeight.w500,
              ),
            ),
            selected: selectedFilter == DiscountFilter.expired,
            selectedColor:
                theme.colorScheme.error.withValues(alpha: isDark ? 0.24 : 0.12),
            checkmarkColor: theme.colorScheme.error,
            onSelected: (_) => onSelectFilter(DiscountFilter.expired),
          ),
        ],
      ),
    );
  }
}

/// Status badge rendered on discount message tiles and detail sheets.
class DiscountExpiryBadge extends StatelessWidget {
  const DiscountExpiryBadge({
    super.key,
    required this.isExpired,
    this.formattedExpiryDate,
  });

  final bool isExpired;
  final String? formattedExpiryDate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final Color fgColor;
    final Color bgColor;
    final Color borderColor;
    final IconData icon;
    final String label;

    if (isExpired) {
      fgColor = theme.colorScheme.error;
      bgColor = theme.colorScheme.errorContainer.withValues(
        alpha: isDark ? 0.45 : 0.65,
      );
      borderColor = theme.colorScheme.error.withValues(
        alpha: isDark ? 0.45 : 0.35,
      );
      icon = Icons.event_busy_rounded;
      label = formattedExpiryDate != null
          ? 'منقضی شده • $formattedExpiryDate'
          : 'منقضی شده';
    } else {
      fgColor = isDark ? Colors.green.shade300 : Colors.green.shade800;
      bgColor = Colors.green.withValues(alpha: isDark ? 0.20 : 0.11);
      borderColor = Colors.green.withValues(alpha: isDark ? 0.42 : 0.30);
      icon = Icons.event_available_rounded;
      label = formattedExpiryDate != null
          ? 'معتبر تا $formattedExpiryDate'
          : 'فعال';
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
              fontSize: 10.5,
            ),
          ),
        ],
      ),
    );
  }
}
