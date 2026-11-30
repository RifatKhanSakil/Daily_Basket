// Online payments (bKash / Card & Bank through SSLCommerz): what is due, how
// it's shown, and how unpaid online orders wait instead of auto-confirming.

import 'package:daily_basket/common.dart';
import 'package:daily_basket/payments.dart';
import 'package:flutter_test/flutter_test.dart';

RowMap onlineOrder({
  String method = 'bkash',
  num total = 528.88,
  num paid = 0,
  String status = 'pending',
  String? paidAt,
}) => {
  'payment_method': method,
  'total_amount': total,
  'paid_amount': paid,
  'status': status,
  'created_at': '2026-11-27T14:00:00',
  'paid_at': paidAt,
};

void main() {
  group('amountDue', () {
    test('online orders owe what is not paid yet', () {
      expect(amountDue(onlineOrder()), 528.88);
      expect(amountDue(onlineOrder(paid: 500)), 28.88);
      expect(amountDue(onlineOrder(paid: 528.88)), 0);
      expect(amountDue(onlineOrder(paid: 600)), 0); // never negative
    });
    test('cash on delivery never owes anything online', () {
      expect(amountDue(onlineOrder(method: 'cod')), 0);
    });
    test('missing paid_amount counts as unpaid', () {
      expect(amountDue({'payment_method': 'bank', 'total_amount': 100}), 100);
    });
  });

  group('amountToCollect (cash at the door)', () {
    test('cash orders collect the whole total', () {
      expect(amountToCollect(onlineOrder(method: 'cod')), 528.88);
    });
    test('paid online orders collect nothing', () {
      expect(amountToCollect(onlineOrder(paid: 528.88)), 0);
    });
    test('products added after paying online are collected in cash', () {
      expect(amountToCollect(onlineOrder(total: 628.88, paid: 528.88)), 100);
    });
    test('unpaid online orders collect what is still due', () {
      expect(amountToCollect(onlineOrder(method: 'bank')), 528.88);
    });
  });

  group('refunds of cancelled orders', () {
    RowMap cancelled({num paid = 528.88, String? refund}) => {
      ...onlineOrder(paid: paid, status: 'cancelled'),
      'refund_status': refund,
    };

    test('nothing to refund unless it was paid online', () {
      expect(refundStatusOf(cancelled(paid: 0)), isNull);
      expect(
        refundStatusOf(onlineOrder(paid: 528.88)),
        isNull,
      ); // not cancelled
      expect(refundLabel(cancelled(paid: 0)), isNull);
    });
    test('a paid cancelled order waits for its refund', () {
      expect(refundStatusOf(cancelled()), 'pending');
      expect(refundLabel(cancelled()), 'Refund of ৳528.88 pending');
      expect(paymentSummary(cancelled()), 'bKash • Refund pending');
    });
    test('processing and refunded', () {
      expect(
        refundLabel(cancelled(refund: 'processing')),
        'Refund of ৳528.88 processing',
      );
      expect(
        refundLabel(cancelled(refund: 'refunded')),
        kPaymentsTestMode ? 'Refunded ৳528.88 (test)' : 'Refunded ৳528.88',
      );
      expect(paymentSummary(cancelled(refund: 'refunded')), 'bKash • Refunded');
    });
    test('the invoice stays available for cancelled orders that were '
        'confirmed or paid', () {
      expect(invoiceAvailableFor(cancelled()), isTrue);
      expect(
        invoiceAvailableFor({...cancelled(paid: 0), 'confirmed_at': null}),
        isFalse,
      );
      expect(
        invoiceAvailableFor({
          ...cancelled(paid: 0),
          'confirmed_at': '2026-11-30T14:09:00Z',
        }),
        isTrue,
      );
      expect(invoiceAvailableFor(onlineOrder(status: 'confirmed')), isTrue);
    });
  });

  group('paymentSummary', () {
    test('shows paid, due or unpaid', () {
      expect(paymentSummary(onlineOrder()), 'bKash • Unpaid');
      expect(paymentSummary(onlineOrder(paid: 528.88)), 'bKash • Paid');
      expect(
        paymentSummary(onlineOrder(method: 'bank', paid: 500)),
        'Card / Bank • ৳28.88 due',
      );
      expect(paymentSummary(onlineOrder(method: 'cod')), 'Cash on Delivery');
    });
    test('the invoice uses BDT text', () {
      expect(
        paymentSummary(onlineOrder(paid: 500), money: bdt, separator: ' - '),
        'bKash - 28.88 BDT due',
      );
    });
  });

  group('2-minute rule applies to every order', () {
    test('unpaid online orders confirm 2 minutes after placing', () {
      expect(autoConfirmAt(onlineOrder()), DateTime(2026, 11, 27, 14, 2));
    });
    test('paid or cash orders too', () {
      expect(
        autoConfirmAt(onlineOrder(paid: 528.88, paidAt: '2026-11-27T14:10:00')),
        DateTime(2026, 11, 27, 14, 2),
      );
      expect(
        autoConfirmAt(onlineOrder(method: 'cod')),
        DateTime(2026, 11, 27, 14, 2),
      );
    });
    test('cancel only within the 2 minutes, paid or not', () {
      expect(
        customerCanCancelOrder(
          onlineOrder(),
          now: DateTime(2026, 11, 27, 14, 1),
        ),
        isTrue,
      );
      expect(
        customerCanCancelOrder(
          onlineOrder(),
          now: DateTime(2026, 11, 27, 14, 2),
        ),
        isFalse,
      );
    });
    test('a confirmed order can still owe money', () {
      expect(amountDue(onlineOrder(status: 'confirmed')), 528.88);
    });
  });

  group('payment page', () {
    test('recognises the end page', () {
      expect(
        isPaymentDoneUrl(
          'https://x.supabase.co/functions/v1/sslcommerz/done?status=paid',
        ),
        isTrue,
      );
      expect(
        isPaymentDoneUrl('https://sandbox.sslcommerz.com/EasyCheckOut/x'),
        isFalse,
      );
    });
    test('maps the end status', () {
      expect(outcomeFromStatus('paid'), PaymentOutcome.paid);
      expect(outcomeFromStatus('cancelled'), PaymentOutcome.cancelled);
      expect(outcomeFromStatus('failed'), PaymentOutcome.failed);
      expect(outcomeFromStatus(null), PaymentOutcome.failed);
    });
  });

  test('labels', () {
    expect(isOnlinePayment('bkash'), isTrue);
    expect(isOnlinePayment('bank'), isTrue);
    expect(isOnlinePayment('cod'), isFalse);
    expect(paymentLabel('bank'), 'Card / Bank');
  });
}
