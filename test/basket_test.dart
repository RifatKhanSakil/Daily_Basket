// Basket → checkout: RPC payload, price lines and live-stock problems,
// including weight products bought in packs.

import 'package:daily_basket/customer/cart_screen.dart';
import 'package:daily_basket/customer/store_controller.dart';
import 'package:daily_basket/customer_storefront.dart' show cart;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fixtures.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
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
      weightProduct(id: 'w1', pricePerKg: 100, stockGrams: 2000),
    ];
  });

  tearDown(() {
    cart.clear();
    store.products = const [];
  });

  test('payload: pieces as quantity, weight lines with pack_grams', () {
    cart.set('p1', 2);
    cart.set('w1@250', 3);
    expect(basketPayload(), [
      {'product_id': 'p1', 'quantity': 2},
      {'product_id': 'w1', 'quantity': 3, 'pack_grams': 250},
    ]);
  });

  test('lines price packs and skip products that disappeared', () {
    cart.set('p1', 2); // 90
    cart.set('p2', 2); // 108 × 2 = 216
    cart.set('w1@500', 2); // 50 × 2 = 100
    cart.set('gone', 1);
    final lines = basketLines();
    expect(lines.length, 3);
    expect(lines.fold<double>(0, (a, l) => a + l.lineTotal), 406);
  });

  group('basketIssue', () {
    test('no issue when stock covers the basket', () {
      cart.set('p1', 10);
      expect(basketIssue('p1', 10), isNull);
    });
    test('pieces above the stock left', () {
      cart.set('p2', 4);
      expect(basketIssue('p2', 4), 'Only 3 pcs left — reduce the quantity');
    });
    test('all packs of a product share its stock', () {
      cart.set('w1@1000', 1);
      cart.set('w1@500', 2);
      expect(basketIssue('w1@1000', 1), isNull); // exactly 2 kg
      cart.set('w1@250', 1);
      expect(basketIssue('w1@250', 1), 'Only 2 kg left — reduce the quantity');
    });
    test('pack size no longer offered', () {
      cart.set('w1@2000', 1);
      expect(basketIssue('w1@2000', 1), contains('Pack size changed'));
      cart.set('w1', 1); // weight product without a pack
      expect(basketIssue('w1', 1), contains('Pack size changed'));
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
