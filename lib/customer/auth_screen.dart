// lib/customer/auth_screen.dart
//
// Sign In / Create Account (spec §3.2) — one screen, toggled.
// Supabase email + password auth. Sign-up collects full name and phone
// (digits only, max 11); passwords need at least 8 characters.
// "Continue with Google" shows a "Coming soon" snackbar.

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth_links.dart';
import '../common.dart';
import '../theme/app_theme.dart';
import '../widgets/widgets.dart';

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, this.popOnSuccess = false, this.signUp = false});

  /// When pushed (e.g. from checkout), pop back with `true` after signing in.
  final bool popOnSuccess;

  /// Open on "Create Account" instead of "Sign In".
  final bool signUp;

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
  bool _loading = false;
  String? _error;
  String? _info;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  void _toggleMode() => setState(() {
    _isSignUp = !_isSignUp;
    _error = null;
    _info = null;
    _formKey.currentState?.reset();
  });

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });

    try {
      final email = _emailCtrl.text.trim();
      final password = _passwordCtrl.text;
      Session? session;

      if (_isSignUp) {
        final res = await db.auth.signUp(
          email: email,
          password: password,
          emailRedirectTo: authRedirectUrl(),
          data: {
            'full_name': _nameCtrl.text.trim(),
            'phone': _phoneCtrl.text.trim(),
          },
        );
        session = res.session;
        if (session == null) {
          setState(() {
            _info =
                'Account created! Check $email for a confirmation link, '
                'then sign in.';
            _isSignUp = false;
          });
          return;
        }
      } else {
        final res = await db.auth.signInWithPassword(
          email: email,
          password: password,
        );
        session = res.session;
      }
      if (session != null && mounted && widget.popOnSuccess) {
        Navigator.of(context).pop(true);
      }
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _forgotPassword() async {
    final email = _emailCtrl.text.trim();
    if (!_emailPattern.hasMatch(email)) {
      setState(() {
        _info = null;
        _error = 'Enter your email address above, then tap Forgot Password?';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await db.auth.resetPasswordForEmail(email, redirectTo: authRedirectUrl());
      if (mounted) {
        setState(
          () => _info =
              'Password reset link sent to $email. Open it on this device '
              'to set a new password.',
        );
      }
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _google() => toast(context, 'Google sign-in is coming soon.');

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
                      const SizedBox(height: 24),
                      ..._fields(),
                      if (_error != null || _info != null) ...[
                        const SizedBox(height: 14),
                        AuthMessage(
                          text: _error ?? _info!,
                          isError: _error != null,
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
        AppTextField(
          label: 'Phone',
          controller: _phoneCtrl,
          hint: '01XXXXXXXXX',
          keyboardType: TextInputType.phone,
          inputFormatters: kPhoneFormatters,
          maxLength: 11,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.telephoneNumber],
          validator: validatePhone,
        ),
        gap,
      ],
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
