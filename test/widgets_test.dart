// The customer UI kit in lib/widgets/.

import 'package:daily_basket/theme/app_theme.dart';
import 'package:daily_basket/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> pumpInApp(WidgetTester t, Widget child, {Size? size}) =>
    t.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Center(
            child: size == null
                ? child
                : SizedBox(
                    width: size.width,
                    height: size.height,
                    child: child,
                  ),
          ),
        ),
      ),
    );

void main() {
  group('chip label colors (never white on white)', () {
    Color? labelColor(WidgetTester t, String text) => t
        .widget<RichText>(
          find.descendant(
            of: find.widgetWithText(RawChip, text),
            matching: find.byType(RichText),
          ),
        )
        .text
        .style
        ?.color;

    testWidgets('unselected pack-size chip is dark, selected is white', (
      t,
    ) async {
      await pumpInApp(
        t,
        Wrap(
          children: [
            FilterChip(
              label: const Text('100 gm'),
              selected: false,
              onSelected: (_) {},
            ),
            FilterChip(
              label: const Text('1 kg'),
              selected: true,
              onSelected: (_) {},
            ),
          ],
        ),
      );
      expect(labelColor(t, '100 gm'), AppColors.textPrimary);
      expect(labelColor(t, '1 kg'), Colors.white);
    });

    testWidgets('action chips (stock +/-) are dark', (t) async {
      await pumpInApp(t, ActionChip(label: const Text('+5'), onPressed: () {}));
      expect(labelColor(t, '+5'), AppColors.textPrimary);
    });
  });

  group('discountPercentOf', () {
    test('rounds the saving to a whole percent', () {
      expect(discountPercentOf(80, 100), 20);
      expect(discountPercentOf(66.99, 99.99), 33);
    });
    test('is 0 without a real saving', () {
      expect(discountPercentOf(100, 100), 0);
      expect(discountPercentOf(120, 100), 0);
      expect(discountPercentOf(100, null), 0);
      expect(discountPercentOf(100, 0), 0);
    });
  });

  group('ProductCard', () {
    const size = Size(200, 340);

    testWidgets('shows price, old price and discount badge', (t) async {
      await pumpInApp(
        t,
        const ProductCard(name: 'Banana', price: 108, oldPrice: 120),
        size: size,
      );
      expect(find.text('Banana'), findsOneWidget);
      expect(find.text('৳108'), findsOneWidget);
      expect(find.text('৳120'), findsOneWidget);
      expect(find.text('10% OFF'), findsOneWidget);
    });

    testWidgets('no badge or old price without a discount', (t) async {
      await pumpInApp(
        t,
        const ProductCard(name: 'Potato', price: 45),
        size: size,
      );
      expect(find.textContaining('% OFF'), findsNothing);
    });

    testWidgets('add button calls onAdd', (t) async {
      var added = 0;
      await pumpInApp(
        t,
        ProductCard(name: 'Potato', price: 45, onAdd: () => added++),
        size: size,
      );
      await t.tap(find.byTooltip('Add Potato'));
      expect(added, 1);
    });

    testWidgets('shows a text ADD button, not a + icon', (t) async {
      var added = 0;
      await pumpInApp(
        t,
        ProductCard(name: 'Potato', price: 45, onAdd: () => added++),
        size: size,
      );
      expect(find.text('ADD'), findsOneWidget);
      expect(find.byIcon(Icons.add_rounded), findsNothing);
      await t.tap(find.text('ADD'));
      expect(added, 1);
    });

    testWidgets('tapping the card calls onTap', (t) async {
      var taps = 0;
      await pumpInApp(
        t,
        ProductCard(name: 'Potato', price: 45, onTap: () => taps++),
        size: size,
      );
      await t.tap(find.text('Potato'));
      expect(taps, 1);
    });

    testWidgets('becomes a stepper once in the basket', (t) async {
      var inc = 0, dec = 0;
      await pumpInApp(
        t,
        ProductCard(
          name: 'Potato',
          price: 45,
          quantity: 2,
          onIncrement: () => inc++,
          onDecrement: () => dec++,
        ),
        size: size,
      );
      expect(find.text('2'), findsOneWidget);
      expect(find.byTooltip('Add Potato'), findsNothing);
      await t.tap(find.byIcon(Icons.add_rounded));
      await t.tap(find.byIcon(Icons.remove_rounded));
      expect((inc, dec), (1, 1));
    });

    testWidgets('+ is disabled when all remaining stock is in the basket', (
      t,
    ) async {
      var inc = 0;
      await pumpInApp(
        t,
        ProductCard(
          name: 'Potato',
          price: 45,
          quantity: 3,
          canIncrement: false,
          onIncrement: () => inc++,
        ),
        size: size,
      );
      await t.tap(find.byIcon(Icons.add_rounded));
      expect(inc, 0);
    });

    testWidgets('out of stock shows an overlay and blocks adding', (t) async {
      var added = 0;
      await pumpInApp(
        t,
        ProductCard(
          name: 'Eggs',
          price: 165,
          available: false,
          onAdd: () => added++,
        ),
        size: size,
      );
      expect(find.text('Out of stock'), findsOneWidget);
      await t.tap(find.byTooltip('Add Eggs'));
      expect(added, 0);
    });
  });

  group('PrimaryButton', () {
    testWidgets('calls onPressed', (t) async {
      var taps = 0;
      await pumpInApp(
        t,
        PrimaryButton(label: 'Place Order', onPressed: () => taps++),
      );
      await t.tap(find.text('Place Order'));
      expect(taps, 1);
    });

    testWidgets('shows a spinner and ignores taps while loading', (t) async {
      var taps = 0;
      await pumpInApp(
        t,
        PrimaryButton(
          label: 'Place Order',
          loading: true,
          onPressed: () => taps++,
        ),
      );
      expect(find.text('Place Order'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await t.tap(find.byType(PrimaryButton));
      expect(taps, 0);
    });

    testWidgets('is inert without onPressed', (t) async {
      await pumpInApp(t, const PrimaryButton(label: 'Save'));
      await t.tap(find.text('Save'));
      await t.pump();
      expect(find.text('Save'), findsOneWidget);
    });
  });

  group('AppTextField', () {
    testWidgets('shows its label and the validator message', (t) async {
      final key = GlobalKey<FormState>();
      await pumpInApp(
        t,
        Form(
          key: key,
          child: AppTextField(
            label: 'Email address',
            validator: (v) => (v ?? '').isEmpty ? 'Required' : null,
          ),
        ),
        size: const Size(360, 200),
      );
      expect(find.text('Email address'), findsOneWidget);
      key.currentState!.validate();
      await t.pump();
      expect(find.text('Required'), findsOneWidget);
    });

    testWidgets('password field toggles visibility', (t) async {
      await pumpInApp(
        t,
        const AppTextField(label: 'Password', password: true),
        size: const Size(360, 120),
      );
      bool obscured() =>
          t.widget<EditableText>(find.byType(EditableText)).obscureText;
      expect(obscured(), isTrue);
      await t.tap(find.byTooltip('Show password'));
      await t.pump();
      expect(obscured(), isFalse);
      expect(find.byTooltip('Hide password'), findsOneWidget);
    });
  });

  group('AppBottomNav', () {
    testWidgets('shows the four tabs and reports taps', (t) async {
      AppTab? picked;
      await pumpInApp(
        t,
        AppBottomNav(current: AppTab.home, onSelect: (tab) => picked = tab),
        size: const Size(400, 80),
      );
      for (final label in ['Home', 'Categories', 'Cart', 'Account']) {
        expect(find.text(label), findsOneWidget);
      }
      await t.tap(find.text('Cart'));
      expect(picked, AppTab.cart);
      await t.tap(find.text('Account'));
      expect(picked, AppTab.account);
    });

    testWidgets('cart badge shows the count, capped at 99+', (t) async {
      await pumpInApp(
        t,
        AppBottomNav(current: AppTab.home, onSelect: (_) {}, cartCount: 3),
        size: const Size(400, 80),
      );
      expect(find.text('3'), findsOneWidget);
      await pumpInApp(
        t,
        AppBottomNav(current: AppTab.home, onSelect: (_) {}, cartCount: 120),
        size: const Size(400, 80),
      );
      expect(find.text('99+'), findsOneWidget);
    });
  });

  group('RoundIconButton', () {
    testWidgets('taps and shows a count badge', (t) async {
      var taps = 0;
      await pumpInApp(
        t,
        RoundIconButton(
          icon: Icons.shopping_bag_outlined,
          tooltip: 'Cart',
          badgeCount: 5,
          onPressed: () => taps++,
        ),
      );
      expect(find.text('5'), findsOneWidget);
      await t.tap(find.byTooltip('Cart'));
      expect(taps, 1);
    });
  });

  group('SectionHeader', () {
    testWidgets('See All appears only with a handler', (t) async {
      await pumpInApp(t, const SectionHeader(title: 'Best Sellers'));
      expect(find.text('Best Sellers'), findsOneWidget);
      expect(find.text('See All'), findsNothing);

      var seeAll = 0;
      await pumpInApp(
        t,
        SectionHeader(title: 'Best Sellers', onSeeAll: () => seeAll++),
      );
      await t.tap(find.text('See All'));
      expect(seeAll, 1);
    });
  });

  testWidgets('AppChoiceChip reports taps', (t) async {
    var taps = 0;
    await pumpInApp(
      t,
      AppChoiceChip(label: 'All', selected: true, onTap: () => taps++),
    );
    await t.tap(find.text('All'));
    expect(taps, 1);
  });

  group('categories', () {
    test('categoryImageFor matches names case-insensitively', () {
      expect(categoryImageFor('Vegetables'), AppImages.authHero);
      expect(categoryImageFor('FRESH FRUITS'), AppImages.homeBanner);
      expect(categoryImageFor('Dairy & Eggs'), contains('photo-1646834107441'));
      expect(
        categoryImageFor('Rice, Dal & Oil'),
        contains('photo-1586201375761'),
      );
      expect(
        categoryImageFor('Fish & Seafood'),
        contains('photo-1591902060415'),
      );
      expect(
        categoryImageFor('Meat & Poultry'),
        contains('photo-1604503468506'),
      );
      expect(
        categoryImageFor('Snacks & Drinks'),
        contains('photo-1600271886742'),
      );
      expect(
        categoryImageFor('Household Essentials'),
        contains('photo-1583947581924'),
      );
    });

    test('main categories all have a photo', () {
      expect(categoryImageFor('Food'), AppImages.homeBanner);
      expect(
        categoryImageFor('Baby Food & Care'),
        contains('Baby_drinks_milk'),
      );
      expect(categoryImageFor('Home & Kitchen'), contains('Kitchen_utensils'));
      expect(
        categoryImageFor('Home Cleaning'),
        contains('photo-1583947581924'),
      );
    });

    test('unknown categories get no photo (basket icon)', () {
      expect(categoryImageFor('Toys'), isNull);
    });

    testWidgets('CategoryTile shows its name and reports taps', (t) async {
      var taps = 0;
      await pumpInApp(
        t,
        CategoryTile.named('Toys', onTap: () => taps++),
        size: const Size(90, 140),
      );
      expect(find.text('Toys'), findsOneWidget);
      expect(find.byIcon(Icons.shopping_basket_outlined), findsOneWidget);
      await t.tap(find.text('Toys'));
      expect(taps, 1);
    });
  });

  testWidgets('AppLogo full version shows the tagline', (t) async {
    await pumpInApp(t, const AppLogo(full: true));
    expect(find.text('Daily Basket'), findsOneWidget);
    expect(find.text('FRESH CHOICES. HAPPY LIVING.'), findsOneWidget);

    await pumpInApp(t, const AppLogo());
    expect(find.text('FRESH CHOICES. HAPPY LIVING.'), findsNothing);
  });

  group('InvoiceButton', () {
    testWidgets('enabled pill reads Invoice and is tappable', (t) async {
      await pumpInApp(t, const InvoiceButton(orderId: 'o1', compact: true));
      expect(find.text('Invoice'), findsOneWidget);
      final ink = t.widget<InkWell>(
        find.descendant(
          of: find.byType(InvoiceButton),
          matching: find.byType(InkWell),
        ),
      );
      expect(ink.onTap, isNotNull);
    });

    testWidgets('disabled pill is greyed out with an explanation', (t) async {
      await pumpInApp(
        t,
        const InvoiceButton(
          orderId: 'o1',
          compact: true,
          enabled: false,
          disabledTooltip: 'Available from 2:02 PM',
        ),
      );
      final ink = t.widget<InkWell>(
        find.descendant(
          of: find.byType(InvoiceButton),
          matching: find.byType(InkWell),
        ),
      );
      expect(ink.onTap, isNull);
      expect(find.byTooltip('Available from 2:02 PM'), findsOneWidget);
    });
  });
}
