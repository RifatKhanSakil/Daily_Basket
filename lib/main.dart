import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_dashboard.dart';
import 'common.dart';
import 'customer_storefront.dart';
import 'inventory_manager_dashboard.dart';

const String kSupabaseUrl = 'https://ecvxnlxyyfanysmksvcn.supabase.co';
const String kSupabaseAnonKey =
    'sb_publishable_fHwbP74gi5UxrSFNoLSWkw_ctoD3K0K';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: kSupabaseUrl, publishableKey: kSupabaseAnonKey);
  runApp(const DailyBasketApp());
}

class DailyBasketApp extends StatelessWidget {
  const DailyBasketApp({super.key, this.home});

  /// Overridable for tests.
  final Widget? home;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Daily Basket',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF2E7D32),
        useMaterial3: true,
        inputDecorationTheme: const InputDecorationTheme(isDense: true),
      ),
      home: home ?? const AuthGate(),
    );
  }
}

/// Guests see the storefront; signed-in users are routed by role.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: db.auth.onAuthStateChange,
      builder: (context, _) {
        final user = db.auth.currentUser;
        if (user == null) return const CustomerStorefrontScreen();
        return RoleRouterScreen(key: ValueKey(user.id));
      },
    );
  }
}

class RoleRouterScreen extends StatefulWidget {
  const RoleRouterScreen({super.key});

  @override
  State<RoleRouterScreen> createState() => _RoleRouterScreenState();
}

class _RoleRouterScreenState extends State<RoleRouterScreen> {
  late Future<String> _role = _fetchRole();

  Future<String> _fetchRole() async {
    final userId = db.auth.currentUser?.id;
    if (userId == null) return 'customer';
    final data = await db
        .from('profiles')
        .select('role')
        .eq('id', userId)
        .maybeSingle();
    return (data?['role'] as String?) ?? 'customer';
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: _role,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return Scaffold(
            body: ErrorView(
              message: errorText(snapshot.error!),
              onRetry: () => setState(() => _role = _fetchRole()),
            ),
          );
        }
        switch (snapshot.data) {
          case 'admin':
            return const AdminDashboardScreen();
          case 'inventory_manager':
            return const InventoryManagerDashboardScreen();
          default:
            return const CustomerStorefrontScreen();
        }
      },
    );
  }
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, this.popOnSuccess = false});

  /// When pushed from checkout, pop back with `true` after signing in.
  final bool popOnSuccess;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();

  bool _isSignUp = false;
  bool _loading = false;
  bool _obscure = true;
  String? _error;
  String? _info;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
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
          data: {
            'full_name': _nameCtrl.text.trim(),
            'phone': _phoneCtrl.text.trim(),
            'address': _addressCtrl.text.trim(),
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
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(_isSignUp ? 'Create account' : 'Sign in')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Form(
              key: _formKey,
              child: Column(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Image.asset(
                      kLogoAsset,
                      height: 96,
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.shopping_basket, size: 64),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text('Daily Basket', style: theme.textTheme.headlineSmall),
                  Text(kTagline, style: theme.textTheme.bodySmall),
                  const SizedBox(height: 20),
                  if (_isSignUp) ...[
                    TextFormField(
                      controller: _nameCtrl,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Full name',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Enter your full name'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _phoneCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Phone number (max 11 digits)',
                        prefixIcon: Icon(Icons.phone_outlined),
                        counterText: '',
                      ),
                      keyboardType: TextInputType.phone,
                      maxLength: 11,
                      inputFormatters: kPhoneFormatters,
                      validator: validatePhone,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _addressCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Delivery address',
                        prefixIcon: Icon(Icons.place_outlined),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Enter your address'
                          : null,
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextFormField(
                    controller: _emailCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    validator: (v) {
                      final s = v?.trim() ?? '';
                      return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(s)
                          ? null
                          : 'Enter a valid email';
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _passwordCtrl,
                    decoration: InputDecoration(
                      labelText: 'Password (min 8 characters)',
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscure ? Icons.visibility : Icons.visibility_off,
                        ),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                    obscureText: _obscure,
                    onFieldSubmitted: (_) => _loading ? null : _submit(),
                    validator: (v) => (v == null || v.length < 8)
                        ? 'At least 8 characters'
                        : null,
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ],
                  if (_info != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _info!,
                      style: TextStyle(color: Colors.green.shade800),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _loading ? null : _submit,
                      child: Text(
                        _loading
                            ? 'Please wait...'
                            : (_isSignUp ? 'Sign Up' : 'Sign In'),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      _isSignUp = !_isSignUp;
                      _error = null;
                      _info = null;
                    }),
                    child: Text(
                      _isSignUp
                          ? 'Already have an account? Sign In'
                          : 'New to Daily Basket? Create Account',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
