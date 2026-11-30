import 'package:daily_basket/customer/occasion_offer.dart';
import 'package:daily_basket/occasion_art.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('occasionFor', () {
    test('reads the occasion from the promotion title', () {
      expect(occasionFor('Eid Special'), Occasion.eid);
      expect(occasionFor('EID-UL-FITR offer'), Occasion.eid);
      expect(occasionFor('ঈদ অফার'), Occasion.eid);
      expect(occasionFor('Eid-Ul-Adha'), Occasion.eidUlAdha);
      expect(occasionFor('Eid ul Azha offer'), Occasion.eidUlAdha);
      expect(occasionFor('Qurbani Special'), Occasion.eidUlAdha);
      expect(occasionFor('কোরবানি অফার'), Occasion.eidUlAdha);
      expect(occasionFor('Ramadan Offer'), Occasion.ramadan);
      expect(occasionFor('Iftar deals'), Occasion.ramadan);
      expect(occasionFor('Pohela Baishakh'), Occasion.pohelaBaishakh);
      expect(occasionFor('Shubho Noboborsho'), Occasion.pohelaBaishakh);
      expect(occasionFor('Christmas Sale'), Occasion.christmas);
      expect(occasionFor('Bijoy Dibosh'), Occasion.bijoyDibosh);
      expect(occasionFor('Victory Day Offer'), Occasion.bijoyDibosh);
      expect(occasionFor('বিজয় দিবস'), Occasion.bijoyDibosh);
      expect(occasionFor('বিজয় দিবস'), Occasion.bijoyDibosh);
      expect(occasionFor('Xmas'), Occasion.christmas);
      expect(occasionFor('Black Friday'), Occasion.blackFriday);
      expect(occasionFor('Weekend special'), Occasion.other);
      expect(occasionFor(null), Occasion.other);
    });

    test('"eid" must be a word of its own', () {
      expect(occasionFor('Reidun fresh'), Occasion.other);
    });
  });

  for (final o in Occasion.values) {
    testWidgets('${o.name} artwork paints without errors', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 360,
              height: 200,
              child: OccasionArt(occasion: o),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
      // Stop the looping animation before the test ends.
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('pop-up shows greeting, discount and closes', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showOccasionPopup(
              context,
              promo: const {'id': 1, 'title': 'Eid Special'},
              percent: 15,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Eid Mubarak!'), findsOneWidget);
    expect(find.text('15% OFF'), findsOneWidget);
    expect(find.text('EID SPECIAL'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Eid Mubarak!'), findsNothing);
  });

  testWidgets('Bijoy Dibosh pop-up greets in Bengali', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showOccasionPopup(
              context,
              promo: const {'id': 2, 'title': 'Bijoy Dibosh'},
              percent: 16,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('মহান বিজয় দিবস'), findsOneWidget);
    expect(find.text('১৬ই ডিসেম্বর'), findsOneWidget);
    expect(find.text('16% OFF'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pump(const Duration(milliseconds: 600));
  });

  testWidgets('Eid-Ul-Adha pop-up has only the English greeting', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showOccasionPopup(
              context,
              promo: const {'id': 3, 'title': 'Qurbani Offer'},
              percent: 12,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Eid-Ul-Adha'), findsOneWidget);
    expect(find.textContaining(RegExp('[ঀ-৿]')), findsNothing);
    await tester.tap(find.byTooltip('Close'));
    await tester.pump(const Duration(milliseconds: 600));
  });

  testWidgets('home banner shows the offer', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: OccasionBanner(
            promo: {'id': 1, 'title': 'Christmas Sale'},
            percent: 10,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Merry Christmas!'), findsOneWidget);
    expect(find.text('10% OFF'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
