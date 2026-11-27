// Mobile numbers with country codes, enabled sign-in methods, and the
// "Enter the code" screen.

import 'package:daily_basket/auth_providers.dart';
import 'package:daily_basket/customer/verify_code_screen.dart';
import 'package:daily_basket/theme/app_theme.dart';
import 'package:daily_basket/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Country country(String name) => kCountries.firstWhere((c) => c.name == name);

void main() {
  group('country codes', () {
    test('Bangladesh is the default', () {
      expect(kDefaultCountry.name, 'Bangladesh');
      expect(kDefaultCountry.dialCode, '880');
    });

    test('international form drops the local leading 0', () {
      final bd = country('Bangladesh');
      expect(e164Phone(bd, '01712345678'), '+8801712345678');
      expect(e164Phone(bd, '1712345678'), '+8801712345678');
      expect(
        e164Phone(country('United Kingdom'), '07911123456'),
        '+447911123456',
      );
    });

    test('local digits keep the Bangladesh 0 and stay within 11', () {
      final bd = country('Bangladesh');
      expect(localPhoneDigits(bd, '1712345678'), '01712345678');
      expect(localPhoneDigits(bd, '01712345678'), '01712345678');
      expect(localPhoneDigits(country('Singapore'), '81234567'), '81234567');
    });

    test('validation: digits only, max 11, right length per country', () {
      final bd = country('Bangladesh');
      expect(validatePhoneFor(bd, '01712345678'), isNull);
      expect(validatePhoneFor(bd, '1712345678'), isNull);
      expect(validatePhoneFor(bd, ''), 'Mobile number is required');
      expect(validatePhoneFor(bd, '0171234567'), isNotNull); // too short
      expect(validatePhoneFor(bd, '017123456789'), isNotNull); // 12 digits
      expect(validatePhoneFor(bd, '0171-234567'), isNotNull);
      expect(validatePhoneFor(country('Singapore'), '81234567'), isNull);
      expect(validatePhoneFor(country('Malaysia'), '123456789'), isNull);
      expect(validatePhoneFor(country('Malaysia'), '1234567890'), isNull);
    });

    test('every country has a flag, dial code and sane lengths', () {
      for (final c in kCountries) {
        expect(c.flag, isNotEmpty, reason: c.name);
        expect(RegExp(r'^[0-9]{1,3}$').hasMatch(c.dialCode), isTrue);
        expect(c.minDigits <= c.maxDigits, isTrue, reason: c.name);
        expect(c.maxDigits <= 11, isTrue, reason: c.name);
      }
    });
  });

  group('AuthProviders.fromSettings', () {
    test('reads the enabled sign-in methods', () {
      final p = AuthProviders.fromSettings({
        'external': {'email': true, 'phone': false, 'google': true},
      });
      expect((p.email, p.phone, p.google), (true, false, true));
    });
    test('missing data means disabled', () {
      final p = AuthProviders.fromSettings({});
      expect((p.email, p.phone, p.google), (false, false, false));
    });
  });

  group('VerifyCodeScreen', () {
    Future<void> pumpCode(
      WidgetTester t, {
      required Future<void> Function(String) verify,
      Future<void> Function()? resend,
      Duration resendAfter = const Duration(seconds: 60),
    }) async {
      t.view.physicalSize = const Size(520, 1800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => VerifyCodeScreen(
                        email: 'rifat@example.com',
                        purpose: CodePurpose.signUp,
                        verify: verify,
                        resend: resend,
                        resendAfter: resendAfter,
                      ),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
    }

    final codeInput = find.byType(EditableText);

    testWidgets('says where the code was sent', (t) async {
      await pumpCode(t, verify: (_) async {});
      expect(find.text('Enter the code'), findsOneWidget);
      expect(find.textContaining('rifat@example.com'), findsOneWidget);
    });

    testWidgets('needs a 6-digit code', (t) async {
      var calls = 0;
      await pumpCode(t, verify: (_) async => calls++);
      await t.enterText(codeInput, '123');
      await t.tap(find.text('Verify'));
      await t.pump();
      expect(
        find.text('Enter the code from the message (6 digits)'),
        findsOneWidget,
      );
      expect(calls, 0);
    });

    testWidgets('a correct code closes the screen', (t) async {
      String? used;
      await pumpCode(t, verify: (c) async => used = c);
      await t.enterText(codeInput, '482913');
      await t.tap(find.text('Verify'));
      await t.pumpAndSettle();
      expect(used, '482913');
      expect(find.text('Enter the code'), findsNothing);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('a wrong code shows a friendly message', (t) async {
      await pumpCode(
        t,
        verify: (_) async =>
            throw const AuthException('Token has expired or is invalid'),
      );
      await t.enterText(codeInput, '000000');
      await t.tap(find.text('Verify'));
      await t.pump();
      expect(find.textContaining('wrong or has expired'), findsOneWidget);
    });

    testWidgets('resend waits, then sends a new code', (t) async {
      var resent = 0;
      await pumpCode(
        t,
        verify: (_) async {},
        resend: () async => resent++,
        resendAfter: const Duration(seconds: 2),
      );
      expect(find.text('Resend code in 2s'), findsOneWidget);
      await t.tap(find.text('Resend code in 2s'));
      expect(resent, 0);
      await t.pump(const Duration(seconds: 3));
      await t.tap(find.text('Resend code'));
      await t.pump();
      expect(resent, 1);
      expect(
        find.text('A new code was sent to rifat@example.com.'),
        findsOneWidget,
      );
    });
  });
}
