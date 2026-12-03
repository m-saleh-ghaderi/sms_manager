import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_semantic_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../domain/entities/category_info.dart';

/// Individual category card showing icon, name, message count, and unread badge.
///
/// Follows Single Responsibility Principle (SRP): strictly responsible for
/// rendering a single category representation with its visual state.
class CategoryCard extends StatelessWidget {
  const CategoryCard({
    super.key,
    required this.category,
    this.onTap,
    this.isEditingOrder = false,
    this.canMovePrevious = false,
    this.canMoveNext = false,
    this.onMovePrevious,
    this.onMoveNext,
  });

  final CategoryInfo category;
  final VoidCallback? onTap;
  final bool isEditingOrder;
  final bool canMovePrevious;
  final bool canMoveNext;
  final VoidCallback? onMovePrevious;
  final VoidCallback? onMoveNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final readableColor = AppSemanticColors.readableAccent(
      category.color,
      theme.brightness,
    );
    final isDark = theme.brightness == Brightness.dark;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: isEditingOrder ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Category icon in an accessible soft rounded badge
                  Container(
                    width: isEditingOrder ? 36 : 42,
                    height: isEditingOrder ? 36 : 42,
                    decoration: BoxDecoration(
                      color: category.color.withValues(
                        alpha: isDark ? 0.20 : 0.13,
                      ),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: category.color.withValues(
                          alpha: isDark ? 0.35 : 0.22,
                        ),
                        width: 0.8,
                      ),
                    ),
                    child: Icon(
                      category.icon,
                      color: readableColor,
                      size: isEditingOrder ? 19 : 22,
                    ),
                  ),
                  if (isEditingOrder)
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerEnd,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: l10n.moveUpAction,
                              style: IconButton.styleFrom(
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                minimumSize: const Size(34, 34),
                                padding: EdgeInsets.zero,
                              ),
                              onPressed:
                                  canMovePrevious ? onMovePrevious : null,
                              icon: const Icon(
                                Icons.arrow_upward_rounded,
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 2),
                            IconButton(
                              tooltip: l10n.moveDownAction,
                              style: IconButton.styleFrom(
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                minimumSize: const Size(34, 34),
                                padding: EdgeInsets.zero,
                              ),
                              onPressed: canMoveNext ? onMoveNext : null,
                              icon: const Icon(
                                Icons.arrow_downward_rounded,
                                size: 18,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else if (category.unreadCount > 0)
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          l10n.digits(category.unreadCount),
                          style: AppTextStyles.tabular(
                            theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onPrimary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l10n.categoryName(category.id, fallbackFa: category.name),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n.messageCountLabel(category.messageCount),
                    style: AppTextStyles.tabular(
                      theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
