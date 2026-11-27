// lib/auth_providers.dart
//
// Which sign-in methods are switched on in the Supabase project
// (Authentication → Sign In / Providers). Read from Supabase's public
// /auth/v1/settings endpoint so the app can explain "not set up yet"
// instead of opening a broken page.

import 'dart:convert';

import 'package:http/http.dart' as http;

import 'supabase_config.dart';

class AuthProviders {
  const AuthProviders({
    required this.email,
    required this.phone,
    required this.google,
  });

  /// Parses the JSON returned by GET /auth/v1/settings.
  factory AuthProviders.fromSettings(Map<String, dynamic> json) {
    final external = (json['external'] as Map?) ?? const {};
    return AuthProviders(
      email: external['email'] == true,
      phone: external['phone'] == true,
      google: external['google'] == true,
    );
  }

  final bool email;
  final bool phone;
  final bool google;
}

AuthProviders? _cached;

/// Enabled sign-in methods, or null if they couldn't be read (offline):
/// callers then just try and show Supabase's own error.
Future<AuthProviders?> loadAuthProviders({http.Client? client}) async {
  if (_cached != null) return _cached;
  final c = client ?? http.Client();
  try {
    final res = await c
        .get(
          Uri.parse('$kSupabaseUrl/auth/v1/settings'),
          headers: {'apikey': kSupabaseAnonKey},
        )
        .timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) return null;
    return _cached = AuthProviders.fromSettings(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  } catch (_) {
    return null;
  } finally {
    if (client == null) c.close();
  }
}

/// Forgets the cached settings (e.g. after the admin enables a provider).
void clearAuthProvidersCache() => _cached = null;
