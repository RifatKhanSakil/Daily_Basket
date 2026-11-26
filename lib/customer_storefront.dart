// lib/customer_storefront.dart
//
// Customer experience:
//  - Browse by category, search globally ("All") or within a category, with
//    live stock & discounts. Guests can browse; sign-in happens at checkout.
//  - Basket with product discounts, occasional flat discount and delivery
//    rule (80 BDT, free over 1,999 BDT); pay via bKash, Bank or COD.
//  - My Orders: cancel while pending, add products until packed (bill is
//    recalculated), download the PDF invoice once confirmed.

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'common.dart';
import 'main.dart' show AuthScreen;
import 'order_details_page.dart';

/// Basket state lives outside the widget tree so it survives signing in.
class CartController extends ChangeNotifier {
  final Map<String, int> _qty = {};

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
    notifyListeners();
  }

  void clear() {
    _qty.clear();
    appendTarget = null;
    notifyListeners();
  }

  void setAppendTarget(RowMap? order) {
    appendTarget = order;
    notifyListeners();
  }
}

final cart = CartController();

bool productAvailable(RowMap p) =>
    p['is_available'] != false && asInt(p['stock_quantity']) > 0;

PriceLine lineFor(RowMap p, int qty) => PriceLine(
  unitPrice: asDouble(p['price']),
  discountPercent: asDouble(p['discount_percent']),
  quantity: qty,
);

class CustomerStorefrontScreen extends StatefulWidget {
  const CustomerStorefrontScreen({super.key});

  @override
  State<CustomerStorefrontScreen> createState() =>
      _CustomerStorefrontScreenState();
}

class _CustomerStorefrontScreenState extends State<CustomerStorefrontScreen> {
  List<RowMap> _categories = [];
  List<RowMap> _products = [];
  RowMap? _profile;
  double _flatPct = 0;
  String? _promoTitle;

  String? _selectedCategoryId;
  final _searchCtrl = TextEditingController();
  bool _loading = true;
  String? _error;
  VoidCallback? _unsubscribe;

  User? get _user => db.auth.currentUser;

  @override
  void initState() {
    super.initState();
    cart.addListener(_onCart);
    _load();
    _unsubscribe = listenToTables('store', [
      'products',
      'promotions',
    ], () => _load(silent: true));
  }

  @override
  void dispose() {
    cart.removeListener(_onCart);
    _unsubscribe?.call();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onCart() {
    if (mounted) setState(() {});
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final results = await Future.wait<dynamic>([
        db.from('categories').select().order('name'),
        db.from('products').select().order('name'),
        fetchActiveFlatDiscount(),
        db
            .from('promotions')
            .select('title, flat_discount_percent')
            .eq('is_active', true)
            .order('flat_discount_percent', ascending: false)
            .limit(1),
        if (_user != null)
          db.from('profiles').select().eq('id', _user!.id).maybeSingle(),
      ]);
      if (!mounted) return;
      final promos = List<RowMap>.from(results[3] as List);
      setState(() {
        _categories = List<RowMap>.from(results[0] as List);
        _products = List<RowMap>.from(results[1] as List);
        _flatPct = results[2] as double;
        _promoTitle = promos.isEmpty ? null : promos.first['title']?.toString();
        _profile = results.length > 4 ? results[4] as RowMap? : null;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  RowMap? _product(String id) =>
      _products.where((p) => p['id'] == id).firstOrNull;

  /// Flat % applied at checkout: the order's locked-in % when adding to an
  /// existing order, otherwise the currently active promotion.
  double get _effectiveFlatPct => cart.appendTarget != null
      ? asDouble(cart.appendTarget!['flat_discount_percent'])
      : _flatPct;

  PriceBreakdown get _cartBreakdown => PriceBreakdown.compute([
    for (final e in cart.items.entries)
      if (_product(e.key) != null) lineFor(_product(e.key)!, e.value),
  ], _flatPct);

  void _changeQty(RowMap p, int delta) {
    final id = p['id'] as String;
    final stock = asInt(p['stock_quantity']);
    final next = cart.qtyOf(id) + delta;
    if (delta > 0 && !productAvailable(p)) {
      toast(context, '${p['name']} is out of stock', error: true);
      return;
    }
    if (next > stock) {
      toast(context, 'Only $stock in stock for ${p['name']}');
      return;
    }
    cart.set(id, next);
  }

  List<RowMap> get _filteredProducts {
    final q = _searchCtrl.text.trim().toLowerCase();
    return _products.where((p) {
      final matchesCat =
          _selectedCategoryId == null || p['category_id'] == _selectedCategoryId;
      final matchesSearch =
          q.isEmpty ||
          (p['name'] ?? '').toString().toLowerCase().contains(q) ||
          (p['description'] ?? '').toString().toLowerCase().contains(q);
      return matchesCat && matchesSearch;
    }).toList();
  }

  String get _selectedCategoryName =>
      _categories
          .where((c) => c['id'] == _selectedCategoryId)
          .firstOrNull?['name']
          ?.toString() ??
      'all products';

  Future<bool> _ensureSignedIn() async {
    if (_user != null) return true;
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const AuthScreen(popOnSuccess: true)),
    );
    if (ok == true && _user != null) {
      await _load(silent: true);
      return true;
    }
    return false;
  }

  void _openMyOrders() async {
    if (!await _ensureSignedIn()) return;
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CustomerOrdersPage(onAddItems: _startAddingTo),
      ),
    );
  }

  /// Called from order details: return to the store in "add to order" mode.
  void _startAddingTo(RowMap order) {
    cart.setAppendTarget(order);
    Navigator.of(context).popUntil((r) => r.isFirst);
    toast(
      context,
      'Pick products to add to ${invoiceNumber(order)}, then open your basket.',
    );
  }

  Future<void> _openCart() async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => _CheckoutSheet(
        products: _products,
        profile: _profile,
        flatPct: _effectiveFlatPct,
        ensureSignedIn: _ensureSignedIn,
        getProfile: () => _profile,
        onChangeQty: _changeQty,
      ),
    );
    _load(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    final products = _filteredProducts;
    final signedIn = _user != null;
    final target = cart.appendTarget;
    final b = _cartBreakdown;

    return Scaffold(
      appBar: AppBar(
        title: const BrandTitle(subtitle: kTagline),
        actions: [
          IconButton(
            icon: const Icon(Icons.receipt_long),
            tooltip: 'My Orders',
            onPressed: _openMyOrders,
          ),
          if (signedIn)
            IconButton(
              icon: const Icon(Icons.logout),
              tooltip: 'Sign out',
              onPressed: () {
                cart.clear();
                db.auth.signOut();
              },
            )
          else
            TextButton.icon(
              onPressed: _ensureSignedIn,
              icon: const Icon(Icons.login),
              label: const Text('Sign in'),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? ErrorView(message: _error!, onRetry: _load)
          : RefreshIndicator(
              onRefresh: _load,
              child: CustomScrollView(
                slivers: [
                  if (target != null)
                    SliverToBoxAdapter(child: _appendBanner(target)),
                  if (_flatPct > 0 && target == null)
                    SliverToBoxAdapter(child: _promoBanner()),
                  SliverToBoxAdapter(child: _searchBar()),
                  SliverToBoxAdapter(child: _categoryChips()),
                  if (products.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Text(
                            _products.isEmpty
                                ? 'No products yet. Inventory managers can add '
                                      'them from their dashboard.'
                                : 'No products match your search.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
                      sliver: SliverGrid.builder(
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 240,
                              childAspectRatio: 0.66,
                              crossAxisSpacing: 10,
                              mainAxisSpacing: 10,
                            ),
                        itemCount: products.length,
                        itemBuilder: (_, i) => _ProductCard(
                          product: products[i],
                          inCart: cart.qtyOf(products[i]['id'] as String),
                          onChange: (d) => _changeQty(products[i], d),
                        ),
                      ),
                    ),
                ],
              ),
            ),
      floatingActionButton: cart.count > 0
          ? FloatingActionButton.extended(
              onPressed: _openCart,
              icon: const Icon(Icons.shopping_basket),
              label: Text(
                target != null
                    ? 'Add ${cart.count} to ${invoiceNumber(target)}'
                    : 'Basket (${cart.count}) • ${bdt(b.total)}',
              ),
            )
          : null,
    );
  }

  Widget _promoBanner() => Container(
    margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: [Colors.orange.shade400, Colors.deepOrange.shade400],
      ),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        const Icon(Icons.celebration, color: Colors.white),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            '${_promoTitle ?? 'Special offer'}: extra ${pct(_flatPct)}% off '
            'your whole order!',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _appendBanner(RowMap target) => Container(
    margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
    padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.primaryContainer,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        const Icon(Icons.add_shopping_cart),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'Adding products to ${invoiceNumber(target)} '
            '(${statusLabel(target['status'].toString())})',
          ),
        ),
        TextButton(
          onPressed: () => cart.setAppendTarget(null),
          child: const Text('Stop'),
        ),
      ],
    ),
  );

  Widget _searchBar() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
    child: TextField(
      controller: _searchCtrl,
      decoration: InputDecoration(
        hintText: 'Search $_selectedCategoryName...',
        prefixIcon: const Icon(Icons.search),
        border: const OutlineInputBorder(),
        isDense: true,
        suffixIcon: _searchCtrl.text.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.clear),
                onPressed: () => setState(_searchCtrl.clear),
              ),
      ),
      onChanged: (_) => setState(() {}),
    ),
  );

  Widget _categoryChips() => SizedBox(
    height: 48,
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ChoiceChip(
            label: const Text('All'),
            selected: _selectedCategoryId == null,
            onSelected: (_) => setState(() => _selectedCategoryId = null),
          ),
        ),
        for (final cat in _categories)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text((cat['name'] ?? '').toString()),
              selected: _selectedCategoryId == cat['id'],
              onSelected: (_) =>
                  setState(() => _selectedCategoryId = cat['id'] as String),
            ),
          ),
      ],
    ),
  );
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.product,
    required this.inCart,
    required this.onChange,
  });

  final RowMap product;
  final int inCart;
  final void Function(int delta) onChange;

  @override
  Widget build(BuildContext context) {
    final p = product;
    final stock = asInt(p['stock_quantity']);
    final available = productAvailable(p);
    final line = lineFor(p, 1);
    final disc = asDouble(p['discount_percent']);
    final imageUrl = p['image_url'] as String?;
    final scheme = Theme.of(context).colorScheme;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Container(
                  color: scheme.surfaceContainerHighest,
                  child: (imageUrl != null && imageUrl.isNotEmpty)
                      ? Image.network(
                          imageUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) =>
                              const Icon(Icons.local_grocery_store, size: 48),
                        )
                      : const Icon(Icons.local_grocery_store, size: 48),
                ),
                if (disc > 0)
                  Positioned(
                    top: 6,
                    left: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.red.shade600,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '-${pct(disc)}%',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                if (!available)
                  Container(
                    color: Colors.black45,
                    alignment: Alignment.center,
                    child: const Text(
                      'OUT OF STOCK',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (p['name'] ?? '').toString(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      bdt(line.discountedUnit),
                      style: TextStyle(
                        color: Colors.green.shade700,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (disc > 0)
                      Text(
                        bdt(line.unitPrice, withUnit: false),
                        style: const TextStyle(
                          decoration: TextDecoration.lineThrough,
                          color: Colors.grey,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
                Text(
                  available
                      ? (stock <= 10 ? 'Only $stock left' : 'In stock: $stock')
                      : 'Out of stock',
                  style: TextStyle(
                    fontSize: 12,
                    color: !available
                        ? Colors.red
                        : (stock <= 10 ? Colors.orange.shade800 : null),
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 36,
                  child: inCart == 0
                      ? SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: available ? () => onChange(1) : null,
                            icon: const Icon(Icons.add, size: 18),
                            label: const Text('Add'),
                          ),
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            IconButton.filledTonal(
                              iconSize: 18,
                              icon: const Icon(Icons.remove),
                              onPressed: () => onChange(-1),
                            ),
                            Text(
                              '$inCart',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            IconButton.filledTonal(
                              iconSize: 18,
                              icon: const Icon(Icons.add),
                              onPressed: inCart < stock
                                  ? () => onChange(1)
                                  : null,
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Checkout sheet
// ─────────────────────────────────────────────────────────────────────────────

class _CheckoutSheet extends StatefulWidget {
  const _CheckoutSheet({
    required this.products,
    required this.profile,
    required this.flatPct,
    required this.ensureSignedIn,
    required this.getProfile,
    required this.onChangeQty,
  });

  final List<RowMap> products;
  final RowMap? profile;
  final double flatPct;
  final Future<bool> Function() ensureSignedIn;
  final RowMap? Function() getProfile;
  final void Function(RowMap product, int delta) onChangeQty;

  @override
  State<_CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends State<_CheckoutSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: (widget.profile?['full_name'] ?? '').toString(),
  );
  late final _phone = TextEditingController(
    text: (widget.profile?['phone'] ?? '').toString(),
  );
  late final _address = TextEditingController(
    text: (widget.profile?['address'] ?? '').toString(),
  );
  String _payment = 'cod';
  bool _submitting = false;

  /// Existing items of the target order (for the bill-update preview).
  List<RowMap> _targetItems = const [];

  RowMap? get _target => cart.appendTarget;

  @override
  void initState() {
    super.initState();
    cart.addListener(_onCart);
    _loadTargetItems();
  }

  @override
  void dispose() {
    cart.removeListener(_onCart);
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  void _onCart() {
    if (mounted) setState(() {});
  }

  Future<void> _loadTargetItems() async {
    final t = _target;
    if (t == null) return;
    try {
      final o = await db
          .from('orders')
          .select('*, order_items(*)')
          .eq('id', t['id'])
          .single();
      if (!mounted) return;
      cart.appendTarget = o;
      setState(() => _targetItems = List<RowMap>.from(o['order_items'] as List));
    } catch (_) {}
  }

  RowMap? _product(String id) =>
      widget.products.where((p) => p['id'] == id).firstOrNull;

  List<PriceLine> get _cartLines => [
    for (final e in cart.items.entries)
      if (_product(e.key) != null) lineFor(_product(e.key)!, e.value),
  ];

  void _fillFromProfile() {
    final p = widget.getProfile();
    if (p == null) return;
    if (_name.text.isEmpty) _name.text = (p['full_name'] ?? '').toString();
    if (_phone.text.isEmpty) _phone.text = (p['phone'] ?? '').toString();
    if (_address.text.isEmpty) _address.text = (p['address'] ?? '').toString();
  }

  Future<void> _submit() async {
    final adding = _target != null;
    if (!adding && !(_formKey.currentState?.validate() ?? false)) return;
    if (!await widget.ensureSignedIn()) return;
    _fillFromProfile();
    if (!adding && !(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _submitting = true);
    final payload = [
      for (final e in cart.items.entries)
        {'product_id': e.key, 'quantity': e.value},
    ];
    try {
      final RowMap result;
      if (!adding) {
        result = Map<String, dynamic>.from(
          await db.rpc(
            'place_order',
            params: {
              'p_items': payload,
              'p_delivery_address': _address.text.trim(),
              'p_phone': _phone.text.trim(),
              'p_payment_method': _payment,
              'p_customer_name': _name.text.trim(),
            },
          ) as Map,
        );
      } else {
        result = Map<String, dynamic>.from(
          await db.rpc(
            'add_items_to_order',
            params: {'p_order_id': _target!['id'], 'p_items': payload},
          ) as Map,
        );
      }
      cart.clear();
      if (!mounted) return;
      final nav = Navigator.of(context);
      nav.pop();
      nav.push(
        MaterialPageRoute(
          builder: (_) => OrderDetailsPage(
            orderId: result['id'] as Object,
            viewerRole: 'customer',
          ),
        ),
      );
      toast(
        nav.context,
        adding
            ? 'Products added — new total ${bdt(asDouble(result['total_amount']))}'
            : 'Order ${invoiceNumber(result)} placed!',
      );
    } catch (e) {
      if (mounted) {
        setState(() => _submitting = false);
        toast(context, errorText(e), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final target = _target;
    final cartB = PriceBreakdown.compute(_cartLines, widget.flatPct);
    final before = target == null ? null : PriceBreakdown.fromOrder(target);
    final after = target == null
        ? null
        : PriceBreakdown.compute([
            ..._targetItems.map(priceLineFromItem),
            ..._cartLines,
          ], widget.flatPct);

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                target == null
                    ? 'Your Basket (${cart.count} items)'
                    : 'Add to ${invoiceNumber(target)}',
                style: theme.textTheme.titleLarge,
              ),
              const Divider(),
              if (cart.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: Text('Your basket is empty.')),
                )
              else ...[
                for (final e in cart.items.entries)
                  if (_product(e.key) case final p?)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text((p['name'] ?? '').toString()),
                      subtitle: Text(
                        '${bdt(lineFor(p, 1).discountedUnit)} × ${e.value} = '
                        '${bdt(lineFor(p, e.value).lineTotal)}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.remove_circle_outline),
                            onPressed: () => widget.onChangeQty(p, -1),
                          ),
                          Text('${e.value}'),
                          IconButton(
                            icon: const Icon(Icons.add_circle_outline),
                            onPressed: () => widget.onChangeQty(p, 1),
                          ),
                        ],
                      ),
                    ),
                const Divider(),
                if (target == null) ...[
                  BillSummary(cartB),
                  if (cartB.toFreeDelivery > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Add ${bdt(cartB.toFreeDelivery)} more for FREE delivery '
                        '(orders over 1,999 BDT).',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.green.shade800,
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Text('Delivery details', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _name,
                    decoration: const InputDecoration(
                      labelText: 'Full name',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _phone,
                    decoration: const InputDecoration(
                      labelText: 'Phone number (max 11 digits)',
                      border: OutlineInputBorder(),
                      counterText: '',
                    ),
                    keyboardType: TextInputType.phone,
                    maxLength: 11,
                    inputFormatters: kPhoneFormatters,
                    validator: validatePhone,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _address,
                    minLines: 1,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Delivery address',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Delivery address is required'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  Text('Payment method', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  RadioGroup<String>(
                    groupValue: _payment,
                    onChanged: (v) => setState(() => _payment = v ?? 'cod'),
                    child: Column(
                      children: [
                        for (final pm in kPaymentMethods.entries)
                          RadioListTile<String>(
                            contentPadding: EdgeInsets.zero,
                            value: pm.key,
                            secondary: Icon(paymentIcon(pm.key)),
                            title: Text(pm.value),
                            subtitle: switch (pm.key) {
                              'bkash' => const Text(
                                'Pay to our bKash merchant number on delivery '
                                'confirmation',
                              ),
                              'bank' => const Text('Bank transfer before dispatch'),
                              _ => const Text('Pay cash when you receive it'),
                            },
                          ),
                      ],
                    ),
                  ),
                ] else ...[
                  Text('Bill update', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 6),
                  SummaryRow('Current total', bdt(before!.total)),
                  SummaryRow(
                    'New products (after discounts)',
                    '+ ${bdt(cartB.subtotal)}',
                  ),
                  SummaryRow(
                    'Delivery charge',
                    after!.deliveryFee == 0 ? 'FREE' : bdt(after.deliveryFee),
                  ),
                  const Divider(),
                  SummaryRow('New total', bdt(after.total), bold: true),
                  const SizedBox(height: 4),
                  Text(
                    'Products can be added until the store marks the order as '
                    'packed. Delivery details and payment method stay the same.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    icon: _submitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check_circle),
                    label: Text(
                      db.auth.currentUser == null
                          ? 'Sign in to checkout'
                          : (target == null
                                ? 'Place order • ${bdt(cartB.total)}'
                                : 'Add products • new total ${bdt(after!.total)}'),
                    ),
                    onPressed: _submitting ? null : _submit,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// My orders
// ─────────────────────────────────────────────────────────────────────────────

class CustomerOrdersPage extends StatefulWidget {
  const CustomerOrdersPage({super.key, required this.onAddItems});

  final void Function(RowMap order) onAddItems;

  @override
  State<CustomerOrdersPage> createState() => _CustomerOrdersPageState();
}

class _CustomerOrdersPageState extends State<CustomerOrdersPage> {
  List<RowMap> _orders = const [];
  bool _loading = true;
  String? _error;
  VoidCallback? _unsubscribe;

  @override
  void initState() {
    super.initState();
    _load();
    final uid = db.auth.currentUser?.id;
    if (uid != null) {
      _unsubscribe = listenToTables(
        'my-orders',
        ['orders'],
        _load,
        filterColumn: 'customer_id',
        filterValue: uid,
      );
    }
  }

  @override
  void dispose() {
    _unsubscribe?.call();
    super.dispose();
  }

  Future<void> _load() async {
    final uid = db.auth.currentUser?.id;
    if (uid == null) return;
    try {
      final rows = await db
          .from('orders')
          .select('*, order_items(quantity)')
          .eq('customer_id', uid)
          .order('created_at', ascending: false);
      if (!mounted) return;
      setState(() {
        _orders = List<RowMap>.from(rows);
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = errorText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = _orders
        .where((o) => !{'delivered', 'cancelled'}.contains(o['status']))
        .toList();
    final past = _orders
        .where((o) => {'delivered', 'cancelled'}.contains(o['status']))
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('My Orders')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? ErrorView(message: _error!, onRetry: _load)
          : RefreshIndicator(
              onRefresh: _load,
              child: _orders.isEmpty
                  ? const EmptyState(
                      icon: Icons.receipt_long_outlined,
                      message: 'No orders yet. Fill your basket and check out!',
                    )
                  : ListView(
                      padding: const EdgeInsets.all(8),
                      children: [
                        if (active.isNotEmpty) _header('Active orders'),
                        ...active.map(_tile),
                        if (past.isNotEmpty) _header('Order history'),
                        ...past.map(_tile),
                      ],
                    ),
            ),
    );
  }

  Widget _header(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
    child: Text(t, style: Theme.of(context).textTheme.titleSmall),
  );

  Widget _tile(RowMap o) {
    final status = o['status'].toString();
    final created = asDate(o['created_at']);
    final qty = (o['order_items'] as List? ?? []).fold<int>(
      0,
      (a, it) => a + asInt((it as Map)['quantity']),
    );
    return Card(
      child: ListTile(
        onTap: () async {
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => OrderDetailsPage(
                orderId: o['id'] as Object,
                viewerRole: 'customer',
                onAddItems: widget.onAddItems,
              ),
            ),
          );
          _load();
        },
        title: Row(
          children: [
            Text(invoiceNumber(o)),
            const SizedBox(width: 8),
            StatusChip(status, dense: true),
          ],
        ),
        subtitle: Text(
          '${created == null ? '' : fmtDateTime(created)}\n'
          '$qty item${qty == 1 ? '' : 's'} • ${paymentLabel(o['payment_method'])}',
        ),
        isThreeLine: true,
        trailing: Text(
          bdt(asDouble(o['total_amount'])),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}
