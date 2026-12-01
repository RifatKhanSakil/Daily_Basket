// Eggs, the flat subscriber discount and its maths.

import 'package:daily_basket/ration.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Farm Eggs (12 pcs) ৳165 → ৳13.75 per egg, as the server computes it.
  final eggs = {
    'key': 'eggs',
    'period': 'day',
    'unit': 'pc',
    'unit_price': 165 / 12,
    'options': [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12],
  };

  test('eggs read as pieces', () {
    expect(rationQtyLabel('pc', 1), '1 pc');
    expect(rationQtyLabel('pc', 6), '6 pcs');
    expect(rationChoiceLabel(eggs, 12), '12 pcs per day');
  });

  test('eggs are charged for 30 days at the product price per piece', () {
    expect(rationLineTotal(eggs, 2), closeTo(2 * 13.75 * 30, 0.001));
    expect(rationLineTotal(eggs, 12), closeTo(4950, 0.001)); // 30 dozen
  });

  test('the flat subscriber discount comes off the whole subtotal', () {
    expect(rationDiscountAmount(3000, 10), 300);
    expect(rationNetTotal(3000, 10), 2700);
    expect(rationNetTotal(3000, 0), 3000);
    expect(rationNetTotal(1234.5, 2.5), 1203.64);
  });

  test('discount labels', () {
    expect(rationPercentLabel(10), '10%');
    expect(rationPercentLabel(2.5), '2.5%');
    expect(rationNumberText(10.0), '10');
  });
}
