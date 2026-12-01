// Budget items: what picked products cost, how they read, delivery wording.

import 'package:daily_basket/ration.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final tomato = {'name': 'Tomato', 'price': 120, 'unit_type': 'weight'};
  final cabbage = {'name': 'Cabbage', 'price': 40, 'unit_type': 'piece'};

  group('picked products', () {
    test('weight products are priced per kg and chosen in grams', () {
      expect(rationPickCost(tomato, 500), 60);
      expect(rationPickCost(tomato, 1500), 180);
      expect(rationPickCost(tomato, 250), 30);
    });

    test('piece products are priced each', () {
      expect(rationPickCost(cabbage, 3), 120);
    });

    test('one tap adds 250 g or one piece', () {
      expect(rationPickStep(tomato), 250);
      expect(rationPickStep(cabbage), 1);
    });

    test('quantities read naturally', () {
      expect(rationPickLabel(tomato, 250), '250 g');
      expect(rationPickLabel(tomato, 1000), '1 kg');
      expect(rationPickLabel(tomato, 1500), '1.5 kg');
      expect(rationPickLabel(cabbage, 1), '1 pc');
      expect(rationPickLabel(cabbage, 3), '3 pcs');
      expect(rationPriceLabel(tomato), '৳120 per kg');
      expect(rationPriceLabel(cabbage), '৳40 each');
    });

    test('a daily vegetable budget is spent on a mix of products', () {
      // ৳250 a day: 1 kg tomato (120) + 2 cabbages (80) + 250 g tomato… = 230
      final spent =
          rationPickCost(tomato, 1000) + rationPickCost(cabbage, 2) + 30;
      expect(spent, 230);
      expect(spent <= 250, isTrue);
    });
  });

  group('delivery wording', () {
    test('daily, weekly and monthly items', () {
      expect(
        rationDeliveryText('day', '2026-12-05'),
        'Delivered every morning',
      );
      // 5 Dec 2026 is a Saturday.
      expect(
        rationDeliveryText('week', '2026-12-05'),
        'Delivered every Saturday',
      );
      expect(rationDeliveryText('week', null), 'Delivered once a week');
      expect(
        rationDeliveryText('month', '2026-12-05'),
        'Delivered at the start of your month',
      );
    });
  });

  group('application steps', () {
    test('every step has a customer-friendly name', () {
      expect(rationStatusLabel('pending_review'), 'Application sent');
      expect(rationStatusLabel('awaiting_payment'), 'Confirmed: pay now');
      expect(
        rationStatusLabel('pending_approval'),
        'Paid: waiting for approval',
      );
    });

    test('vegetables are a daily budget', () {
      final veg = {
        'key': 'vegetables',
        'period': 'day',
        'unit': 'BDT',
        'unit_price': 1,
      };
      expect(rationChoiceLabel(veg, 250), '৳250 per day');
      expect(rationLineTotal(veg, 250), 7500); // 30 days
    });
  });
}
