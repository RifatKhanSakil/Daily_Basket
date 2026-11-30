import 'package:daily_basket/admin_dashboard.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final starts = [
    for (var i = 0; i < 8; i++)
      DateTime(2026, 10, 12).add(Duration(days: 7 * i)),
  ];

  test('labels are day over month, the last one is This wk', () {
    expect(revenueWeekLabel(starts, 0), '12\nOct');
    expect(revenueWeekLabel(starts, 3), '2\nNov');
    expect(revenueWeekLabel(starts, 7), 'This\nwk');
  });

  test('when labels are thinned, the current week keeps its label', () {
    // Every label shown.
    expect([
      for (var i = 0; i < 8; i++) revenueLabelShown(i, 8, 1),
    ], everyElement(isTrue));
    // Every 2nd, counted back from the last week.
    expect(
      [
        for (var i = 0; i < 8; i++)
          if (revenueLabelShown(i, 8, 2)) i,
      ],
      [1, 3, 5, 7],
    );
    // Every 3rd of 12 weeks.
    expect(
      [
        for (var i = 0; i < 12; i++)
          if (revenueLabelShown(i, 12, 3)) i,
      ],
      [2, 5, 8, 11],
    );
  });
}
