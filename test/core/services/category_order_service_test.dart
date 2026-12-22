import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sms_manager/core/constants/app_constants.dart';
import 'package:sms_manager/core/services/category_order_service.dart';
import 'package:sms_manager/domain/entities/category_info.dart';
import 'package:sms_manager/features/home/presentation/widgets/category_card.dart';
import 'package:sms_manager/features/home/presentation/widgets/category_grid.dart';

void main() {
  group('CategoryOrderService', () {
    test('returns default order when nothing is saved', () async {
      SharedPreferences.setMockInitialValues({});
      final service = CategoryOrderService();

      await service.load();

      expect(
        service.loadOrder(),
        AppConstants.mockCategories.map((c) => c.id).toList(),
      );
    });

    test('persists and reloads custom category order', () async {
      SharedPreferences.setMockInitialValues({});
      final service = CategoryOrderService();
      await service.load();

      final customOrder = ['bill', 'bank', 'discount'];
      await service.saveOrder(customOrder);

      final reloadedService = CategoryOrderService();
      await reloadedService.load();

      final loaded = reloadedService.loadOrder();
      expect(loaded.take(3).toList(), ['bill', 'bank', 'discount']);
      expect(loaded.length, AppConstants.mockCategories.length);
    });

    test('normalizes duplicates, unknown IDs, and missing defaults', () async {
      SharedPreferences.setMockInitialValues({
        'category_order_v1': ['unknown_id', 'bill', 'bill', 'bank'],
      });
      final service = CategoryOrderService();

      await service.load();
      final loaded = service.loadOrder();

      expect(loaded.take(2).toList(), ['bill', 'bank']);
      expect(loaded.contains('unknown_id'), isFalse);
      expect(loaded.toSet().length, AppConstants.mockCategories.length);
    });

    test('applyOrder sorts categories and keeps unexpected items at the end',
        () {
      final service = CategoryOrderService(defaultOrder: ['a', 'b', 'c']);
      final categories = [
        const CategoryInfo(
          id: 'a',
          name: 'A',
          icon: Icons.star,
          color: Colors.red,
        ),
        const CategoryInfo(
          id: 'b',
          name: 'B',
          icon: Icons.star,
          color: Colors.blue,
        ),
        const CategoryInfo(
          id: 'extra',
          name: 'Extra',
          icon: Icons.star,
          color: Colors.green,
        ),
        const CategoryInfo(
          id: 'c',
          name: 'C',
          icon: Icons.star,
          color: Colors.orange,
        ),
      ];

      final ordered = service.applyOrder(categories, ['c', 'a', 'b']);

      expect(ordered.map((c) => c.id).toList(), ['c', 'a', 'b', 'extra']);
    });
  });

  group('CategoryGrid', () {
    testWidgets('renders all category cards with keys and supports reorder',
        (tester) async {
      int? movedFrom;
      int? movedTo;

      final categories = AppConstants.mockCategories.take(4).toList();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CategoryGrid(
              categories: categories,
              isEditingOrder: true,
              onReorder: (oldIndex, newIndex) {
                movedFrom = oldIndex;
                movedTo = newIndex;
              },
            ),
          ),
        ),
      );

      for (final category in categories) {
        expect(
          find.byWidgetPredicate(
            (w) => w is CategoryCard && w.key == ValueKey(category.id),
          ),
          findsOneWidget,
        );
      }

      final firstCard = find.text(categories[0].name);
      final secondCard = find.text(categories[1].name);

      final gesture = await tester.startGesture(tester.getCenter(firstCard));
      await tester.pump(const Duration(milliseconds: 600));
      await gesture.moveTo(tester.getCenter(secondCard));
      await tester.pump(const Duration(milliseconds: 100));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(movedFrom, 0);
      expect(movedTo, 1);
    });
  });
}
