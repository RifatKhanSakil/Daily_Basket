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
      expect(staffActionLabel('delivered'), 'Enter delivery code');
    });
  });

  group('payment methods', () {
    test('match the database CHECK constraint', () {
      expect(kPaymentMethods.keys.toSet(), {'bkash', 'bank', 'cod'});
    });
    test('have customer-facing labels', () {
      expect(paymentLabel('bkash'), 'bKash');
      expect(paymentLabel('bank'), 'Card / Bank');
      expect(paymentLabel('cod'), 'Cash on Delivery');
      expect(paymentLabel('crypto'), 'crypto');
      expect(paymentLabel(null), '-');
    });
  });

  group('auto-confirm after 2 minutes', () {
    final placed = DateTime(2026, 11, 27, 14, 0, 0);
    RowMap pending() => {
      'status': 'pending',
      'created_at': placed.toUtc().toIso8601String(),
    };

    test('pending orders auto-confirm 2 minutes after being placed', () {
      expect(kAutoConfirmAfter, const Duration(minutes: 2));
      expect(autoConfirmAt(pending()), DateTime(2026, 11, 27, 14, 2, 0));
    });

    test('only pending orders have an auto-confirm time', () {
      for (final s in kOrderStatuses.where((s) => s != 'pending')) {
        expect(autoConfirmAt({...pending(), 'status': s}), isNull, reason: s);
      }
      expect(autoConfirmAt({'status': 'pending'}), isNull); // no timestamp
    });

    test('customer can cancel only before the 2-minute mark', () {
      DateTime at(int m, int s) => DateTime(2026, 11, 27, 14, m, s);
      expect(customerCanCancelOrder(pending(), now: at(0, 0)), isTrue);
      expect(customerCanCancelOrder(pending(), now: at(1, 59)), isTrue);
      expect(customerCanCancelOrder(pending(), now: at(2, 0)), isFalse);
      expect(customerCanCancelOrder(pending(), now: at(5, 0)), isFalse);
    });

    test('customer can never cancel once confirmed', () {
      expect(
        customerCanCancelOrder({
          ...pending(),
          'status': 'confirmed',
        }, now: placed),
        isFalse,
      );
    });

    test('fmtTime is a 12-hour clock time', () {
      expect(fmtTime(DateTime(2026, 1, 1, 14, 2)), '2:02 PM');
      expect(fmtTime(DateTime(2026, 1, 1, 0, 30)), '12:30 AM');
      expect(fmtTime(DateTime(2026, 1, 1, 12, 0)), '12:00 PM');
    });
  });
}
