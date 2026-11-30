// lib/customer_storefront.dart
//
// Customer basket & order logic shared by the customer screens:
//  - CartController (basket survives sign-in), stock-checked quantity
//    changes, sign-in prompt, profile lookup.
//    (Basket UI: customer/cart_screen.dart; checkout:
//    customer/checkout_screen.dart; orders: customer/my_orders_screen.dart.)

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'common.dart';
import 'customer/auth_screen.dart';
import 'customer/store_controller.dart' show store;
import 'units.dart';

/// Basket state lives outside the widget tree so it survives signing in,
/// and (with a [storageKey]) is saved on the device so it survives closing
/// the app.
class CartController extends ChangeNotifier {
  CartController({this.storageKey});

  /// SharedPreferences key for the saved basket; null = memory only.
  final String? storageKey;

  final Map<String, int> _qty = {};

  /// Loads the saved basket (call once at startup). Never throws.
  Future<void> restore() async {
    final key = storageKey;
    if (key == null) return;
    try {
      final raw = (await SharedPreferences.getInstance()).getString(key);
      if (raw == null) return;
      final saved = jsonDecode(raw);
      if (saved is! Map) return;
      _qty
        ..clear()
        ..addAll({
          for (final e in saved.entries)
            if (e.value is int && (e.value as int) > 0)
              e.key.toString(): e.value as int,
        });
      notifyListeners();
    } catch (_) {
      // A corrupt or unavailable store just means an empty basket.
    }
  }

  /// Saves run one after another and each writes the *latest* basket, so
  /// quick taps can't finish out of order and save an older basket.
  Future<void> _saving = Future.value();

  void _save() {
    final key = storageKey;
    if (key == null) return;
    _saving = _saving.then((_) async {
      try {
        final prefs = await SharedPreferences.getInstance();
        if (_qty.isEmpty) {
          await prefs.remove(key);
        } else {
          await prefs.setString(key, jsonEncode(_qty));
        }
      } catch (_) {
        // Saving is best-effort; the in-memory basket still works.
      }
    });
  }

  /// When set, checkout adds the basket to this existing order.
  RowMap? appendTarget;

  Map<String, int> get items => Map.unmodifiable(_qty);
  int get count => _qty.values.fold(0, (a, b) => a + b);
  bool get isEmpty => _qty.isEmpty;
  int qtyOf(String id) => _qty[id] ?? 0;

  void set(String id, int qty) {
    if (qty <= 0) {
      _qty.remove(id);
    } else {
      _qty[id] = qty;
    }
    _save();
    notifyListeners();
  }

  void clear() {
    _qty.clear();
    appendTarget = null;
    _save();
    notifyListeners();
  }

  void setAppendTarget(RowMap? order) {
    appendTarget = order;
    notifyListeners();
  }
}

final cart = CartController(storageKey: 'daily_basket.cart.v1');

/// In stock and switched on: at least one piece, or the smallest pack.
bool productAvailable(RowMap p) =>
    p['is_available'] != false && stockOf(p) >= minimumPurchase(p);

/// Price line for [qty] pieces, or [qty] packs of [packGrams] for weight
/// products (default pack when not given).
/// Product discounts are paused while an occasional discount applies.
PriceLine lineFor(RowMap p, int qty, {int? packGrams}) => PriceLine(
  unitPrice: unitPriceFor(p, packGrams: packGrams),
  discountPercent: effectiveProductDiscount(
    p['discount_percent'],
    basketOccasionPercent(),
  ),
  quantity: qty,
);

/// Occasion discount the basket is priced with: the one locked into the
/// order being added to, otherwise the live one.
double basketOccasionPercent() {
  final target = cart.appendTarget;
  if (target != null && target.containsKey('flat_discount_percent')) {
    return asDouble(target['flat_discount_percent']);
  }
  return store.flatPct;
}

/// Adds (+1) or removes (−1) one piece — or one pack of [packGrams] for
/// weight products — respecting availability and live stock (all pack sizes
/// of a product share its stock). Shared by every customer screen.
void changeCartQty(
  BuildContext context,
  RowMap p,
  int delta, {
  int? packGrams,
}) {
  final id = p['id'] as String;
  final grams = isWeightProduct(p) ? (packGrams ?? defaultPackOf(p)) : null;
  final key = cartKey(id, grams);
  final next = cart.qtyOf(key) + delta;
  if (delta > 0) {
    if (!productAvailable(p)) {
      toast(context, '${p['name']} is out of stock', error: true);
      return;
    }
    final needed = basketUsage(cart.items, id) + stockNeeded(delta, grams);
    if (needed > stockOf(p)) {
      toast(context, 'Only ${stockLabel(p)} in stock for ${p['name']}');
      return;
    }
  }
  cart.set(key, next);
}

/// Pushes the sign-in screen for guests. True when a user is signed in.
/// (The sign-in screen can also close itself after Google or a code, so
/// check the session rather than the screen's result.)
Future<bool> ensureSignedIn(BuildContext context) async {
  if (db.auth.currentUser != null) return true;
  await Navigator.of(context).push<bool>(
    MaterialPageRoute(builder: (_) => const AuthScreen(popOnSuccess: true)),
  );
  return db.auth.currentUser != null;
}

Future<RowMap?> fetchMyProfile() async {
  final uid = db.auth.currentUser?.id;
  if (uid == null) return null;
  try {
    return await db.from('profiles').select().eq('id', uid).maybeSingle();
  } catch (_) {
    return null;
  }
}
