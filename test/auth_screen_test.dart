// Sign In / Create Account screen. Only behaviour that runs before any
// Supabase call is tested here (validation, toggles, provider checks).

import 'package:daily_basket/auth_providers.dart';
import 'package:daily_basket/customer/auth_screen.dart';
import 'package:daily_basket/theme/app_theme.dart';
import 'package:daily_basket/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _allOff = AuthProviders(email: true, phone: false, google: false);

Future<void> pumpAuth(
  WidgetTester t, {
  bool signUp = false,
  AuthProviders? providers = _allOff,
}) async {
  t.view.physicalSize = const Size(520, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: AuthScreen(signUp: signUp, loadProviders: () async => providers),
    ),
  );
  await t.pump();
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

Finder get phoneInput => find.descendant(
  of: find.byType(PhoneField),
  matching: find.byType(EditableText),
);

Future<void> tapText(WidgetTester t, String text) async {
  final f = find.text(text).last;
  await t.ensureVisible(f);
  await t.tap(f);
  await t.pump();
}

void main() {
  testWidgets('sign-in starts on email with Forgot Password', (t) async {
    await pumpAuth(t);
    expect(find.text('WELCOME BACK'), findsOneWidget);
    expect(find.text('Sign in to continue'), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Mobile number'), findsOneWidget);
    expect(find.text('Email address'), findsOneWidget);
    expect(find.byType(PhoneField), findsNothing);
    expect(find.text('Forgot Password?'), findsOneWidget);
  });

  testWidgets('switching to Mobile number shows the country-code field', (
    t,
  ) async {
    await pumpAuth(t, providers: null);
    await tapText(t, 'Mobile number');
    expect(find.byType(PhoneField), findsOneWidget);
    expect(find.text('+880'), findsOneWidget); // Bangladesh by default
    expect(find.text('Email address'), findsNothing);
  });

  testWidgets('footer link switches to Create Account and back', (t) async {
    await pumpAuth(t);
    await tapText(t, 'Create Account');
    expect(find.text('JOIN DAILY BASKET'), findsOneWidget);
    expect(find.text('Create your account'), findsOneWidget);
    expect(find.text('Full name'), findsOneWidget);
    expect(find.text('Forgot Password?'), findsNothing);

    await tapText(t, 'Sign In');
    expect(find.text('Sign in to continue'), findsOneWidget);
  });

  testWidgets('email sign-up validates before calling Supabase', (t) async {
    await pumpAuth(t, signUp: true);
    await tapText(t, 'Create Account');
    expect(find.text('Enter your full name'), findsOneWidget);
    expect(find.text('Enter a valid email address'), findsOneWidget);
    expect(find.text('Password must be at least 8 characters'), findsOneWidget);
  });

  testWidgets('mobile sign-up validates the number', (t) async {
    await pumpAuth(t, signUp: true, providers: null);
    await tapText(t, 'Mobile number');
    await tapText(t, 'Create Account');
    expect(find.text('Mobile number is required'), findsOneWidget);

    await t.enterText(phoneInput, '01712');
    await tapText(t, 'Create Account');
    expect(find.textContaining('valid Bangladesh number'), findsOneWidget);
  });

  testWidgets('mobile field keeps digits only, at most 11', (t) async {
    await pumpAuth(t, signUp: true, providers: null);
    await tapText(t, 'Mobile number');
    await t.enterText(phoneInput, '017-1234abc5678999');
    await t.pump();
    expect(t.widget<EditableText>(phoneInput).controller.text, '01712345678');
  });

  testWidgets('mobile number shows a notice when not set up yet', (t) async {
    await pumpAuth(t); // phone: false
    await tapText(t, 'Mobile number');
    expect(find.text(kPhoneUnavailable), findsOneWidget);
  });

  testWidgets('Forgot Password asks for an email first', (t) async {
    await pumpAuth(t);
    await tapText(t, 'Forgot Password?');
    expect(
      find.text('Enter your email address above, then tap Forgot Password?'),
      findsOneWidget,
    );
  });

  testWidgets('Forgot Password with a mobile number needs the number', (
    t,
  ) async {
    await pumpAuth(t, providers: null);
    await tapText(t, 'Mobile number');
    await tapText(t, 'Forgot Password?');
    expect(
      find.text('Enter your mobile number above, then tap Forgot Password?'),
      findsOneWidget,
    );
  });

  testWidgets('Google explains when it is not set up yet', (t) async {
    await pumpAuth(t); // google: false
    await tapText(t, 'Continue with Google');
    expect(find.text(kGoogleUnavailable), findsOneWidget);
  });

  group('friendlyAuthError', () {
    test('wrong credentials', () {
      const e = AuthException('Invalid login credentials');
      expect(
        friendlyAuthError(e, method: AuthMethod.email),
        'Wrong email or password.',
      );
      expect(
        friendlyAuthError(e, method: AuthMethod.phone),
        'Wrong mobile number or password.',
      );
    });
    test('existing account', () {
      expect(
        friendlyAuthError(
          const AuthException('User already registered'),
          method: AuthMethod.email,
        ),
        contains('already exists'),
      );
    });
    test('phone provider switched off', () {
      expect(
        friendlyAuthError(
          const AuthException('Phone signups are disabled'),
          method: AuthMethod.phone,
        ),
        kPhoneUnavailable,
      );
    });
    test('other messages pass through', () {
      expect(
        friendlyAuthError(
          const AuthException('Email rate limit exceeded'),
          method: AuthMethod.email,
        ),
        'Email rate limit exceeded',
      );
    });
  });
}
