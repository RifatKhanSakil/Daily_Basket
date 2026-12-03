import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_dashboard.dart';
import 'common.dart';
import 'customer/customer_shell.dart';
import 'customer/reset_password_screen.dart';
import 'customer_storefront.dart' show cart;
import 'delivery_dashboard.dart';

export 'customer/auth_screen.dart' show AuthScreen;
import 'inventory_manager_dashboard.dart';
import 'supabase_config.dart';
import 'theme/app_theme.dart';
import 'theme/theme_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: kSupabaseUrl,
    publishableKey: kSupabaseAnonKey,
  );
  await cart.restore(); // basket saved on this device
  await themeController.restore(); // Light / Dark / System
  runApp(const DailyBasketApp());
}

class DailyBasketApp extends StatefulWidget {
  const DailyBasketApp({super.key, this.home});

  /// Overridable for tests.
  final Widget? home;

  @override
  State<DailyBasketApp> createState() => _DailyBasketAppState();
}

class _DailyBasketAppState extends State<DailyBasketApp>
    with WidgetsBindingObserver {
  final _navigatorKey = GlobalKey<NavigatorState>();
  StreamSubscription<AuthState>? _authSub;
  bool _resetOpen = false;

  @override
  void initState() {
    super.initState();
    AppColors.isDark = _wantsDark;
    themeController.addListener(_applyTheme);
    WidgetsBinding.instance.addObserver(this);
    // Opening the password-reset email link signs the user in with a
    // recovery session; show "Set a new password" on top of everything.
    _authSub = db.auth.onAuthStateChange.listen((state) {
      if (state.event == AuthChangeEvent.passwordRecovery) {
        _openPasswordReset(state.session?.user.email);
      }
    });
  }

  @override
  void dispose() {
    themeController.removeListener(_applyTheme);
    WidgetsBinding.instance.removeObserver(this);
    _authSub?.cancel();
    super.dispose();
  }

  bool get _wantsDark => themeController.isDark(
    WidgetsBinding.instance.platformDispatcher.platformBrightness,
  );

  /// The phone switched between light and dark.
  @override
  void didChangePlatformBrightness() => _applyTheme();

  /// Switches the palette and rebuilds every widget. [AppColors] is not an
  /// inherited widget, so nothing would otherwise notice the change; pages,
  /// scroll positions and form input are kept.
  void _applyTheme() {
    final dark = _wantsDark;
    if (!mounted || dark == AppColors.isDark) return;
    void rebuild(Element element) {
      element.markNeedsBuild();
      element.visitChildren(rebuild);
    }

    setState(() => AppColors.isDark = dark);
    (context as Element).visitChildren(rebuild);
  }

  Future<void> _openPasswordReset(String? email) async {
    if (_resetOpen || !mounted) return;
    final nav = _navigatorKey.currentState;
    if (nav == null) {
      // App opened from the link and not built yet: retry after a frame.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _openPasswordReset(email),
      );
      return;
    }
    _resetOpen = true;
    await nav.push(
      MaterialPageRoute(builder: (_) => ResetPasswordScreen(email: email)),
    );
    _resetOpen = false;
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Daily Basket',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      // Switch at once, together with the AppColors palette.
      themeAnimationDuration: Duration.zero,
      // Centered app column (max 520) on wide windows / Chrome. Wraps the
      // Navigator, so dialogs and bottom sheets stay inside the column too.
      builder: (context, child) => AppShell(child: child ?? const SizedBox()),
      home: widget.home ?? const AuthGate(),
    );
  }
}

class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Status and navigation bar icons that stay visible on pages without an
    // app bar.
    final overlay = AppColors.isDark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: AppColors.background,
      ),
      child: ColoredBox(
        color: AppColors.pageBackdrop,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSpacing.maxContentWidth,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.background,
                boxShadow: [
                  BoxShadow(color: Color(0x141E4A39), blurRadius: 60),
                ],
              ),
              child: child,
            ),
          ),
        ),
      ),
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
        if (user == null) return const CustomerShell();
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
    // Creates the profile if sign-up couldn't (supabase/fix_signup.sql).
    // Not fatal: the role lookup below still works without it.
    try {
      await db.rpc('ensure_my_profile');
    } catch (e) {
      debugPrint('[auth] ensure_my_profile failed: $e');
    }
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
          case 'delivery':
            return const DeliveryDashboardScreen();
          default:
            return const CustomerShell();
        }
      },
    );
  }
}
