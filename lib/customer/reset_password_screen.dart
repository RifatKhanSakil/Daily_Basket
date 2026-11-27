// lib/customer/reset_password_screen.dart
//
// "Set a new password" — opened automatically when the user follows the
// password-reset link from their email (Supabase signs them in with a
// recovery session and emits AuthChangeEvent.passwordRecovery; see
// DailyBasketApp in main.dart). Same rules as sign-up: at least 8 characters.

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../common.dart';
import '../theme/app_theme.dart';
import '../widgets/widgets.dart';
import 'auth_screen.dart' show AuthMessage;

/// Returns an error message, or null when the pair is acceptable.
String? validateNewPassword(String? password) =>
    (password == null || password.length < 8)
    ? 'Password must be at least 8 characters'
    : null;

String? validatePasswordConfirmation(String? confirm, String password) =>
    confirm != password ? 'Passwords do not match' : null;

class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key, this.email, this.updatePassword});

  /// Shown in the subtitle when known.
  final String? email;

  /// Saves the new password. Defaults to Supabase `updateUser`; tests
  /// replace it.
  final Future<void> Function(String password)? updatePassword;

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;
  bool _done = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _defaultUpdate(String password) =>
      db.auth.updateUser(UserAttributes(password: password));

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await (widget.updatePassword ?? _defaultUpdate)(_password.text);
      if (mounted) setState(() => _done = true);
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _close() => Navigator.of(context).maybePop(_done);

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
              child: _done ? _success() : _form(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header({
    required String eyebrow,
    required String title,
    String? subtitle,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Center(child: AppLogo(full: true)),
      const SizedBox(height: 32),
      Text(eyebrow, style: AppText.eyebrow),
      const SizedBox(height: 6),
      Text(title, style: AppText.authTitle),
      if (subtitle != null) ...[
        const SizedBox(height: 6),
        Text(
          subtitle,
          style: AppText.body.copyWith(
            fontSize: 14,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    ],
  );

  Widget _form() {
    final email = widget.email;
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(
            eyebrow: 'ACCOUNT RECOVERY',
            title: 'Set a new password',
            subtitle: email == null || email.isEmpty
                ? 'Choose a new password for your Daily Basket account.'
                : 'Choose a new password for $email.',
          ),
          const SizedBox(height: 24),
          AppTextField(
            label: 'New password',
            controller: _password,
            hint: 'At least 8 characters',
            password: true,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.newPassword],
            validator: validateNewPassword,
          ),
          const SizedBox(height: 16),
          AppTextField(
            label: 'Confirm new password',
            controller: _confirm,
            hint: 'Type it again',
            password: true,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _saving ? null : _save(),
            validator: (v) => validatePasswordConfirmation(v, _password.text),
          ),
          if (_error != null) ...[
            const SizedBox(height: 14),
            AuthMessage(text: _error!, isError: true),
          ],
          const SizedBox(height: 20),
          PrimaryButton(
            label: 'Update password',
            loading: _saving,
            onPressed: _save,
          ),
          const SizedBox(height: 8),
          Center(
            child: TextButton(
              onPressed: _saving ? null : _close,
              child: Text(
                'Not now',
                style: AppText.body.copyWith(
                  fontSize: 14,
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

  Widget _success() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _header(
        eyebrow: 'ALL SET',
        title: 'Password updated',
        subtitle:
            'Your new password is saved and you are signed in. Use it the '
            'next time you sign in.',
      ),
      const SizedBox(height: 28),
      PrimaryButton(label: 'Continue shopping', onPressed: _close),
    ],
  );
}
