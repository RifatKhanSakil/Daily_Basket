// lib/customer/customer_shell.dart
//
// Customer app frame: IndexedStack of tabs + AppBottomNav
// (Home, Categories, Cart, Account). Guests tapping Account go to Sign In.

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

  @override
  void initState() {
    super.initState();
    store.start();
    customerAddItemsHandler = _startAddingTo;
  }

  @override
  void dispose() {
    if (customerAddItemsHandler == _startAddingTo) {
      customerAddItemsHandler = null;
    }
    _categorySelection.dispose();
    super.dispose();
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

  Future<void> _openAccount() async {
    if (!await ensureSignedIn(context) || !mounted) return;
    setState(() => _tab = AppTab.account);
  }

  void _select(AppTab tab) {
    switch (tab) {
      case AppTab.home:
      case AppTab.categories:
      case AppTab.cart:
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
            _ => 0,
          },
          children: [
            HomeScreen(
              onOpenCategory: _openCategory,
              onOpenAccount: _openAccount,
              onOpenOrders: _openOrders,
              onSignIn: _signIn,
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
          ],
        ),
        bottomNavigationBar: ListenableBuilder(
          listenable: cart,
          builder: (context, _) => AppBottomNav(
            current: _tab,
            cartCount: cart.count,
            onSelect: _select,
          ),
        ),
      ),
    );
  }
}
