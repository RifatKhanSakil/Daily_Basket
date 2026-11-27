// lib/auth_links.dart
//
// Where Supabase email links (password reset, sign-up confirmation) send the
// user back to.
//  - Android/iOS: a custom link address that opens the Daily Basket app
//    (registered in android/app/src/main/AndroidManifest.xml).
//  - Web: the address the app is currently running at.
// Both must be listed in Supabase → Authentication → URL Configuration →
// Redirect URLs, otherwise Supabase falls back to the project's Site URL.

import 'package:flutter/foundation.dart' show kIsWeb;

const String kAuthCallbackScheme = 'io.supabase.dailybasket';
const String kAuthCallbackHost = 'login-callback';

/// Mobile deep link: io.supabase.dailybasket://login-callback/
const String kMobileAuthRedirect = '$kAuthCallbackScheme://$kAuthCallbackHost/';

/// Redirect for email links sent from this device.
String authRedirectUrl({bool? isWeb, Uri? webBase}) {
  if (isWeb ?? kIsWeb) return (webBase ?? Uri.base).origin;
  return kMobileAuthRedirect;
}
