// Daily Basket Monthly: pricing, labels, status and the Monthly tab rules.

import 'package:daily_basket/customer/store_controller.dart';
import 'package:daily_basket/ration.dart';
import 'package:daily_basket/theme/app_theme.dart';
import 'package:daily_basket/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> item(
  String key,
  String period,
  String unit,
  num price, [
  List<num> options = const [1],
]) => {
  'key': key,
  'name': key,
  'period': period,
  'unit': unit,
  'unit_price': price,
  'options': options,
};

void main() {
  final milk = item('milk', 'day', 'L', 100, [0.5, 1, 1.5]);
  final oil = item('oil', 'day', 'L', 180, [0.1, 0.25, 0.5]);
  final salt = item('salt', 'month', 'kg', 42, [2, 3, 4, 5]);
  final meat = item('meat', 'week', 'BDT', 1, [500, 1000]);
  final veg = item('vegetables', 'month', 'BDT', 1, [200, 300]);

  group('pricing', () {
    test('daily items are charged for 30 days', () {
      expect(rationLineTotal(milk, 1), 3000);
      expect(rationLineTotal(milk, 0.5), 1500);
      expect(rationLineTotal(oil, 0.25), closeTo(1350, 0.001));
    });

    test('monthly items are charged once, weekly items 4 times', () {
      expect(rationLineTotal(salt, 3), 126);
      expect(rationLineTotal(meat, 1500), 6000);
      expect(rationLineTotal(veg, 300), 300);
    });

    test('the month total adds up only what was chosen', () {
      final total = rationTotal(
        [milk, oil, salt, meat, veg],
        {'milk': 1, 'salt': 2, 'veg': 0, 'meat': 500},
      );
      expect(total, 3000 + 84 + 2000);
      expect(rationTotal([milk], {}), 0);
    });

    test('options arrive from Postgres as numbers or strings', () {
      expect(
        rationOptionsOf({
          'options': [0.5, '1', 1.5],
        }),
        [0.5, 1, 1.5],
      );
      expect(rationOptionsOf({'options': null}), isEmpty);
    });
  });

  group('labels', () {
    test('litres switch to ml below one litre', () {
      expect(rationQtyLabel('L', 0.25), '250 ml');
      expect(rationQtyLabel('L', 0.1), '100 ml');
      expect(rationQtyLabel('L', 1), '1 L');
      expect(rationQtyLabel('L', 1.5), '1.5 L');
    });

    test('kg and taka amounts', () {
      expect(rationQtyLabel('kg', 3), '3 kg');
      expect(rationQtyLabel('BDT', 500), '৳500');
      expect(rationQtyLabel('BDT', 5000), '৳5,000');
    });

    test('a choice reads with its period', () {
      expect(rationChoiceLabel(milk, 1), '1 L per day');
      expect(rationChoiceLabel(meat, 1500), '৳1,500 per week');
      expect(rationChoiceLabel(salt, 3), '3 kg per month');
    });

    test('dates and status names', () {
      expect(rationDate('2026-12-05'), '5 Dec 2026');
      expect(rationDate(null), '—');
      expect(
        rationStatusLabel('pending_approval'),
        'Paid: waiting for approval',
      );
      expect(rationStatusLabel('rejected'), 'Not approved');
    });
  });

  group('subscription duration', () {
    final sub = {
      'status': 'active',
      'starts_on': '2026-12-05',
      'ends_on': '2027-01-05',
    };

    test('is active until its last day, then expired', () {
      expect(rationStatusOf(sub, now: DateTime(2026, 12, 20)), 'active');
      expect(rationStatusOf(sub, now: DateTime(2027, 1, 5, 23)), 'active');
      expect(rationStatusOf(sub, now: DateTime(2027, 1, 6)), 'expired');
    });

    test('other statuses are left as they are', () {
      expect(
        rationStatusOf({'status': 'pending_approval'}),
        'pending_approval',
      );
      expect(rationStatusOf({'status': 'rejected'}), 'rejected');
    });

    test('days left count today and stop at 0', () {
      expect(rationDaysLeft(sub, now: DateTime(2027, 1, 4)), 2);
      expect(rationDaysLeft(sub, now: DateTime(2027, 1, 5)), 1);
      expect(rationDaysLeft(sub, now: DateTime(2027, 2, 1)), 0);
    });

    test('the whole period is counted from start to end', () {
      expect(rationLengthDays(sub), 32);
      expect(rationLengthDays({'status': 'active'}), 0);
    });
  });

  group('Monthly tab', () {
    StoreController storeWith(Map<String, dynamic>? ration) =>
        StoreController()..ration = ration;

    test('appears once approved, also after it ended (to renew)', () {
      final today = DateTime.now();
      String day(int plus) =>
          today.add(Duration(days: plus)).toIso8601String().substring(0, 10);
      final active = storeWith({
        'status': 'active',
        'approved_at': '2026-12-05T10:00:00Z',
        'ends_on': day(10),
      });
      expect(active.hasRationTab, isTrue);
      expect(active.hasActiveRation, isTrue);

      final ended = storeWith({
        'status': 'active',
        'approved_at': '2026-11-01T10:00:00Z',
        'ends_on': day(-3),
      });
      expect(ended.hasRationTab, isTrue);
      expect(ended.hasActiveRation, isFalse); // no "Ration" badge any more
    });

    test('is hidden before approval, after rejection, or with no ration', () {
      expect(storeWith(null).hasRationTab, isFalse);
      expect(storeWith({'status': 'pending_approval'}).hasRationTab, isFalse);
      expect(storeWith({'status': 'awaiting_payment'}).hasRationTab, isFalse);
      expect(
        storeWith({'status': 'rejected', 'approved_at': null}).hasRationTab,
        isFalse,
      );
    });

    Future<void> pumpNav(
      WidgetTester t, {
      required bool showRation,
      ValueChanged<AppTab>? onSelect,
    }) => t.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          bottomNavigationBar: AppBottomNav(
            current: AppTab.home,
            onSelect: onSelect ?? (_) {},
            showRation: showRation,
          ),
        ),
      ),
    );

    testWidgets('the bar shows Monthly only with an approved ration', (
      t,
    ) async {
      await pumpNav(t, showRation: false);
      expect(find.text('Monthly'), findsNothing);
      await pumpNav(t, showRation: true);
      expect(find.text('Monthly'), findsOneWidget);
    });

    testWidgets('tapping Monthly selects the ration tab', (t) async {
      AppTab? picked;
      await pumpNav(t, showRation: true, onSelect: (tab) => picked = tab);
      await t.tap(find.text('Monthly'));
      expect(picked, AppTab.ration);
    });
  });
}
