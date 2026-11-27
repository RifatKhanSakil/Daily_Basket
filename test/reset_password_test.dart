// Forgot Password, second half: the email link's redirect address and the
// "Set a new password" screen.

import 'package:daily_basket/auth_links.dart';
import 'package:daily_basket/customer/reset_password_screen.dart';
import 'package:daily_basket/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> pumpReset(
  WidgetTester t, {
  Future<void> Function(String)? update,
  String? email = 'rifat@example.com',
}) async {
  t.view.physicalSize = const Size(520, 1800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: ResetPasswordScreen(email: email, updatePassword: update),
    ),
  );
}

Finder input(String label) => find.descendant(
  of: find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == 'AppTextField',
    ),
  ),
  matching: find.byType(EditableText),
);

Future<void> submit(WidgetTester t) async {
  await t.tap(find.text('Update password'));
  await t.pump();
}

void main() {
  group('authRedirectUrl', () {
    test('mobile links open the app', () {
      expect(authRedirectUrl(isWeb: false), kMobileAuthRedirect);
      expect(kMobileAuthRedirect, 'io.supabase.dailybasket://login-callback/');
    });
    test('web links return to the site the app runs on', () {
      expect(
        authRedirectUrl(
          isWeb: true,
          webBase: Uri.parse('http://localhost:5000/#/home?x=1'),
        ),
        'http://localhost:5000',
      );
    });
  });

  group('password rules', () {
    test('new password needs at least 8 characters', () {
      expect(validateNewPassword(null), isNotNull);
      expect(validateNewPassword('1234567'), isNotNull);
      expect(validateNewPassword('12345678'), isNull);
    });
    test('confirmation must match', () {
      expect(validatePasswordConfirmation('abcdefgh', 'abcdefgh'), isNull);
      expect(
        validatePasswordConfirmation('abcdefgx', 'abcdefgh'),
        'Passwords do not match',
      );
    });
  });

  group('ResetPasswordScreen', () {
    testWidgets('shows the account email', (t) async {
      await pumpReset(t);
      expect(find.text('Set a new password'), findsOneWidget);
      expect(
        find.text('Choose a new password for rifat@example.com.'),
        findsOneWidget,
      );
    });

    testWidgets('validates before saving', (t) async {
      var calls = 0;
      await pumpReset(t, update: (_) async => calls++);

      await submit(t);
      expect(
        find.text('Password must be at least 8 characters'),
        findsOneWidget,
      );

      await t.enterText(input('New password'), 'newpass123');
      await t.enterText(input('Confirm new password'), 'newpass124');
      await submit(t);
      expect(find.text('Passwords do not match'), findsOneWidget);
      expect(calls, 0);
    });

    testWidgets('saves the new password and shows success', (t) async {
      String? saved;
      await pumpReset(t, update: (p) async => saved = p);
      await t.enterText(input('New password'), 'newpass123');
      await t.enterText(input('Confirm new password'), 'newpass123');
      await submit(t);
      await t.pump();
      expect(saved, 'newpass123');
      expect(find.text('Password updated'), findsOneWidget);
      expect(find.text('Continue shopping'), findsOneWidget);
    });

    testWidgets('shows the Supabase error when saving fails', (t) async {
      await pumpReset(
        t,
        update: (_) async => throw const AuthException(
          'New password should be different from the old password.',
        ),
      );
      await t.enterText(input('New password'), 'oldpass123');
      await t.enterText(input('Confirm new password'), 'oldpass123');
      await submit(t);
      await t.pump();
      expect(
        find.text('New password should be different from the old password.'),
        findsOneWidget,
      );
      expect(find.text('Password updated'), findsNothing);
    });
  });
}
