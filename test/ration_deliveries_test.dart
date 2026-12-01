// Skipping days and the delivery list.

import 'package:daily_basket/ration.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('skip cut-off (8 pm Bangladesh time, the day before)', () {
    test('before 8 pm the earliest skip day is tomorrow', () {
      // 13:00 UTC = 19:00 in Dhaka on 5 Dec.
      expect(
        rationEarliestSkip(now: DateTime.utc(2026, 12, 5, 13)),
        DateTime(2026, 12, 6),
      );
    });

    test('from 8 pm it is the day after tomorrow', () {
      // 14:30 UTC = 20:30 in Dhaka on 5 Dec.
      expect(
        rationEarliestSkip(now: DateTime.utc(2026, 12, 5, 14, 30)),
        DateTime(2026, 12, 7),
      );
    });

    test('Dhaka is already tomorrow late in the UTC evening', () {
      // 19:00 UTC on 5 Dec = 01:00 on 6 Dec in Dhaka → earliest is 7 Dec.
      expect(
        rationEarliestSkip(now: DateTime.utc(2026, 12, 5, 19)),
        DateTime(2026, 12, 7),
      );
    });

    test('month ends roll over', () {
      expect(
        rationEarliestSkip(now: DateTime.utc(2026, 12, 31, 5)),
        DateTime(2027, 1, 1),
      );
    });

    test('dates are sent to the server as yyyy-mm-dd', () {
      expect(rationIsoDate(DateTime(2026, 12, 5)), '2026-12-05');
      expect(rationIsoDate(DateTime(2027, 1, 1)), '2027-01-01');
    });
  });

  group('delivery list', () {
    final milk = {
      'kind': 'fixed',
      'key': 'milk',
      'item': 'Milk',
      'qty': 1,
      'unit': 'L',
    };
    final eggs = {
      'kind': 'fixed',
      'key': 'eggs',
      'item': 'Eggs',
      'qty': 6,
      'unit': 'pc',
    };
    Map<String, dynamic> tomato(int grams) => {
      'kind': 'pick',
      'key': 'vegetables',
      'item': 'Regular vegetables',
      'product_id': 't',
      'product': 'Tomato',
      'qty': grams,
      'unit_type': 'weight',
    };

    test('lines read naturally', () {
      expect(rationDueLineText(milk), 'Milk: 1 L');
      expect(rationDueLineText(eggs), 'Eggs: 6 pcs');
      expect(rationDueLineText(tomato(500)), 'Tomato: 500 g');
      expect(
        rationDueLineText({
          'kind': 'pick_missing',
          'item': 'Regular vegetables',
          'budget': 250,
        }),
        'Regular vegetables: no products chosen yet (budget ৳250)',
      );
    });

    test('packing totals add up across customers, skipped ones left out', () {
      final rows = [
        {
          'lines': [milk, eggs, tomato(500)],
        },
        {
          'lines': [milk, tomato(1000)],
        },
        {'skipped': true, 'lines': []},
        {
          'skipped': true,
          'lines': [milk],
        }, // ignored
      ];
      final totals = rationPackingTotals(rows);
      expect(totals, [
        ('Milk', '2 L'),
        ('Eggs', '6 pcs'),
        ('Tomato', '1.5 kg'),
      ]);
    });

    test('an empty day has nothing to pack', () {
      expect(rationPackingTotals(const []), isEmpty);
    });
  });
}
