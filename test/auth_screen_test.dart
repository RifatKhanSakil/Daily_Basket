// Sign In / Create Account screen. Only behaviour that runs before any
// Supabase call is tested here (validation, toggling, input rules).

import 'package:daily_basket/customer/auth_screen.dart';
import 'package:daily_basket/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> pumpAuth(WidgetTester t, {bool signUp = false}) async {
  t.view.physicalSize = const Size(520, 2200);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: AuthScreen(signUp: signUp),
    ),
  );
  await t.pump();
}

Finder field(String label) => find.ancestor(
  of: find.text(label),
  matching: find.byWidgetPredicate(
    (w) => w.runtimeType.toString() == 'AppTextField',
  ),
);

Future<void> tapPrimary(WidgetTester t, String label) async {
  final button = find.text(label).last;
  await t.ensureVisible(button);
  await t.tap(button);
  await t.pump();
}

void main() {
  testWidgets('sign-in mode shows email, password and Forgot Password', (
    t,
  ) async {
    await pumpAuth(t);
    expect(find.text('WELCOME BACK'), findsOneWidget);
    expect(find.text('Sign in to continue'), findsOneWidget);
    expect(find.text('Email address'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Forgot Password?'), findsOneWidget);
    expect(find.text('Full name'), findsNothing);
    expect(find.text('Phone'), findsNothing);
  });

  testWidgets('footer link switches to Create Account and back', (t) async {
    await pumpAuth(t);
    await t.tap(find.text('Create Account'));
    await t.pump();
    expect(find.text('JOIN DAILY BASKET'), findsOneWidget);
    expect(find.text('Create your account'), findsOneWidget);
    expect(find.text('Full name'), findsOneWidget);
    expect(find.text('Phone'), findsOneWidget);
    expect(find.text('Forgot Password?'), findsNothing);

    await t.ensureVisible(find.text('Sign In'));
    await t.tap(find.text('Sign In'));
    await t.pump();
    expect(find.text('Sign in to continue'), findsOneWidget);
  });

  testWidgets('sign-up validates every field before calling Supabase', (
    t,
  ) async {
    await pumpAuth(t, signUp: true);
    await tapPrimary(t, 'Create Account');
    expect(find.text('Enter your full name'), findsOneWidget);
    expect(find.text('Phone number is required'), findsOneWidget);
    expect(find.text('Enter a valid email address'), findsOneWidget);
    expect(find.text('Password must be at least 8 characters'), findsOneWidget);
  });

  testWidgets('password needs at least 8 characters', (t) async {
    await pumpAuth(t);
    await t.enterText(
      find.descendant(
        of: field('Email address'),
        matching: find.byType(EditableText),
      ),
      'rifat@example.com',
    );
    await t.enterText(
      find.descendant(
        of: field('Password'),
        matching: find.byType(EditableText),
      ),
      'short',
    );
    await tapPrimary(t, 'Sign In');
    expect(find.text('Enter a valid email address'), findsNothing);
    expect(find.text('Password must be at least 8 characters'), findsOneWidget);
  });

  testWidgets('phone field keeps digits only, at most 11', (t) async {
    await pumpAuth(t, signUp: true);
    final phone = find.descendant(
      of: field('Phone'),
      matching: find.byType(EditableText),
    );
    await t.enterText(phone, '017-1234abc5678999');
    await t.pump();
    expect(t.widget<EditableText>(phone).controller.text, '01712345678');
  });

  testWidgets('Forgot Password asks for an email first', (t) async {
    await pumpAuth(t);
    await t.tap(find.text('Forgot Password?'));
    await t.pump();
    expect(
      find.text('Enter your email address above, then tap Forgot Password?'),
      findsOneWidget,
    );
  });

  testWidgets('Continue with Google says it is coming soon', (t) async {
    await pumpAuth(t);
    await t.ensureVisible(find.text('Continue with Google'));
    await t.tap(find.text('Continue with Google'));
    await t.pump();
    expect(find.text('Google sign-in is coming soon.'), findsOneWidget);
  });
}
