// lib/customer/store_controller.dart
//
// Catalogue + session data shared by the customer tabs: categories,
// products (live stock), the active occasional discount, the signed-in
// customer's profile and their number of active orders.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../category_tree.dart';
import '../common.dart';

class StoreController extends ChangeNotifier {
  List<RowMap> categories = const [];

  /// Parent/child view of [categories] (rebuilt when they change).
  CategoryTree get tree {
    if (!identical(_treeSource, categories)) {
      _treeSource = categories;
      _tree = CategoryTree(categories);
    }
    return _tree;
  }

  List<RowMap>? _treeSource;
  CategoryTree _tree = CategoryTree(const []);
  List<RowMap> products = const [];
  RowMap? profile;

  /// Active occasional flat discount % (0 when none) and its promotion row.
  double flatPct = 0;
  RowMap? promo;

  /// Signed-in customer's orders that are not delivered/cancelled yet.
  int activeOrders = 0;

  bool loading = true;
  String? error;

  bool _started = false;
  VoidCallback? _unsubscribe;
  StreamSubscription<AuthState>? _authSub;

  /// Idempotent: loads data and starts realtime + auth listeners once.
  void start() {
    if (_started) return;
    _started = true;
    load();
    _unsubscribe = listenToTables('store-controller', [
      'products',
      'promotions',
    ], () => load(silent: true));
    _authSub = db.auth.onAuthStateChange.listen((s) {
      if (s.event == AuthChangeEvent.signedIn ||
          s.event == AuthChangeEvent.signedOut ||
          s.event == AuthChangeEvent.userUpdated) {
        load(silent: true);
      }
    });
  }

  Future<void> load({bool silent = false}) async {
    if (!silent) {
      loading = true;
      notifyListeners();
    }
    final uid = db.auth.currentUser?.id;
    try {
      final results = await Future.wait<dynamic>([
        db.from('categories').select().order('name'),
        db.from('products').select().order('name'),
        fetchActiveFlatDiscount(),
        db
            .from('promotions')
            .select()
            .eq('is_active', true)
            .order('flat_discount_percent', ascending: false),
        if (uid != null)
          db.from('profiles').select().eq('id', uid).maybeSingle(),
        if (uid != null)
          db
              .from('orders')
              .select('id')
              .eq('customer_id', uid)
              .not('status', 'in', '(delivered,cancelled)'),
      ]);
      categories = List<RowMap>.from(results[0] as List);
      products = List<RowMap>.from(results[1] as List);
      flatPct = results[2] as double;
      final now = DateTime.now();
      promo = flatPct <= 0
          ? null
          : List<RowMap>.from(results[3] as List).where((p) {
              final s = asDate(p['starts_at']);
              final e = asDate(p['ends_at']);
              return (s == null || !now.isBefore(s)) &&
                  (e == null || !now.isAfter(e));
            }).firstOrNull;
      profile = uid == null ? null : results[4] as RowMap?;
      activeOrders = uid == null ? 0 : (results[5] as List).length;
      error = null;
    } catch (e) {
      error = errorText(e);
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  RowMap? productById(String id) =>
      products.where((p) => p['id'] == id).firstOrNull;

  RowMap? categoryById(Object? id) =>
      categories.where((c) => c['id'] == id).firstOrNull;

  /// First category whose name contains [keyword] (case-insensitive).
  RowMap? categoryMatching(String keyword) => categories
      .where(
        (c) => (c['name'] ?? '').toString().toLowerCase().contains(
          keyword.toLowerCase(),
        ),
      )
      .firstOrNull;

  String? get firstName {
    final n = (profile?['full_name'] ?? '').toString().trim();
    return n.isEmpty ? null : n.split(RegExp(r'\s+')).first;
  }

  @override
  void dispose() {
    _unsubscribe?.call();
    _authSub?.cancel();
    super.dispose();
  }
}

final store = StoreController();
