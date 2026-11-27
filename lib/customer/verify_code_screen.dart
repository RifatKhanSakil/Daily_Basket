// lib/customer/verify_code_screen.dart
//
// "Enter the code" — the 6-digit code Supabase sends by email or SMS.
// Works on any device (no need to open the email on the phone that has the
// app), which is why password reset and sign-up confirmation use it.
//  - Reset by email: the accepted code fires AuthChangeEvent.passwordRecovery,
//    and DailyBasketApp opens "Set a new password".
//  - Reset by phone: the code signs the user in, then this screen opens
//    "Set a new password" itself.
//  - Sign-up: the code confirms the account and signs the user in.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth_links.dart';
import '../common.dart';
import '../theme/app_theme.dart';
import '../widgets/widgets.dart';
import 'auth_screen.dart' show AuthMessage;
import 'reset_password_screen.dart';

enum CodePurpose { signUp, resetPassword }

/// Turns Supabase's wording into something a shopper understands.
String friendlyCodeError(Object e) {
  final msg = e is AuthException ? e.message : errorText(e);
  final m = msg.toLowerCase();
  if (m.contains('expired') || m.contains('invalid')) {
    return 'That code is wrong or has expired. Check the latest message or '
        'tap Resend code.';
  }
  return msg;
}

String? validateCode(String? v) {
  final s = (v ?? '').trim();
  if (!RegExp(r'^[0-9]{6,10}$').hasMatch(s)) {
    return 'Enter the code from the message (6 digits)';
  }
  return null;
}

class VerifyCodeScreen extends StatefulWidget {
  const VerifyCodeScreen({
    super.key,
    this.email,
    this.phone,
    required this.purpose,
    this.verify,
    this.resend,
    this.resendAfter = const Duration(seconds: 60),
  }) : assert(email != null || phone != null);

  final String? email;

  /// International format, e.g. +8801712345678.
  final String? phone;
  final CodePurpose purpose;

  /// Overrides for tests; default to the Supabase calls below.
  final Future<void> Function(String code)? verify;
  final Future<void> Function()? resend;
  final Duration resendAfter;

  @override
  State<VerifyCodeScreen> createState() => _VerifyCodeScreenState();
}

class _VerifyCodeScreenState extends State<VerifyCodeScreen> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _info;
  Timer? _timer;
  late int _wait = widget.resendAfter.inSeconds;

  bool get _byPhone => widget.phone != null;
  String get _target => widget.phone ?? widget.email!;

  @override
  void initState() {
    super.initState();
    _startCooldown();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _wait = widget.resendAfter.inSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _wait = _wait > 0 ? _wait - 1 : 0);
      if (_wait == 0) t.cancel();
    });
  }

  Future<void> _defaultVerify(String code) async {
    final type = _byPhone
        ? OtpType.sms
        : (widget.purpose == CodePurpose.resetPassword
              ? OtpType.recovery
              : OtpType.signup);
    await db.auth.verifyOTP(
      email: widget.email,
      phone: widget.phone,
      token: code,
      type: type,
    );
  }

  Future<void> _defaultResend() async {
    if (widget.purpose == CodePurpose.resetPassword) {
      if (_byPhone) {
        await db.auth.signInWithOtp(
          phone: widget.phone,
          shouldCreateUser: false,
        );
      } else {
        await db.auth.resetPasswordForEmail(
          widget.email!,
          redirectTo: authRedirectUrl(),
        );
      }
    } else {
      await db.auth.resend(
        type: _byPhone ? OtpType.sms : OtpType.signup,
        email: widget.email,
        phone: widget.phone,
      );
    }
  }

  Future<void> _verify() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await (widget.verify ?? _defaultVerify)(_code.text.trim());
      if (!mounted) return;
      _close();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyCodeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _close() {
    final nav = Navigator.of(context);
    final route = ModalRoute.of(context);
    if (widget.purpose == CodePurpose.resetPassword && _byPhone) {
      // Phone codes just sign in, so open "Set a new password" ourselves.
      nav.pushReplacement(
        MaterialPageRoute(builder: (_) => const ResetPasswordScreen()),
      );
      return;
    }
    // Email reset: the app opens "Set a new password" from the auth event,
    // possibly on top of this screen — so remove just this screen.
    if (route != null && !route.isCurrent) {
      nav.removeRoute(route);
    } else {
      nav.pop(true);
    }
  }

  Future<void> _resend() async {
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await (widget.resend ?? _defaultResend)();
      if (!mounted) return;
      setState(() => _info = 'A new code was sent to $_target.');
      _startCooldown();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyCodeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final resetting = widget.purpose == CodePurpose.resetPassword;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: RoundIconButton(
                        icon: Icons.chevron_left_rounded,
                        tooltip: 'Back',
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Center(child: AppLogo(full: true)),
                    const SizedBox(height: 32),
                    Text(
                      resetting ? 'RESET PASSWORD' : 'VERIFY YOUR ACCOUNT',
                      style: AppText.eyebrow,
                    ),
                    const SizedBox(height: 6),
                    Text('Enter the code', style: AppText.authTitle),
                    const SizedBox(height: 6),
                    Text(
                      'We sent a 6-digit code ${_byPhone ? 'by SMS' : 'by email'} '
                      'to $_target. It works on any device.',
                      style: AppText.body.copyWith(
                        fontSize: 14,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 24),
                    AppTextField(
                      label: 'Verification code',
                      controller: _code,
                      hint: '123456',
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(10),
                      ],
                      autofillHints: const [AutofillHints.oneTimeCode],
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _busy ? null : _verify(),
                      validator: validateCode,
                    ),
                    if (_error != null || _info != null) ...[
                      const SizedBox(height: 14),
                      AuthMessage(
                        text: _error ?? _info!,
                        isError: _error != null,
                      ),
                    ],
                    const SizedBox(height: 20),
                    PrimaryButton(
                      label: resetting ? 'Continue' : 'Verify',
                      loading: _busy,
                      onPressed: _verify,
                    ),
                    const SizedBox(height: 12),
                    Center(
                      child: TextButton(
                        onPressed: (_busy || _wait > 0) ? null : _resend,
                        child: Text(
                          _wait > 0
                              ? 'Resend code in ${_wait}s'
                              : 'Resend code',
                          style: AppText.body.copyWith(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: _wait > 0
                                ? AppColors.textHint
                                : AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
