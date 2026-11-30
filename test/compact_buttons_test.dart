// The app theme makes Filled/Outlined buttons full width. Buttons placed side
// by side in a Row (staff order cards, the delivery screen) must use
// kCompactButtonSize, or the whole list renders blank ("infinite width").

import 'package:daily_basket/common.dart';
import 'package:daily_basket/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _row(List<Widget> children) => MaterialApp(
  theme: buildAppTheme(),
  home: Scaffold(body: Row(children: children)),
);

void main() {
  testWidgets('themed buttons in a Row break without the compact size', (
    t,
  ) async {
    await t.pumpWidget(
      _row([FilledButton(onPressed: () {}, child: const Text('Dispatch'))]),
    );
    expect(t.takeException(), isNotNull);
  });

  testWidgets('compact buttons sit side by side in a Row', (t) async {
    await t.pumpWidget(
      _row([
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: kCompactButtonSize),
          onPressed: () {},
          icon: const Icon(Icons.call_outlined),
          label: const Text('Call'),
        ),
        const Spacer(),
        FilledButton.tonalIcon(
          style: FilledButton.styleFrom(minimumSize: kCompactButtonSize),
          onPressed: () {},
          icon: const Icon(Icons.pin_outlined),
          label: const Text('Enter delivery code'),
        ),
      ]),
    );
    expect(t.takeException(), isNull);
    expect(find.text('Enter delivery code'), findsOneWidget);
    expect(find.text('Call'), findsOneWidget);
  });
}
