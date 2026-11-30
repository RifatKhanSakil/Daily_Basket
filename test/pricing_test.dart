// Pricing: product % discount → occasional flat % discount → delivery fee.
// Mirrors recalc_order_totals() in supabase/schema.sql.

import 'package:daily_basket/common.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fixtures.dart';

void main() {
  group('deliveryFeeFor', () {
    test('no charge for an empty basket', () {
      expect(deliveryFeeFor(0), 0);
    });
    test('80 BDT at and below 1,999 BDT', () {
      expect(deliveryFeeFor(0.01), kDeliveryFee);
      expect(deliveryFeeFor(1999), 80);
    });
    test('free strictly above 1,999 BDT', () {
      expect(deliveryFeeFor(1999.01), 0);
      expect(deliveryFeeFor(2000), 0);
    });
  });

  group('PriceLine', () {
    test('applies the product discount and rounds to 2 decimals', () {
      const l = PriceLine(unitPrice: 99.99, discountPercent: 33, quantity: 3);
      expect(l.discountedUnit, 66.99); // 99.99 × 0.67 = 66.9933
      expect(l.gross, closeTo(299.97, 1e-9));
      expect(l.lineTotal, closeTo(200.97, 1e-9));
    });
    test('no discount keeps the unit price', () {
      const l = PriceLine(unitPrice: 45, discountPercent: 0, quantity: 2);
      expect(l.discountedUnit, 45);
      expect(l.lineTotal, 90);
    });
    test('priceLineFromItem reads an order_items row (numbers or strings)', () {
      final l = priceLineFromItem({
        'unit_price': '120.00',
        'discount_percent': '10',
        'quantity': 2,
      });
      expect(l.discountedUnit, 108);
      expect(l.lineTotal, 216);
    });
  });

  group('PriceBreakdown.compute', () {
    test('empty basket costs nothing', () {
      final b = PriceBreakdown.compute(const [], 10);
      expect(b.total, 0);
      expect(b.deliveryFee, 0);
    });

    test('product discounts, then flat discount, then delivery', () {
      final b = PriceBreakdown.compute(const [
        PriceLine(unitPrice: 420, discountPercent: 8, quantity: 2), // 386.40 ×2
        PriceLine(unitPrice: 95, discountPercent: 0, quantity: 3), // 285
      ], 5);
      expect(b.itemsTotal, 1125);
      expect(b.subtotal, 1057.8);
      expect(b.productDiscount, 67.2);
      expect(b.flatPercent, 5);
      expect(b.flatAmount, 52.89);
      expect(b.net, 1004.91);
      expect(b.deliveryFee, 80);
      expect(b.total, 1084.91);
    });

    test('free delivery is decided after the occasional discount', () {
      // 2,100 before the flat discount, 1,890 after → still pays delivery.
      final b = PriceBreakdown.compute(const [
        PriceLine(unitPrice: 2100, discountPercent: 0, quantity: 1),
      ], 10);
      expect(b.net, 1890);
      expect(b.deliveryFee, 80);
      expect(b.total, 1970);
    });

    test('delivery becomes free once the net goes over 1,999', () {
      final b = PriceBreakdown.compute(const [
        PriceLine(unitPrice: 2000, discountPercent: 0, quantity: 1),
      ], 0);
      expect(b.deliveryFee, 0);
      expect(b.total, 2000);
      expect(b.toFreeDelivery, 0);
    });

    test('toFreeDelivery says how much more is needed', () {
      final b = PriceBreakdown.compute(const [
        PriceLine(unitPrice: 1500, discountPercent: 0, quantity: 1),
      ], 0);
      expect(b.toFreeDelivery, 500); // 1,500 + 500 = 2,000 > 1,999
    });
  });

  group('PriceBreakdown.fromOrder', () {
    test('reads the totals stored on an order row', () {
      final o = order(
        items: [orderItem(unitPrice: 1000, discountPercent: 10, quantity: 2)],
        flatPercent: 5,
      );
      final b = PriceBreakdown.fromOrder(o);
      expect(b.itemsTotal, 2000);
      expect(b.subtotal, 1800);
      expect(b.flatAmount, 90);
      expect(b.deliveryFee, 80); // 1,710 net
      expect(b.total, 1790);
    });

    test('matches compute() for the same items (bill-update preview)', () {
      final items = [
        orderItem(unitPrice: 120, discountPercent: 10, quantity: 3),
        orderItem(unitPrice: 890, discountPercent: 5, quantity: 2),
      ];
      final stored = PriceBreakdown.fromOrder(
        order(items: items, flatPercent: 10),
      );
      final live = PriceBreakdown.compute(items.map(priceLineFromItem), 10);
      expect(stored.total, live.total);
      expect(stored.deliveryFee, live.deliveryFee);
    });
  });

  group('occasional discount replaces product discounts', () {
    test('product discount applies only when no occasion is live', () {
      expect(effectiveProductDiscount(5, 0), 5);
      expect(effectiveProductDiscount('12.5', 0), 12.5);
      expect(effectiveProductDiscount(5, 10), 0);
      expect(effectiveProductDiscount(null, 10), 0);
    });

    test('occasion % is taken off the regular price, not a discounted one', () {
      // Soybean oil 850 BDT with a 5% product discount, Eid 10% off.
      const occasion = 10.0;
      final line = PriceLine(
        unitPrice: 850,
        discountPercent: effectiveProductDiscount(5, occasion),
        quantity: 2,
      );
      final b = PriceBreakdown.compute([line], occasion);
      expect(b.productDiscount, 0);
      expect(b.subtotal, 1700);
      expect(b.flatAmount, 170); // 10% of 1,700 — not of 1,615
      expect(b.total, 1530 + 80);
    });
  });
}
