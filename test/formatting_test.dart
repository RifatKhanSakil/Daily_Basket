// Formatting and conversion helpers in lib/common.dart.

import 'package:daily_basket/common.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('bdt (staff screens & invoices)', () {
    test('groups thousands and keeps 2 decimals', () {
      expect(bdt(1234.5), '1,234.50 BDT');
      expect(bdt(1000000), '1,000,000.00 BDT');
      expect(bdt(0), '0.00 BDT');
      expect(bdt(80), '80.00 BDT');
    });
    test('handles negatives and the no-unit form', () {
      expect(bdt(-52.89), '-52.89 BDT');
      expect(bdt(1999, withUnit: false), '1,999.00');
    });
  });

  group('taka (customer screens)', () {
    test('whole amounts have no decimals', () {
      expect(taka(120), '৳120');
      expect(taka(1999), '৳1,999');
      expect(taka(1000000), '৳1,000,000');
    });
    test('fractions keep 2 decimals', () {
      expect(taka(1234.5), '৳1,234.50');
      expect(taka(66.99), '৳66.99');
    });
    test('negative amounts', () {
      expect(taka(-80), '-৳80');
    });
  });

  test('pct drops unnecessary decimals', () {
    expect(pct(10), '10');
    expect(pct(12.5), '12.5');
    expect(pct(12.25), '12.25');
    expect(pct(0), '0');
  });

  group('dates', () {
    test('two pads to 2 digits', () {
      expect(two(3), '03');
      expect(two(12), '12');
    });
    test('fmtDate is yyyy-mm-dd', () {
      expect(fmtDate(DateTime(2026, 1, 5)), '2026-01-05');
    });
    test('fmtDateTime uses a 12-hour clock', () {
      expect(fmtDateTime(DateTime(2026, 11, 27, 0, 5)), '2026-11-27  12:05 AM');
      expect(
        fmtDateTime(DateTime(2026, 11, 27, 12, 0)),
        '2026-11-27  12:00 PM',
      );
      expect(fmtDateTime(DateTime(2026, 11, 27, 13, 7)), '2026-11-27  1:07 PM');
    });
  });

  group('invoiceNumber', () {
    test('pads the database invoice number', () {
      expect(invoiceNumber({'invoice_no': 42, 'id': 'x'}), 'INV-000042');
    });
    test('falls back to the order id', () {
      expect(
        invoiceNumber({'id': '0a1b2c3d-1111-2222-3333-444455556666'}),
        'INV-0A1B2C3D',
      );
    });
  });

  group('conversions', () {
    test('asDouble accepts numbers, numeric strings and junk', () {
      expect(asDouble(5), 5.0);
      expect(asDouble('12.5'), 12.5);
      expect(asDouble('abc'), 0.0);
      expect(asDouble(null), 0.0);
    });
    test('asInt accepts numbers, numeric strings and junk', () {
      expect(asInt(7.9), 7);
      expect(asInt('42'), 42);
      expect(asInt('x'), 0);
      expect(asInt(null), 0);
    });
    test('asDate parses ISO strings to local time', () {
      final d = asDate('2026-11-27T09:30:00Z');
      expect(d, isNotNull);
      expect(d!.isUtc, isFalse);
      expect(d.toUtc(), DateTime.utc(2026, 11, 27, 9, 30));
      expect(asDate(null), isNull);
      expect(asDate('not a date'), isNull);
    });
    test('round2 rounds to 2 decimals', () {
      expect(round2(66.9933), 66.99);
      expect(round2(1.235), 1.24);
      expect(round2(52.889), 52.89);
    });
  });
}
