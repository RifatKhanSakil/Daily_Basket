import 'package:daily_basket/widgets/app_search_bar.dart';
import 'package:daily_basket/widgets/voice_search.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('spoken words become a clean search query', () {
    expect(cleanVoiceQuery('Tomato.'), 'tomato');
    expect(cleanVoiceQuery('  Soybean   Oil? '), 'soybean oil');
    expect(cleanVoiceQuery('টমেটো।'), 'টমেটো');
    expect(cleanVoiceQuery(''), '');
  });

  testWidgets('search bar has a microphone for voice search', (tester) async {
    final ctrl = TextEditingController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AppSearchBar(controller: ctrl)),
      ),
    );
    expect(find.byTooltip('Search by voice'), findsOneWidget);
    expect(find.byTooltip('Clear search'), findsNothing);

    // Typing shows the clear button next to the microphone.
    await tester.enterText(find.byType(TextField), 'rice');
    await tester.pump();
    expect(find.byTooltip('Clear search'), findsOneWidget);
    expect(find.byTooltip('Search by voice'), findsOneWidget);
  });

  testWidgets('without microphone access the sheet explains how to allow it', (
    tester,
  ) async {
    // The speech plugin answers like a device where the customer tapped
    // "Don't allow" on the microphone prompt.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugin.csdcorp.com/speech_to_text'),
      (call) async => false,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AppSearchBar(controller: TextEditingController())),
      ),
    );
    await tester.tap(find.byTooltip('Search by voice'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Search by voice'), findsWidgets);
    expect(find.text('Microphone is blocked'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Microphone is blocked'), findsNothing);
  });
}
