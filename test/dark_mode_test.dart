// Light / Dark / System.

import 'package:daily_basket/main.dart';
import 'package:daily_basket/theme/app_theme.dart';
import 'package:daily_basket/theme/theme_controller.dart';
import 'package:daily_basket/widgets/appearance.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A const page: only the forced rebuild can change its color.
class _Page extends StatelessWidget {
  const _Page();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [const TextField(), const _Swatch(), const AppearanceButton()],
    ),
  );
}

class _Swatch extends StatelessWidget {
  const _Swatch();

  @override
  Widget build(BuildContext context) =>
      Text('swatch', style: TextStyle(color: AppColors.textPrimary));
}

Color? _swatch(WidgetTester t) =>
    t.widget<Text>(find.text('swatch')).style?.color;

Brightness _brightness(WidgetTester t) =>
    Theme.of(t.element(find.text('swatch'))).brightness;

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://localhost:54321',
      publishableKey: 'test-key',
    );
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await themeController.restore();
    AppColors.isDark = false;
  });

  tearDownAll(() => AppColors.isDark = false);

  testWidgets('System follows the phone and keeps what was typed', (t) async {
    addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
    t.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await t.pumpWidget(const DailyBasketApp(home: _Page()));
    final light = _swatch(t);
    await t.enterText(find.byType(TextField), 'rice');

    t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await t.pumpAndSettle();

    expect(_brightness(t), Brightness.dark);
    expect(_swatch(t), isNot(light));
    expect(find.text('rice'), findsOneWidget);
  });

  testWidgets('picking Dark and Light overrides the phone and is saved', (
    t,
  ) async {
    await t.pumpWidget(const DailyBasketApp(home: _Page()));

    for (final (label, brightness) in [
      ('Dark', Brightness.dark),
      ('Light', Brightness.light),
    ]) {
      await t.tap(find.byTooltip('Appearance'));
      await t.pumpAndSettle();
      await t.tap(find.text(label));
      await t.pumpAndSettle();

      expect(_brightness(t), brightness);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('theme_mode'), label.toLowerCase());
    }
  });

  test('the saved choice is restored', () async {
    SharedPreferences.setMockInitialValues({'theme_mode': 'dark'});
    final controller = ThemeController();
    await controller.restore();
    expect(controller.mode, ThemeMode.dark);
    expect(controller.isDark(Brightness.light), isTrue);
  });

  for (final dark in [false, true]) {
    test('text is readable on the ${dark ? 'dark' : 'light'} palette', () {
      AppColors.isDark = dark;
      double contrast(Color a, Color b) {
        final x = a.computeLuminance() + 0.05;
        final y = b.computeLuminance() + 0.05;
        return x > y ? x / y : y / x;
      }

      for (final bg in [AppColors.background, AppColors.surface]) {
        expect(contrast(AppColors.textPrimary, bg), greaterThan(7));
        expect(contrast(AppColors.textSecondary, bg), greaterThan(4.5));
        expect(contrast(AppColors.primary, bg), greaterThan(4.5));
      }
      expect(contrast(Colors.white, AppColors.primaryFill), greaterThan(4.5));
    });
  }
}
