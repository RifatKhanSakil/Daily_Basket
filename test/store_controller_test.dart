// StoreController's catalogue lookups and profile helpers.
// (No network: data is assigned directly instead of calling load().)

import 'package:daily_basket/customer/store_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fixtures.dart';

void main() {
  late StoreController s;

  setUp(() {
    s = StoreController()
      ..categories = [
        category(id: 'c1', name: 'Vegetables'),
        category(id: 'c2', name: 'Rice, Dal & Oil'),
      ]
      ..products = [
        product(id: 'p1', name: 'Potato', categoryId: 'c1'),
        product(id: 'p2', name: 'Miniket Rice', categoryId: 'c2'),
      ];
  });

  test('starts in a loading state with no promotion', () {
    final fresh = StoreController();
    expect(fresh.loading, isTrue);
    expect(fresh.error, isNull);
    expect(fresh.flatPct, 0);
    expect(fresh.promo, isNull);
    expect(fresh.activeOrders, 0);
    expect(fresh.products, isEmpty);
  });

  test('productById finds products and returns null otherwise', () {
    expect(s.productById('p2')?['name'], 'Miniket Rice');
    expect(s.productById('nope'), isNull);
  });

  test('categoryById finds categories and handles null', () {
    expect(s.categoryById('c1')?['name'], 'Vegetables');
    expect(s.categoryById(null), isNull);
    expect(s.categoryById('nope'), isNull);
  });

  test('categoryMatching is a case-insensitive substring search', () {
    expect(s.categoryMatching('veg')?['id'], 'c1');
    expect(s.categoryMatching('RICE')?['id'], 'c2');
    expect(s.categoryMatching('fish'), isNull);
  });

  group('firstName', () {
    test('is the first word of the profile name', () {
      s.profile = {'full_name': '  Rifat Khan Sakil '};
      expect(s.firstName, 'Rifat');
    });
    test('is null for guests or an empty name', () {
      s.profile = null;
      expect(s.firstName, isNull);
      s.profile = {'full_name': '   '};
      expect(s.firstName, isNull);
      s.profile = {'full_name': null};
      expect(s.firstName, isNull);
    });
  });

  test('notifies listeners', () {
    var n = 0;
    s.addListener(() => n++);
    s.notifyListeners();
    expect(n, 1);
  });
}
