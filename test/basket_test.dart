// Basket → checkout: RPC payload, price lines and live-stock problems.

import 'package:daily_basket/customer/cart_screen.dart';
import 'package:daily_basket/customer/store_controller.dart';
import 'package:daily_basket/customer_storefront.dart' show cart;
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fixtures.dart';

void main() {
  setUp(() {
    cart.clear();
    store.products = [
      product(id: 'p1', name: 'Potato', price: 45, stock: 10),
      product(
        id: 'p2',
        name: 'Banana',
        price: 120,
        discountPercent: 10,
        stock: 3,
      ),
      product(id: 'p3', name: 'Mango', stock: 5, available: false),
      product(id: 'p4', name: 'Eggs', stock: 0),
    ];
  });

  tearDown(() {
    cart.clear();
    store.products = const [];
  });

  test('basketPayload is the place_order / add_items_to_order shape', () {
    cart.set('p1', 2);
    cart.set('p2', 1);
    expect(basketPayload(), [
      {'product_id': 'p1', 'quantity': 2},
      {'product_id': 'p2', 'quantity': 1},
    ]);
  });

  test('basketLines prices items and skips products that disappeared', () {
    cart.set('p1', 2); // 90
    cart.set('p2', 2); // 108 × 2 = 216
    cart.set('gone', 1);
    final lines = basketLines();
    expect(lines.length, 2);
    expect(lines.fold<double>(0, (a, l) => a + l.lineTotal), 306);
  });

  group('basketIssue', () {
    test('no issue when stock covers the quantity', () {
      expect(basketIssue('p1', 10), isNull);
      expect(basketIssue('p2', 3), isNull);
    });
    test('quantity above the stock left', () {
      expect(basketIssue('p2', 4), 'Only 3 left — reduce the quantity');
    });
    test('product marked out of stock or sold out', () {
      expect(basketIssue('p3', 1), 'Out of stock — please remove it');
      expect(basketIssue('p4', 1), 'Out of stock — please remove it');
    });
    test('product no longer in the catalogue', () {
      expect(basketIssue('gone', 1), 'No longer available — please remove it');
    });
  });
}
