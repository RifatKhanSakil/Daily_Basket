import 'package:daily_basket/common.dart';
import 'package:daily_basket/customer/occasion_offer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 10, 12);
  RowMap offer({bool on = true, DateTime? start, DateTime? end}) => {
    'id': 1,
    'title': 'Christmas Sale',
    'flat_discount_percent': 20,
    'is_active': on,
    'starts_at': start?.toIso8601String(),
    'ends_at': end?.toIso8601String(),
  };

  group('offer schedule', () {
    test('live while switched on and within its dates', () {
      expect(promoIsLive(offer(), now), isTrue);
      expect(
        promoIsLive(
          offer(start: DateTime(2026, 12, 1), end: DateTime(2026, 12, 31)),
          now,
        ),
        isTrue,
      );
      expect(promoIsLive(offer(on: false), now), isFalse);
      expect(promoIsLive(offer(end: DateTime(2026, 12, 9)), now), isFalse);
      expect(promoIsLive(offer(start: DateTime(2026, 12, 11)), now), isFalse);
    });

    test('customers see a switched-on offer 7 days before it starts', () {
      expect(
        promoIsUpcoming(offer(start: DateTime(2026, 12, 17, 12)), now),
        isTrue,
      );
      expect(
        promoIsUpcoming(offer(start: DateTime(2026, 12, 11)), now),
        isTrue,
      );
      expect(
        promoIsUpcoming(offer(start: DateTime(2026, 12, 18)), now),
        isFalse,
      );
      expect(
        promoIsUpcoming(offer(on: false, start: DateTime(2026, 12, 12)), now),
        isFalse,
      );
      // Already started: live, not upcoming.
      expect(
        promoIsUpcoming(offer(start: DateTime(2026, 12, 9)), now),
        isFalse,
      );
    });
  });

  testWidgets('pop-up of an upcoming offer says Coming soon', (tester) async {
    final start = DateTime.now().add(const Duration(days: 3));
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showOccasionPopup(
              context,
              promo: offer(start: start),
              percent: 20,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('COMING SOON'), findsOneWidget);
    expect(find.textContaining('Starts ${fmtDate(start)}'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pump(const Duration(milliseconds: 600));
  });
}
