// Order lifecycle: pending → confirmed → packed → out_for_delivery →
// delivered (or cancelled). Mirrors trg_enforce_order_lifecycle.

import 'package:daily_basket/common.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every status the database allows has a label, icon and colour', () {
    expect(kOrderStatuses, [
      'pending',
      'confirmed',
      'packed',
      'out_for_delivery',
      'delivered',
      'cancelled',
    ]);
    for (final s in kOrderStatuses) {
      expect(statusLabel(s), isNot(s), reason: 'label for $s');
      expect(statusIcon(s), isNotNull);
    }
    expect(kOrderStatuses.map(statusColor).toSet().length, 6);
  });

  test('the progress timeline excludes cancelled', () {
    expect(kLifecycleSteps, isNot(contains('cancelled')));
    expect(kLifecycleSteps.first, 'pending');
    expect(kLifecycleSteps.last, 'delivered');
  });

  group('customer rules', () {
    test('can cancel only while pending', () {
      for (final s in kOrderStatuses) {
        expect(customerCanCancel(s), s == 'pending', reason: s);
      }
    });
    test('can add products only before the order is packed', () {
      for (final s in kOrderStatuses) {
        expect(
          customerCanAddItems(s),
          s == 'pending' || s == 'confirmed',
          reason: s,
        );
      }
    });
  });

  test('invoice is available from confirmation onwards', () {
    const withInvoice = {
      'confirmed',
      'packed',
      'out_for_delivery',
      'delivered',
    };
    for (final s in kOrderStatuses) {
      expect(invoiceAvailable(s), withInvoice.contains(s), reason: s);
    }
  });

  group('staff rules', () {
    test('next status walks the lifecycle and stops at delivered', () {
      final path = <String>['pending'];
      String? next = 'pending';
      while ((next = nextStaffStatus(next!)) != null) {
        path.add(next!);
      }
      expect(path, kLifecycleSteps);
      expect(nextStaffStatus('cancelled'), isNull);
    });
    test('can cancel pending or confirmed orders only', () {
      for (final s in kOrderStatuses) {
        expect(
          staffCanCancel(s),
          s == 'pending' || s == 'confirmed',
          reason: s,
        );
      }
    });
    test('action labels', () {
      expect(staffActionLabel('confirmed'), 'Confirm order');
      expect(staffActionLabel('packed'), 'Mark as packed');
      expect(staffActionLabel('out_for_delivery'), 'Dispatch');
      expect(staffActionLabel('delivered'), 'Mark delivered');
    });
  });

  group('payment methods', () {
    test('match the database CHECK constraint', () {
      expect(kPaymentMethods.keys.toSet(), {'bkash', 'bank', 'cod'});
    });
    test('have customer-facing labels', () {
      expect(paymentLabel('bkash'), 'bKash');
      expect(paymentLabel('bank'), 'Bank Transfer');
      expect(paymentLabel('cod'), 'Cash on Delivery');
      expect(paymentLabel('crypto'), 'crypto');
      expect(paymentLabel(null), '-');
    });
  });
}
