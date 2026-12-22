import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:reorderable_grid_view/reorderable_grid_view.dart';

import '../../../../core/router/app_router.dart';
import '../../../../domain/entities/category_info.dart';
import 'category_card.dart';

/// Responsive, accessible grid layout for displaying and reordering category cards.
class CategoryGrid extends StatelessWidget {
  const CategoryGrid({
    super.key,
    required this.categories,
    this.selectedSim,
    this.onReorder,
    this.isEditingOrder = false,
  });

  final List<CategoryInfo> categories;
  final int? selectedSim;
  final ReorderCallback? onReorder;
  final bool isEditingOrder;

  @override
  Widget build(BuildContext context) {
    final simQuery = selectedSim != null ? '?sim=$selectedSim' : '';
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final crossAxisCount = width >= 900
            ? 4
            : width >= 600
                ? 3
                : 2;
        final mainAxisExtent = 132.0 + math.max(0.0, textScale - 1.0) * 68.0;

        return ReorderableGridView.builder(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          dragEnabled: isEditingOrder && onReorder != null,
          onReorder: onReorder ?? (_, _) {},
          onDragStart: (_) => HapticFeedback.mediumImpact(),
          dragWidgetBuilderV2: DragWidgetBuilderV2(
            builder: (_, child, _) => Material(
              type: MaterialType.transparency,
              child: Transform.scale(
                scale: 1.03,
                child: child,
              ),
            ),
          ),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            mainAxisExtent: mainAxisExtent,
          ),
          itemCount: categories.length,
          itemBuilder: (context, index) {
            final category = categories[index];
            return CategoryCard(
              key: ValueKey(category.id),
              category: category,
              isEditingOrder: isEditingOrder,
              canMovePrevious: index > 0,
              canMoveNext: index < categories.length - 1,
              onMovePrevious: onReorder != null && index > 0
                  ? () => onReorder!(index, index - 1)
                  : null,
              onMoveNext: onReorder != null && index < categories.length - 1
                  ? () => onReorder!(index, index + 1)
                  : null,
              onTap: () {
                if (category.id == 'recent') {
                  context.push('${AppRouter.inboxPath}$simQuery');
                } else {
                  context.push(
                    '${AppRouter.categoryDetailPath(category.id)}$simQuery',
                  );
                }
              },
            );
          },
        );
      },
    );
  }
}
