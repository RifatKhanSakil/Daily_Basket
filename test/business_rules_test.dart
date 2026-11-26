import 'package:daily_basket/common.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Delivery fee rule', () {
    test('80 BDT up to and including 1,999 BDT', () {
      expect(deliveryFeeFor(100), 80);
      expect(deliveryFeeFor(1999), 80);
    });
    test('free above 1,999 BDT', () {
      expect(deliveryFeeFor(1999.01), 0);
      expect(deliveryFeeFor(5000), 0);
    });
  });

  test('price breakdown applies product then flat discount', () {
    final b = PriceBreakdown.compute(const [
      PriceLine(unitPrice: 100, discountPercent: 10, quantity: 3), // 270
      PriceLine(unitPrice: 50, discountPercent: 0, quantity: 2), // 100
    ], 10);
    expect(b.itemsTotal, 400);
    expect(b.productDiscount, 30);
    expect(b.subtotal, 370);
    expect(b.flatAmount, 37);
    expect(b.deliveryFee, 80);
    expect(b.total, 413);
  });

  test('free delivery decided after discounts', () {
    final b = PriceBreakdown.compute(const [
      PriceLine(unitPrice: 2100, discountPercent: 0, quantity: 1),
    ], 10); // 2100 - 210 = 1890 → fee applies
    expect(b.deliveryFee, 80);
    expect(b.total, 1970);
  });

  test('phone validation: digits only, max 11', () {
    expect(validatePhone('01712345678'), isNull);
    expect(validatePhone('017123456789'), isNotNull);
    expect(validatePhone('0171-234'), isNotNull);
    expect(validatePhone(''), isNotNull);
  });

  test('order lifecycle helpers', () {
    expect(customerCanCancel('pending'), isTrue);
    expect(customerCanCancel('confirmed'), isFalse);
    expect(customerCanAddItems('confirmed'), isTrue);
    expect(customerCanAddItems('packed'), isFalse);
    expect(invoiceAvailable('pending'), isFalse);
    expect(invoiceAvailable('confirmed'), isTrue);
    expect(nextStaffStatus('confirmed'), 'packed');
  });

  test('greeting follows the time-of-day schedule', () {
    String at(int h, int m) => greetingFor(DateTime(2026, 1, 1, h, m));
    expect(at(5, 29), 'Good night');
    expect(at(5, 30), 'Good morning');
    expect(at(11, 59), 'Good morning');
    expect(at(12, 0), 'Good noon');
    expect(at(14, 59), 'Good noon');
    expect(at(15, 0), 'Good afternoon');
    expect(at(17, 30), 'Good afternoon');
    expect(at(17, 31), 'Good evening');
    expect(at(19, 30), 'Good evening');
    expect(at(19, 31), 'Good night');
    expect(at(0, 0), 'Good night');
  });
}
