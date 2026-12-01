// lib/profile_fields.dart
//
// Customer profile: the choices, the "how complete is it" score and small
// formatting helpers. Pure functions (the screen is lib/customer/profile_screen.dart).

import 'common.dart';

/// Gender values stored in profiles.gender, with their labels.
const kGenders = {'male': 'Male', 'female': 'Female', 'other': 'Other'};

/// Blood groups stored in profiles.blood_group.
const kBloodGroups = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

/// The profile fields that count towards "complete".
const kProfileFields = [
  'full_name',
  'date_of_birth',
  'gender',
  'blood_group',
  'phone',
  'address',
  'permanent_address',
  'avatar_url',
];

bool _filled(Object? v) => v != null && '$v'.trim().isNotEmpty;

/// 0.0 – 1.0: the share of [kProfileFields] the customer has filled in.
double profileCompleteness(RowMap? profile) {
  if (profile == null) return 0;
  final done = kProfileFields.where((f) => _filled(profile[f])).length;
  return done / kProfileFields.length;
}

/// "75%" for the profile row on the Account screen.
String profileCompletenessLabel(RowMap? profile) =>
    '${(profileCompleteness(profile) * 100).round()}%';

/// "Male" for 'male'; null for anything unknown.
String? genderLabel(Object? value) => kGenders['$value'];

/// "RK" for "Rifat Khan", "R" for "Rifat", "" for nothing.
String profileInitials(String? name) {
  final parts = (name ?? '')
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '';
  if (parts.length == 1) return parts.first[0].toUpperCase();
  return (parts.first[0] + parts.last[0]).toUpperCase();
}

/// 2000-05-09 for the database's date column.
String profileIsoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "9 May 2000" from a date value, or '' when there is none.
String profileDate(Object? value) {
  final d = value == null ? null : DateTime.tryParse('$value');
  return d == null ? '' : '${d.day} ${_months[d.month - 1]} ${d.year}';
}

/// File extension of an uploaded photo ("jpg" when unknown).
String avatarExtension(String fileName) {
  final dot = fileName.lastIndexOf('.');
  if (dot == -1 || dot == fileName.length - 1) return 'jpg';
  final ext = fileName.substring(dot + 1).toLowerCase();
  return const {'jpg', 'jpeg', 'png', 'webp', 'gif', 'heic'}.contains(ext)
      ? ext
      : 'jpg';
}

String avatarMime(String ext) => switch (ext) {
  'png' => 'image/png',
  'webp' => 'image/webp',
  'gif' => 'image/gif',
  'heic' => 'image/heic',
  _ => 'image/jpeg',
};

/// Object path inside the avatars bucket from a public URL, or null.
String? avatarPathFromUrl(String? url) {
  if (url == null || url.isEmpty) return null;
  const marker = '/avatars/';
  final i = url.indexOf(marker);
  if (i == -1) return null;
  return Uri.decodeComponent(url.substring(i + marker.length).split('?').first);
}
