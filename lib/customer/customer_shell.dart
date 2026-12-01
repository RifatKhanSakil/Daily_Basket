// lib/customer/customer_shell.dart
//
// Customer app frame: IndexedStack of tabs + AppBottomNav
// (Home, Categories, Cart, Account). Guests tapping Account go to Sign In.

import 'dart:async';

import 'package:flutter/material.dart';

import '../common.dart';
import '../customer_storefront.dart';
import '../order_details_page.dart' show customerAddItemsHandler;
import '../theme/app_theme.dart';
import '../widgets/widgets.dart';
import 'account_screen.dart';
import 'cart_screen.dart';
import 'category_listing_screen.dart';
import 'home_screen.dart';
import 'my_orders_screen.dart';
import 'occasion_offer.dart';
import 'ration_screen.dart';
import 'store_controller.dart';

class CustomerShell extends StatefulWidget {
  const CustomerShell({super.key});

  @override
  State<CustomerShell> createState() => _CustomerShellState();
}

class _CustomerShellState extends State<CustomerShell> {
  AppTab _tab = AppTab.home;

  /// Category picked on Home, shown by the Categories tab.
  final _categorySelection = ValueNotifier<String?>(null);

  /// "user:promotion" whose pop-up was already shown in this app session.
  final Set<String> _offersShown = {};
  Timer? _offerRetry;

  @override
  void initState() {
    super.initState();
    store.start();
    store.addListener(_maybeShowOffer);
    customerAddItemsHandler = _startAddingTo;
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowOffer());
  }

  @override
  void dispose() {
    store.removeListener(_maybeShowOffer);
    _offerRetry?.cancel();
    if (customerAddItemsHandler == _startAddingTo) {
      customerAddItemsHandler = null;
    }
    _categorySelection.dispose();
    super.dispose();
  }

  /// Signed-in customers get the festive pop-up for a live occasional
  /// discount once per offer: right after signing in, or when they open the
  /// app already signed in. Guests see the offer on Home instead.
  void _maybeShowOffer() {
    _offerRetry?.cancel();
    final uid = db.auth.currentUser?.id;
    // The live offer, or one starting within a week ("Coming soon").
    final promo = store.shownPromo;
    if (!mounted || uid == null || promo == null) {
      return;
    }
    // Staff signing in here are moved to their dashboard instead.
    final role = store.profile?['role'];
    if (role != null && role != 'customer') return;
    // Shown again when a "Coming soon" offer goes live.
    final key = '$uid:${promo['id']}:${store.promo != null}';
    if (_offersShown.contains(key)) return;
    // Wait until the sign-in page (or any other page on top) has closed.
    if (ModalRoute.of(context)?.isCurrent != true) {
      _offerRetry = Timer(const Duration(seconds: 1), _maybeShowOffer);
      return;
    }
    _offersShown.add(key);
    showOccasionPopup(
      context,
      promo: promo,
      percent: offerPercent(promo),
      onShop: () => _openCategory(null),
    );
  }

  void _openCategory(String? categoryId) {
    _categorySelection.value = categoryId;
    setState(() => _tab = AppTab.categories);
  }

  Future<void> _signIn() async {
    await ensureSignedIn(context);
  }

  Future<void> _openOrders() async {
    if (!await ensureSignedIn(context) || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MyOrdersScreen(onAddItems: _startAddingTo),
      ),
    );
    store.load(silent: true);
  }

  /// From order details: back to Home in "add to this order" mode.
  void _startAddingTo(RowMap order) {
    cart.setAppendTarget(order);
    Navigator.of(context).popUntil((r) => r.isFirst);
    setState(() => _tab = AppTab.home);
    toast(
      context,
      'Pick products to add to ${invoiceNumber(order)}, then open your Cart.',
    );
  }

  void _openCart() => setState(() => _tab = AppTab.cart);

  /// Home banner: the Monthly tab once approved, else the application page.
  Future<void> _openRation() async {
    if (!await ensureSignedIn(context) || !mounted) return;
    await store.load(silent: true);
    if (!mounted) return;
    if (store.hasRationTab) {
      setState(() => _tab = AppTab.ration);
    } else {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const RationScreen()));
      store.load(silent: true);
    }
  }

  Future<void> _openAccount() async {
    if (!await ensureSignedIn(context) || !mounted) return;
    setState(() => _tab = AppTab.account);
  }

  void _select(AppTab tab) {
    switch (tab) {
      case AppTab.home:
      case AppTab.categories:
      case AppTab.cart:
      case AppTab.ration:
        if (tab == AppTab.categories && _tab != AppTab.categories) {
          _categorySelection.value = null;
        }
        setState(() => _tab = tab);
      case AppTab.account:
        _openAccount();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Android back button: from another tab go to Home first; only Home
    // leaves the app. Pages pushed on top (checkout, orders…) pop normally.
    return PopScope(
      canPop: _tab == AppTab.home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _tab = AppTab.home);
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: IndexedStack(
          index: switch (_tab) {
            AppTab.categories => 1,
            AppTab.cart => 2,
            AppTab.account => 3,
            // The Monthly tab only exists while the customer has a ration
            // (e.g. signing out while on it falls back to Home).
            AppTab.ration => store.hasRationTab ? 4 : 0,
            _ => 0,
          },
          children: [
            HomeScreen(
              onOpenCategory: _openCategory,
              onOpenAccount: _openAccount,
              onOpenOrders: _openOrders,
              onSignIn: _signIn,
              onOpenRation: _openRation,
            ),
            CategoryListingScreen(
              selection: _categorySelection,
              onBack: () => setState(() => _tab = AppTab.home),
              onOpenCart: _openCart,
            ),
            CartScreen(
              onBack: () => setState(() => _tab = AppTab.home),
              onStartShopping: () => _openCategory(null),
            ),
            AccountScreen(
              onBack: () => setState(() => _tab = AppTab.home),
              onOpenOrders: _openOrders,
            ),
            RationScreen(onBack: () => setState(() => _tab = AppTab.home)),
          ],
        ),
        bottomNavigationBar: ListenableBuilder(
          listenable: Listenable.merge([cart, store]),
          builder: (context, _) => AppBottomNav(
            current: _tab == AppTab.ration && !store.hasRationTab
                ? AppTab.home
                : _tab,
            cartCount: cart.count,
            showRation: store.hasRationTab,
            onSelect: _select,
          ),
        ),
      ),
    );
  }
}
