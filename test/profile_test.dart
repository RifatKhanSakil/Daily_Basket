// Customer profile: completeness, formatting helpers and the edit screen.

import 'package:daily_basket/customer/profile_screen.dart';
import 'package:daily_basket/customer/store_controller.dart';
import 'package:daily_basket/profile_fields.dart';
import 'package:daily_basket/theme/app_theme.dart';
import 'package:daily_basket/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('profile helpers', () {
    test('completeness counts the filled fields', () {
      expect(profileCompleteness(null), 0);
      expect(profileCompleteness({'full_name': 'Rifat'}), 1 / 8);
      expect(
        profileCompleteness({
          'full_name': 'Rifat',
          'date_of_birth': '2000-05-09',
          'gender': 'male',
          'blood_group': 'O+',
          'phone': '01712345678',
          'address': 'Dhaka',
          'permanent_address': 'Cumilla',
          'avatar_url': 'https://x/y.jpg',
        }),
        1,
      );
      // blank strings do not count
      expect(profileCompleteness({'full_name': '  ', 'phone': ''}), 0);
      expect(profileCompletenessLabel({'full_name': 'A', 'phone': '1'}), '25%');
    });

    test('initials, dates and labels', () {
      expect(profileInitials('Rifat Khan Sakil'), 'RS');
      expect(profileInitials('rifat'), 'R');
      expect(profileInitials('  '), '');
      expect(profileInitials(null), '');
      expect(profileDate('2000-05-09'), '9 May 2000');
      expect(profileDate(null), '');
      expect(profileIsoDate(DateTime(2000, 5, 9)), '2000-05-09');
      expect(genderLabel('female'), 'Female');
      expect(genderLabel('x'), isNull);
    });

    test('there are eight blood groups and three genders', () {
      expect(kBloodGroups.length, 8);
      expect(kBloodGroups, containsAll(['A+', 'O-', 'AB+']));
      expect(kGenders.keys, ['male', 'female', 'other']);
    });

    test('photo helpers', () {
      expect(avatarExtension('me.PNG'), 'png');
      expect(avatarExtension('me'), 'jpg');
      expect(avatarExtension('me.exe'), 'jpg');
      expect(avatarMime('png'), 'image/png');
      expect(avatarMime('jpg'), 'image/jpeg');
      expect(
        avatarPathFromUrl(
          'https://x.supabase.co/storage/v1/object/public/avatars/u1/avatar-1.jpg?t=1',
        ),
        'u1/avatar-1.jpg',
      );
      expect(avatarPathFromUrl('https://elsewhere/pic.jpg'), isNull);
      expect(avatarPathFromUrl(null), isNull);
    });
  });

  group('profile screen', () {
    setUp(() {
      store.profile = {
        'id': 'u1',
        'full_name': 'Rifat Khan',
        'phone': '01712345678',
        'address': 'Basundhara R/A, Dhaka',
        'permanent_address': 'Cumilla',
        'date_of_birth': '2000-05-09',
        'gender': 'male',
        'blood_group': 'O+',
      };
    });
    tearDown(() => store.profile = null);

    Future<void> open(WidgetTester t) async {
      t.view.physicalSize = const Size(800, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(theme: buildAppTheme(), home: const ProfileScreen()),
      );
    }

    testWidgets('shows the saved details', (t) async {
      await open(t);
      expect(find.text('Rifat Khan'), findsOneWidget);
      expect(find.text('9 May 2000'), findsOneWidget);
      expect(find.text('01712345678'), findsOneWidget);
      expect(find.text('Basundhara R/A, Dhaka'), findsOneWidget);
      expect(find.text('Cumilla'), findsOneWidget);
      expect(find.text('O+'), findsOneWidget);
      expect(find.text('Male'), findsOneWidget);
      expect(find.byType(UserAvatar), findsOneWidget);
      expect(find.text('Change profile picture'), findsOneWidget);
    });

    testWidgets('"same address" hides the permanent address field', (t) async {
      await open(t);
      expect(find.text('Permanent address'), findsOneWidget);
      await t.tap(find.text('Permanent address is the same'));
      await t.pump();
      expect(find.text('Permanent address'), findsNothing);
    });

    testWidgets('a missing name or phone blocks saving', (t) async {
      await open(t);
      await t.enterText(find.widgetWithText(TextFormField, 'Rifat Khan'), '');
      await t.enterText(find.widgetWithText(TextFormField, '01712345678'), '');
      await t.tap(find.text('Save profile'));
      await t.pump();
      expect(find.text('Enter your full name'), findsOneWidget);
      expect(find.text('Phone number is required'), findsOneWidget);
    });
  });
}
