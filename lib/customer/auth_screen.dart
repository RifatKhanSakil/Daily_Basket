// lib/customer/auth_screen.dart
//
// Sign In / Create Account (spec §3.2) — one screen, toggled.
//  - Email or mobile number (with country code) + password.
//  - Create Account: full name, email OR mobile number, password (min 8).
//  - Forgot Password?: a 6-digit code by email/SMS (works on any device),
//    then "Set a new password".
//  - Continue with Google (Supabase OAuth; comes back via the app link).
// Methods that aren't switched on in Supabase show a clear message.

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth_links.dart';
import '../auth_providers.dart';
import '../common.dart';
import '../theme/app_theme.dart';
import '../widgets/widgets.dart';
import 'verify_code_screen.dart';

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

enum AuthMethod { email, phone }

const String kPhoneUnavailable =
    "Signing in with a mobile number isn't available yet. Please use your "
    'email for now.';
const String kGoogleUnavailable =
    "Google sign-in isn't set up yet. Please use your email for now.";

/// Supabase's sign-in errors in shopper-friendly words.
String friendlyAuthError(Object e, {required AuthMethod method}) {
  final msg = e is AuthException ? e.message : errorText(e);
  final m = msg.toLowerCase();
  if (m.contains('invalid login credentials')) {
    return method == AuthMethod.phone
        ? 'Wrong mobile number or password.'
        : 'Wrong email or password.';
  }
  if (m.contains('already registered') || m.contains('already exists')) {
    return method == AuthMethod.phone
        ? 'An account with this mobile number already exists. Sign in instead.'
        : 'An account with this email already exists. Sign in instead.';
  }
  if (m.contains('phone') &&
      (m.contains('disabled') ||
          m.contains('provider') ||
          m.contains('not enabled'))) {
    return kPhoneUnavailable;
  }
  if (m.contains('provider is not enabled') ||
      m.contains('unsupported provider')) {
    return kGoogleUnavailable;
  }
  return msg;
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    this.popOnSuccess = false,
    this.signUp = false,
    this.loadProviders,
  });

  /// When pushed (e.g. from checkout), close after signing in.
  final bool popOnSuccess;

  /// Open on "Create Account" instead of "Sign In".
  final bool signUp;

  /// Reads which sign-in methods are enabled (tests replace it).
  final Future<AuthProviders?> Function()? loadProviders;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();

  late bool _isSignUp = widget.signUp;
  AuthMethod _method = AuthMethod.email;
  Country _country = kDefaultCountry;
  AuthProviders? _providers;
  bool _loading = false;
  bool _closed = false;
  String? _error;
  String? _info;
  StreamSubscription<AuthState>? _authSub;

  bool get _byPhone => _method == AuthMethod.phone;
  bool get _phoneOff => _byPhone && _providers?.phone == false;

  @override
  void initState() {
    super.initState();
    (widget.loadProviders ?? loadAuthProviders)().then((p) {
      if (mounted) setState(() => _providers = p);
    });
    // Close as soon as the user is signed in by any route (password, code,
    // Google). Skipped in widget tests, where Supabase isn't initialised.
    try {
      final wasSignedIn = db.auth.currentUser != null;
      _authSub = db.auth.onAuthStateChange.listen((s) {
        final signedIn =
            s.event == AuthChangeEvent.signedIn ||
            s.event == AuthChangeEvent.passwordRecovery;
        if (signedIn && s.session != null && !wasSignedIn) _closeSignedIn();
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  void _closeSignedIn() {
    if (!widget.popOnSuccess || _closed || !mounted) return;
    _closed = true;
    final route = ModalRoute.of(context);
    final nav = Navigator.of(context);
    if (route != null && !route.isCurrent) {
      nav.removeRoute(route); // e.g. "Set a new password" is on top
    } else {
      nav.maybePop(true);
    }
  }

  void _toggleMode() => setState(() {
    _isSignUp = !_isSignUp;
    _error = null;
    _info = null;
    _formKey.currentState?.reset();
  });

  void _setMethod(AuthMethod m) => setState(() {
    _method = m;
    _error = null;
    _info = null;
  });

  String get _e164 => e164Phone(_country, _phoneCtrl.text);

  void _fail(Object e) {
    if (mounted) setState(() => _error = friendlyAuthError(e, method: _method));
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_phoneOff) {
      setState(() => _error = kPhoneUnavailable);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });

    try {
      final password = _passwordCtrl.text;
      if (_isSignUp) {
        final name = _nameCtrl.text.trim();
        final res = _byPhone
            ? await db.auth.signUp(
                phone: _e164,
                password: password,
                data: {
                  'full_name': name,
                  'phone': localPhoneDigits(_country, _phoneCtrl.text),
                },
              )
            : await db.auth.signUp(
                email: _emailCtrl.text.trim(),
                password: password,
                emailRedirectTo: authRedirectUrl(),
                data: {'full_name': name},
              );
        if (res.session == null && mounted) {
          // Account needs confirming: enter the code we just sent.
          setState(() => _loading = false);
          final ok = await Navigator.of(context).push<bool>(
            MaterialPageRoute(
              builder: (_) => VerifyCodeScreen(
                email: _byPhone ? null : _emailCtrl.text.trim(),
                phone: _byPhone ? _e164 : null,
                purpose: CodePurpose.signUp,
              ),
            ),
          );
          if (ok == true) _closeSignedIn();
          return;
        }
      } else if (_byPhone) {
        await db.auth.signInWithPassword(phone: _e164, password: password);
      } else {
        await db.auth.signInWithPassword(
          email: _emailCtrl.text.trim(),
          password: password,
        );
      }
      _closeSignedIn();
    } catch (e) {
      _fail(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _forgotPassword() async {
    String? problem;
    if (_byPhone) {
      if (validatePhoneFor(_country, _phoneCtrl.text) != null) {
        problem = 'Enter your mobile number above, then tap Forgot Password?';
      } else if (_phoneOff) {
        problem = kPhoneUnavailable;
      }
    } else if (!_emailPattern.hasMatch(_emailCtrl.text.trim())) {
      problem = 'Enter your email address above, then tap Forgot Password?';
    }
    if (problem != null) {
      setState(() {
        _info = null;
        _error = problem;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });
    try {
      final email = _emailCtrl.text.trim();
      if (_byPhone) {
        await db.auth.signInWithOtp(phone: _e164, shouldCreateUser: false);
      } else {
        await db.auth.resetPasswordForEmail(
          email,
          redirectTo: authRedirectUrl(),
        );
      }
      if (!mounted) return;
      setState(() => _loading = false);
      await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => VerifyCodeScreen(
            email: _byPhone ? null : email,
            phone: _byPhone ? _e164 : null,
            purpose: CodePurpose.resetPassword,
          ),
        ),
      );
    } catch (e) {
      _fail(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _google() async {
    if (_providers?.google == false) {
      setState(() {
        _info = null;
        _error = kGoogleUnavailable;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });
    try {
      // Opens Google in the browser; Supabase brings the user back through
      // the app link and the sign-in listener above closes this screen.
      await db.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: authRedirectUrl(),
        authScreenLaunchMode: kIsWeb
            ? LaunchMode.platformDefault
            : LaunchMode.externalApplication,
      );
    } catch (e) {
      _fail(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: AutofillGroup(
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _topRow(),
                      const SizedBox(height: 28),
                      const _Hero(),
                      const SizedBox(height: 28),
                      _intro(),
                      const SizedBox(height: 20),
                      _methodSwitch(),
                      const SizedBox(height: 20),
                      ..._fields(),
                      if (_error != null || _info != null) ...[
                        const SizedBox(height: 14),
                        AuthMessage(
                          text: _error ?? _info!,
                          isError: _error != null,
                        ),
                      ] else if (_phoneOff) ...[
                        const SizedBox(height: 14),
                        const AuthMessage(
                          text: kPhoneUnavailable,
                          isError: true,
                        ),
                      ],
                      const SizedBox(height: 20),
                      PrimaryButton(
                        label: _isSignUp ? 'Create Account' : 'Sign In',
                        loading: _loading,
                        onPressed: _submit,
                      ),
                      const _OrDivider(),
                      AppOutlineButton(
                        label: 'Continue with Google',
                        leading: const _GoogleBadge(),
                        onPressed: _loading ? null : _google,
                      ),
                      const SizedBox(height: 24),
                      _footer(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // 1. Back button + centered full logo
  Widget _topRow() => SizedBox(
    height: 48,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: RoundIconButton(
            icon: Icons.chevron_left_rounded,
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ),
        const AppLogo(full: true),
      ],
    ),
  );

  // 3. Eyebrow, title, subtitle
  Widget _intro() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        _isSignUp ? 'JOIN DAILY BASKET' : 'WELCOME BACK',
        style: AppText.eyebrow,
      ),
      const SizedBox(height: 6),
      Text(
        _isSignUp ? 'Create your account' : 'Sign in to continue',
        style: AppText.authTitle,
      ),
      const SizedBox(height: 6),
      Text(
        _isSignUp
            ? 'Fresh groceries are only a few taps away.'
            : 'Your daily essentials, delivered with care.',
        style: AppText.body.copyWith(
          fontSize: 14,
          color: AppColors.textSecondary,
        ),
      ),
    ],
  );

  // Email or mobile number
  Widget _methodSwitch() => Row(
    children: [
      Expanded(
        child: _MethodTab(
          icon: Icons.mail_outline_rounded,
          label: 'Email',
          selected: !_byPhone,
          onTap: () => _setMethod(AuthMethod.email),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: _MethodTab(
          icon: Icons.smartphone_rounded,
          label: 'Mobile number',
          selected: _byPhone,
          onTap: () => _setMethod(AuthMethod.phone),
        ),
      ),
    ],
  );

  // 4. Form fields (16 between)
  List<Widget> _fields() {
    const gap = SizedBox(height: 16);
    return [
      if (_isSignUp) ...[
        AppTextField(
          label: 'Full name',
          controller: _nameCtrl,
          hint: 'Your full name',
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.name],
          validator: (v) =>
              (v == null || v.trim().isEmpty) ? 'Enter your full name' : null,
        ),
        gap,
      ],
      if (_byPhone)
        PhoneField(
          controller: _phoneCtrl,
          country: _country,
          onCountryChanged: (c) => setState(() => _country = c),
          textInputAction: TextInputAction.next,
        )
      else
        AppTextField(
          label: 'Email address',
          controller: _emailCtrl,
          hint: 'name@example.com',
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.email],
          validator: (v) => _emailPattern.hasMatch(v?.trim() ?? '')
              ? null
              : 'Enter a valid email address',
        ),
      gap,
      AppTextField(
        label: 'Password',
        controller: _passwordCtrl,
        hint: _isSignUp ? 'At least 8 characters' : 'Enter your password',
        password: true,
        textInputAction: TextInputAction.done,
        autofillHints: [
          _isSignUp ? AutofillHints.newPassword : AutofillHints.password,
        ],
        onFieldSubmitted: (_) => _loading ? null : _submit(),
        validator: (v) => (v == null || v.length < 8)
            ? 'Password must be at least 8 characters'
            : null,
      ),
      if (!_isSignUp)
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: _loading ? null : _forgotPassword,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.primary,
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            ),
            child: Text(
              'Forgot Password?',
              style: AppText.body.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ),
        ),
    ];
  }

  // 7. Footer toggle
  Widget _footer() {
    final base = AppText.body.copyWith(fontSize: 14, color: AppColors.textBody);
    return Center(
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            _isSignUp ? 'Already have an account? ' : 'New to Daily Basket? ',
            style: base,
          ),
          InkWell(
            onTap: _loading ? null : _toggleMode,
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
              child: Text(
                _isSignUp ? 'Sign In' : 'Create Account',
                style: base.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// 2. Hero image with primary gradient and caption
class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(30),
      child: SizedBox(
        height: 176,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const NetImage(
              AppImages.authHero,
              background: AppColors.authHero,
              fallbackIcon: Icons.eco_outlined,
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppColors.primary.withValues(alpha: 0.7),
                    AppColors.primary.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 20,
              bottom: 20,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 150),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Freshness, every day.',
                      style: AppText.screenTitle.copyWith(
                        color: AppColors.surface,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Quality groceries across Dhaka.',
                      style: AppText.body.copyWith(
                        fontSize: 11,
                        color: AppColors.surface.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OrDivider extends StatelessWidget {
  const _OrDivider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Row(
        children: [
          const Expanded(child: Divider(color: AppColors.divider)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              'OR CONTINUE WITH',
              style: AppText.body.copyWith(
                fontSize: 11,
                color: AppColors.textHint,
              ),
            ),
          ),
          const Expanded(child: Divider(color: AppColors.divider)),
        ],
      ),
    );
  }
}

class _GoogleBadge extends StatelessWidget {
  const _GoogleBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        shape: BoxShape.circle,
        boxShadow: AppShadows.search,
      ),
      child: Text(
        'G',
        style: AppText.body.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w800,
          color: AppColors.google,
        ),
      ),
    );
  }
}

/// One half of the Email / Mobile number switch.
class _MethodTab extends StatelessWidget {
  const _MethodTab({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.small);
    final fg = selected ? AppColors.surface : AppColors.textPrimary;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.primary : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: selected ? AppColors.primary : AppColors.inputBorder,
          ),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: SizedBox(
            height: 44,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18, color: fg),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: AppText.body.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Error / success box used by the sign-in and reset-password screens.
class AuthMessage extends StatelessWidget {
  const AuthMessage({super.key, required this.text, required this.isError});

  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final color = isError
        ? Theme.of(context).colorScheme.error
        : AppColors.brandGreen;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isError
            ? Theme.of(context).colorScheme.errorContainer
            : AppColors.mintLight,
        borderRadius: BorderRadius.circular(AppRadius.small),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isError ? Icons.error_outline_rounded : Icons.check_circle_outline,
            size: 18,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: AppText.body.copyWith(fontSize: 12.5, color: color),
            ),
          ),
        ],
      ),
    );
  }
}
