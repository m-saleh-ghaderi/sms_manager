import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:reorderable_grid_view/reorderable_grid_view.dart';

import '../../../../core/router/app_router.dart';
import '../../../../domain/entities/category_info.dart';
import 'category_card.dart';

/// Grid layout for displaying and drag-reordering category cards.
///
/// Follows Single Responsibility Principle (SRP): Responsible solely for
/// the responsive 2-column reorderable grid layout and dispatching events.
class CategoryGrid extends StatelessWidget {
  const CategoryGrid({
    super.key,
    required this.categories,
    this.selectedSim,
    this.onReorder,
  });

  final List<CategoryInfo> categories;
  final int? selectedSim;
  final ReorderCallback? onReorder;

  @override
  Widget build(BuildContext context) {
    final simQuery = selectedSim != null ? '?sim=$selectedSim' : '';

    return ReorderableGridView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      physics: const BouncingScrollPhysics(),
      dragEnabled: onReorder != null,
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
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 1.25,
      ),
      itemCount: categories.length,
      itemBuilder: (context, index) {
        final category = categories[index];
        return CategoryCard(
          key: ValueKey(category.id),
          category: category,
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
  }
}
