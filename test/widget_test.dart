import 'package:flutter_test/flutter_test.dart';
import 'package:daily_basket/main.dart';

void main() {
  testWidgets('Daily Basket auth screen renders', (WidgetTester tester) async {
    await tester.pumpWidget(const DailyBasketApp());
    expect(find.text('Sign In'), findsOneWidget);
  });
}
