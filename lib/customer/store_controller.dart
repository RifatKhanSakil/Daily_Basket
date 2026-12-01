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
import '../ration.dart';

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

  /// Switched-on offer starting within [kOfferPreviewDays] (shown as
  /// "Coming soon" while no offer is live).
  RowMap? upcomingPromo;

  /// The offer customers see: the live one, else the upcoming one.
  RowMap? get shownPromo => promo ?? upcomingPromo;

  Timer? _refreshTimer;

  /// Reloads when the next offer starts, ends or enters its preview week,
  /// so Home switches between "Coming soon" and live on time.
  void _scheduleRefresh(DateTime now, List<RowMap> offers) {
    _refreshTimer?.cancel();
    DateTime? next;
    for (final p in offers) {
      final s = asDate(p['starts_at']);
      final e = asDate(p['ends_at']);
      for (final t in [
        if (s != null) s.subtract(const Duration(days: kOfferPreviewDays)),
        s,
        if (e != null) e.add(const Duration(seconds: 1)),
      ]) {
        if (t != null && t.isAfter(now) && (next == null || t.isBefore(next))) {
          next = t;
        }
      }
    }
    if (next == null) return;
    final wait = next.difference(now) + const Duration(seconds: 2);
    // Timers longer than ~24 days overflow on the web; a later reload
    // (app start, realtime change) reschedules anyway.
    if (wait > const Duration(days: 20)) return;
    _refreshTimer = Timer(wait, () => load(silent: true));
  }

  /// Signed-in customer's orders that are not delivered/cancelled yet.
  int activeOrders = 0;

  /// The customer's latest Daily Basket Monthly (ration) application, if any.
  RowMap? ration;

  /// True while the ration is approved and its month has not ended.
  bool get hasActiveRation =>
      ration != null && rationStatusOf(ration!) == 'active';

  /// The "Daily Basket Monthly" tab shows once a ration was approved (and
  /// stays after it ends, so the customer can renew).
  bool get hasRationTab =>
      ration != null &&
      ration!['approved_at'] != null &&
      const {'active', 'expired'}.contains(rationStatusOf(ration!));

  Future<RowMap?> _fetchRation(String uid) async {
    try {
      return await db
          .from('ration_subscriptions')
          .select()
          .eq('customer_id', uid)
          .neq('status', 'cancelled')
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();
    } catch (_) {
      return null; // ration.sql not run yet, or offline: no ration
    }
  }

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
      'ration_subscriptions',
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
      final switchedOn = List<RowMap>.from(results[3] as List);
      promo = flatPct <= 0
          ? null
          : switchedOn.where((p) => promoIsLive(p, now)).firstOrNull;
      upcomingPromo = promo != null
          ? null
          : (switchedOn.where((p) => promoIsUpcoming(p, now)).toList()..sort(
                  (a, b) => asDate(
                    a['starts_at'],
                  )!.compareTo(asDate(b['starts_at'])!),
                ))
                .firstOrNull;
      _scheduleRefresh(now, switchedOn);
      profile = uid == null ? null : results[4] as RowMap?;
      activeOrders = uid == null ? 0 : (results[5] as List).length;
      ration = uid == null ? null : await _fetchRation(uid);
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
    _refreshTimer?.cancel();
    super.dispose();
  }
}

final store = StoreController();
