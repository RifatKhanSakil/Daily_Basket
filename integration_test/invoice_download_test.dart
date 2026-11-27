// On-device check (Android): a real invoice PDF is generated and saved into
// the phone's Downloads folder through the native MediaStore code.
//
// Run on a running emulator/phone:
//   flutter test integration_test/invoice_download_test.dart -d emulator-5554

import 'package:daily_basket/invoice_pdf.dart';
import 'package:daily_basket/invoice_saver.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('invoice PDF is saved to Downloads on Android', (tester) async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      markTestSkipped('Android-only');
      return;
    }
    final items = [
      {
        'product_name': 'Banana (12 pcs)',
        'unit_price': 120,
        'discount_percent': 10,
        'discounted_unit_price': 108,
        'quantity': 1,
        'line_total': 108,
        'added_after_confirmation': false,
      },
    ];
    final order = {
      'id': 'it-test',
      'invoice_no': 999999,
      'status': 'confirmed',
      'customer_name': 'Integration Test',
      'phone': '01700000000',
      'delivery_address': 'Dhaka',
      'payment_method': 'cod',
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'items_total': 120,
      'product_discount_total': 12,
      'subtotal': 108,
      'flat_discount_percent': 0,
      'flat_discount_amount': 0,
      'delivery_fee': 80,
      'total_amount': 188,
    };

    final bytes = await buildInvoicePdf(order, items);
    expect(String.fromCharCodes(bytes.sublist(0, 5)), '%PDF-');

    final uri = await savePdfToDownloads(
      bytes,
      'DailyBasket_INV-999999_test.pdf',
    );
    expect(uri, isNotNull);
    expect(uri, startsWith('content://'));
    debugPrint('SAVED_URI=$uri');
  });
}
