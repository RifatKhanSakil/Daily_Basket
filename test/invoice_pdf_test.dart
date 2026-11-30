// The branded PDF invoice is generated without errors (this also guards the
// image/archive dependency pin in pubspec.yaml).

import 'dart:convert';

import 'package:daily_basket/invoice_pdf.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fixtures.dart';

bool isPdf(List<int> bytes) =>
    bytes.length > 1000 && ascii.decode(bytes.sublist(0, 5)) == '%PDF-';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('builds a PDF for a confirmed order with discounts', () async {
    final items = [
      orderItem(
        name: 'Miniket Rice (5 kg)',
        unitPrice: 420,
        discountPercent: 8,
      ),
      orderItem(name: 'Fresh Milk (1 L)', unitPrice: 95, quantity: 3),
      orderItem(
        name: 'Farm Eggs (12 pcs)',
        unitPrice: 165,
        addedAfterConfirmation: true,
      ),
    ];
    final bytes = await buildInvoicePdf(
      order(items: items, flatPercent: 5, paymentMethod: 'bkash'),
      items,
    );
    expect(isPdf(bytes), isTrue);
  });

  test('builds a PDF with free delivery and no invoice number', () async {
    final items = [
      orderItem(name: 'Soybean Oil (5 L)', unitPrice: 890, quantity: 3),
    ];
    final o = order(items: items, invoiceNo: null, status: 'delivered');
    expect(o['delivery_fee'], 0);
    expect(isPdf(await buildInvoicePdf(o, items)), isTrue);
  });

  test('builds a PDF for an order without items', () async {
    expect(isPdf(await buildInvoicePdf(order(), const [])), isTrue);
  });

  test('builds a PDF for a cancelled, refunded bKash order', () async {
    final items = [orderItem(name: 'Miniket Rice (5 kg)', unitPrice: 850)];
    final o = {
      ...order(items: items, paymentMethod: 'bkash', status: 'cancelled'),
      'paid_amount': 887.5,
      'refund_status': 'refunded',
      'confirmed_at': '2026-11-30T14:09:00Z',
    };
    expect(isPdf(await buildInvoicePdf(o, items)), isTrue);
  });
}
