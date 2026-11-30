// Products sold per piece or by weight (price per kg, stock in grams,
// pack sizes), and basket keys per pack size.

import 'package:daily_basket/customer_storefront.dart'
    show lineFor, productAvailable;
import 'package:daily_basket/units.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fixtures.dart';

void main() {
  group('packLabel', () {
    test('grams below 1 kg', () {
      expect(packLabel(100), '100 gm');
      expect(packLabel(250), '250 gm');
      expect(packLabel(500), '500 gm');
    });
    test('kilograms', () {
      expect(packLabel(1000), '1 kg');
      expect(packLabel(1500), '1.5 kg');
      expect(packLabel(5000), '5 kg');
      expect(packLabel(12500), '12.5 kg');
      expect(packLabel(1250), '1.25 kg');
    });
  });

  group('pack sizes', () {
    test('sorted and de-duplicated', () {
      final p = weightProduct(packs: [1000, 250, 100, 250]);
      expect(packSizesOf(p), [100, 250, 1000]);
    });
    test('weight product without packs falls back to 1 kg', () {
      expect(packSizesOf(weightProduct(packs: [])), [1000]);
    });
    test('piece products have none', () {
      expect(packSizesOf(product()), isEmpty);
    });
    test('default pack is 1 kg when offered, else the largest', () {
      expect(defaultPackOf(weightProduct()), 1000);
      expect(defaultPackOf(weightProduct(packs: [100, 250])), 250);
    });
  });

  group('prices', () {
    test('a pack costs its share of the per-kg price', () {
      final p = weightProduct(pricePerKg: 100);
      expect(unitPriceFor(p, packGrams: 250), 25);
      expect(unitPriceFor(p, packGrams: 1000), 100);
      expect(unitPriceFor(p), 100); // default pack
    });
    test('piece products cost their price', () {
      expect(unitPriceFor(product(price: 45)), 45);
    });
    test('discount applies to the pack price', () {
      final p = weightProduct(pricePerKg: 120, discountPercent: 10);
      final line = lineFor(p, 5, packGrams: 500);
      expect(line.unitPrice, 60);
      expect(line.discountedUnit, 54);
      expect(line.lineTotal, 270); // 5 × 500 gm = 2.5 kg
    });
    test('unit labels', () {
      expect(priceUnitLabel(weightProduct()), 'per kg');
      expect(priceUnitLabel(product()), 'per piece');
      expect(priceUnitLabel({...product(), 'unit_label': '12 pcs'}), '12 pcs');
    });
  });

  group('stock', () {
    test('labels in kg or pieces', () {
      expect(stockLabel(weightProduct(stockGrams: 12500)), '12.5 kg');
      expect(stockLabel(product(stock: 40)), '40 pcs');
    });
    test('needed amount: grams for packs, pieces otherwise', () {
      expect(stockNeeded(5, 1000), 5000);
      expect(stockNeeded(3, 250), 750);
      expect(stockNeeded(4, null), 4);
    });
    test('available only if the smallest pack is in stock', () {
      expect(productAvailable(weightProduct(stockGrams: 100)), isTrue);
      expect(productAvailable(weightProduct(stockGrams: 99)), isFalse);
      expect(
        productAvailable(weightProduct(stockGrams: 400, packs: [500])),
        isFalse,
      );
      expect(productAvailable(product(stock: 1)), isTrue);
    });
  });

  group('basket keys', () {
    test('round trip', () {
      expect(cartKey('p1', null), 'p1');
      expect(cartKey('p1', 250), 'p1@250');
      expect(parseCartKey('p1@250'), ('p1', 250));
      expect(parseCartKey('p1'), ('p1', null));
    });
    test('uuids are not confused with pack sizes', () {
      const id = '0a1b2c3d-1111-2222-3333-444455556666';
      expect(parseCartKey(cartKey(id, 500)), (id, 500));
      expect(parseCartKey(id), (id, null));
    });
    test('usage adds up every pack size of a product', () {
      final items = {'w1@1000': 2, 'w1@250': 3, 'p1': 4, 'w2@500': 1};
      expect(basketUsage(items, 'w1'), 2750); // 2 kg + 750 gm
      expect(basketUsage(items, 'p1'), 4);
      expect(basketUsage(items, 'none'), 0);
    });
  });
}
