// The budget picker only offers products of the item's own category.

import 'package:daily_basket/customer/ration_pick_screen.dart';
import 'package:daily_basket/customer/store_controller.dart';
import 'package:daily_basket/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fixtures.dart';

void main() {
  setUp(() {
    store
      ..categories = [
        {'id': 'food', 'name': 'Food'},
        {'id': 'meat', 'name': 'Meat', 'parent_id': 'food'},
        {'id': 'fish', 'name': 'Fish', 'parent_id': 'food'},
        {'id': 'home', 'name': 'Home Cleaning'},
      ]
      ..products = [
        weightProduct(id: 'beef', name: 'Beef (Bone-in)', pricePerKg: 780)
          ..['category_id'] = 'meat',
        weightProduct(id: 'rui', name: 'Rui Fish', pricePerKg: 420)
          ..['category_id'] = 'fish',
        product(
          id: 'air',
          name: 'Air Freshener',
          price: 380,
          categoryId: 'home',
        ),
      ];
  });

  tearDown(() {
    store
      ..categories = const []
      ..products = const [];
  });

  Future<void> open(WidgetTester t, Object? categoryId, String name) =>
      t.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: RationPickScreen(
            rationId: 'r1',
            line: {
              'key': name.toLowerCase(),
              'name': name,
              'qty': 500,
              'period': 'week',
            },
            categoryId: categoryId,
          ),
        ),
      );

  testWidgets('the Fish budget offers fish only', (t) async {
    await open(t, 'fish', 'Fish');
    expect(find.text('Rui Fish'), findsOneWidget);
    expect(find.text('Beef (Bone-in)'), findsNothing);
    expect(find.text('Air Freshener'), findsNothing);
  });

  testWidgets('the Meat budget offers meat only', (t) async {
    await open(t, 'meat', 'Meat');
    expect(find.text('Beef (Bone-in)'), findsOneWidget);
    expect(find.text('Rui Fish'), findsNothing);
    expect(find.text('Air Freshener'), findsNothing);
  });

  testWidgets('a parent category offers its sub-categories too', (t) async {
    await open(t, 'food', 'Food');
    expect(find.text('Beef (Bone-in)'), findsOneWidget);
    expect(find.text('Rui Fish'), findsOneWidget);
    expect(find.text('Air Freshener'), findsNothing);
  });

  testWidgets('with no category set it offers nothing, not the whole shop', (
    t,
  ) async {
    await open(t, null, 'Fish');
    expect(find.text('Rui Fish'), findsNothing);
    expect(find.text('Beef (Bone-in)'), findsNothing);
    expect(find.text('Air Freshener'), findsNothing);
    expect(find.textContaining('have not been set up'), findsOneWidget);
  });
}
