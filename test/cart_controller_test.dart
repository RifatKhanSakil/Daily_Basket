// Basket state and the stock-checked +/− used by every customer screen.

import 'package:daily_basket/customer_storefront.dart';
import 'package:daily_basket/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fixtures.dart';

void main() {
  // In-memory SharedPreferences so the global (saved) basket works in tests.
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('CartController', () {
    late CartController c;
    late int notifications;

    setUp(() {
      c = CartController();
      notifications = 0;
      c.addListener(() => notifications++);
    });

    test('starts empty', () {
      expect(c.isEmpty, isTrue);
      expect(c.count, 0);
      expect(c.qtyOf('p1'), 0);
      expect(c.appendTarget, isNull);
    });

    test('set adds, updates and counts items', () {
      c.set('p1', 2);
      c.set('p2', 3);
      c.set('p1', 5);
      expect(c.qtyOf('p1'), 5);
      expect(c.count, 8);
      expect(c.items, {'p1': 5, 'p2': 3});
      expect(notifications, 3);
    });

    test('setting zero or less removes the item', () {
      c.set('p1', 2);
      c.set('p1', 0);
      expect(c.isEmpty, isTrue);
      c.set('p2', 1);
      c.set('p2', -1);
      expect(c.items, isEmpty);
    });

    test('items cannot be modified from outside', () {
      c.set('p1', 1);
      expect(() => c.items['p1'] = 99, throwsUnsupportedError);
    });

    test('clear empties the basket and leaves add-to-order mode', () {
      c.set('p1', 2);
      c.setAppendTarget({'id': 'o1'});
      c.clear();
      expect(c.isEmpty, isTrue);
      expect(c.appendTarget, isNull);
    });

    test('setAppendTarget keeps the items', () {
      c.set('p1', 2);
      c.setAppendTarget({'id': 'o1'});
      expect(c.appendTarget, {'id': 'o1'});
      c.setAppendTarget(null);
      expect(c.qtyOf('p1'), 2);
    });
  });

  group('productAvailable', () {
    test('needs stock and the available flag', () {
      expect(productAvailable(product(stock: 5)), isTrue);
      expect(productAvailable(product(stock: 0)), isFalse);
      expect(productAvailable(product(stock: 5, available: false)), isFalse);
    });
    test('treats a missing flag as available', () {
      expect(productAvailable({'stock_quantity': 3}), isTrue);
    });
  });

  test('lineFor uses the product price and discount', () {
    final l = lineFor(product(price: 120, discountPercent: 10), 3);
    expect(l.discountedUnit, 108);
    expect(l.lineTotal, 324);
  });

  group('changeCartQty', () {
    late BuildContext ctx;

    Future<void> pumpHost(WidgetTester t) => t.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Builder(
            builder: (c) {
              ctx = c;
              return const SizedBox();
            },
          ),
        ),
      ),
    );

    setUp(cart.clear);
    tearDown(cart.clear);

    testWidgets('adds and removes one at a time', (t) async {
      await pumpHost(t);
      final p = product(stock: 5);
      changeCartQty(ctx, p, 1);
      changeCartQty(ctx, p, 1);
      expect(cart.qtyOf('p1'), 2);
      changeCartQty(ctx, p, -1);
      changeCartQty(ctx, p, -1);
      expect(cart.qtyOf('p1'), 0);
      expect(cart.isEmpty, isTrue);
    });

    testWidgets('never goes above the stock left', (t) async {
      await pumpHost(t);
      final p = product(stock: 2);
      for (var i = 0; i < 4; i++) {
        changeCartQty(ctx, p, 1);
      }
      await t.pump();
      expect(cart.qtyOf('p1'), 2);
      expect(find.text('Only 2 pcs in stock for Potato'), findsOneWidget);
    });

    testWidgets('weight products add packs of the chosen size', (t) async {
      await pumpHost(t);
      final p = weightProduct(stockGrams: 5000);
      for (var i = 0; i < 5; i++) {
        changeCartQty(ctx, p, 1, packGrams: 1000); // 1 kg × 5 = 5 kg
      }
      expect(cart.qtyOf('w1@1000'), 5);
      changeCartQty(ctx, p, -1, packGrams: 1000);
      changeCartQty(ctx, p, 1, packGrams: 250);
      expect(cart.items, {'w1@1000': 4, 'w1@250': 1});
    });

    testWidgets('all pack sizes share the stock in grams', (t) async {
      await pumpHost(t);
      final p = weightProduct(stockGrams: 1200);
      changeCartQty(ctx, p, 1, packGrams: 1000);
      changeCartQty(ctx, p, 1, packGrams: 250); // would need 1.25 kg
      await t.pump();
      expect(cart.items, {'w1@1000': 1});
      expect(
        find.text('Only 1.2 kg in stock for Kacha Morich'),
        findsOneWidget,
      );
      changeCartQty(ctx, p, 1, packGrams: 100);
      changeCartQty(ctx, p, 1, packGrams: 100);
      expect(cart.qtyOf('w1@100'), 2); // exactly 1.2 kg
    });

    testWidgets('weight products default to the 1 kg pack', (t) async {
      await pumpHost(t);
      changeCartQty(ctx, weightProduct(), 1);
      expect(cart.items, {'w1@1000': 1});
    });

    testWidgets('refuses out-of-stock products', (t) async {
      await pumpHost(t);
      changeCartQty(ctx, product(stock: 0), 1);
      changeCartQty(ctx, product(id: 'p2', name: 'Mango', available: false), 1);
      await t.pump();
      expect(cart.isEmpty, isTrue);
      expect(find.text('Mango is out of stock'), findsOneWidget);
    });
  });

  group('saved basket (survives closing the app)', () {
    const key = 'test.cart';

    test('changes are saved and restored', () async {
      final a = CartController(storageKey: key)
        ..set('p1', 2)
        ..set('p2', 1);
      await pumpEventQueue();

      final b = CartController(storageKey: key);
      await b.restore();
      expect(b.items, {'p1': 2, 'p2': 1});
      expect(a.items, b.items);
    });

    test('add-to-order mode is not restored', () async {
      CartController(storageKey: key)
        ..set('p1', 1)
        ..setAppendTarget({'id': 'o1'});
      await pumpEventQueue();
      final b = CartController(storageKey: key);
      await b.restore();
      expect(b.appendTarget, isNull);
      expect(b.qtyOf('p1'), 1);
    });

    test('clearing removes the saved basket', () async {
      CartController(storageKey: key)
        ..set('p1', 2)
        ..clear();
      await pumpEventQueue();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(key), isNull);
    });

    test('ignores corrupt or invalid saved data', () async {
      SharedPreferences.setMockInitialValues({key: 'not json'});
      final c = CartController(storageKey: key);
      await c.restore();
      expect(c.isEmpty, isTrue);

      SharedPreferences.setMockInitialValues({
        key: '{"p1": 2, "p2": 0, "p3": "x", "p4": -1}',
      });
      await c.restore();
      expect(c.items, {'p1': 2});
    });

    test('a basket without a storage key is never saved', () async {
      CartController().set('p1', 3);
      await pumpEventQueue();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), isEmpty);
    });
  });
}
