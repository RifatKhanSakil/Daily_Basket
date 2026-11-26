import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef RowMap = Map<String, dynamic>;

class CustomerStorefrontScreen extends StatefulWidget {
  const CustomerStorefrontScreen({super.key});

  @override
  State<CustomerStorefrontScreen> createState() =>
      _CustomerStorefrontScreenState();
}

class _CustomerStorefrontScreenState extends State<CustomerStorefrontScreen> {
  final _supabase = Supabase.instance.client;

  List<RowMap> _categories = [];
  List<RowMap> _products = [];
  List<RowMap> _myOrders = [];
  RowMap? _profile;

  String? _selectedCategoryId;
  String _searchQuery = '';
  bool _loading = true;

  final Map<String, int> _cart = {};

  @override
  void initState() {
    super.initState();
    _loadStoreData();
  }

  Future<void> _loadStoreData() async {
    setState(() => _loading = true);
    try {
      final userId = _supabase.auth.currentUser!.id;

      final results = await Future.wait([
        _supabase.from('categories').select().order('name'),
        _supabase.from('products').select('*, categories(name)').order('name'),
        _supabase.from('profiles').select().eq('id', userId).maybeSingle(),
        _supabase
            .from('orders')
            .select('*, order_items(*, products(name))')
            .eq('customer_id', userId)
            .order('created_at', ascending: false),
      ]);

      if (!mounted) return;
      setState(() {
        _categories = List<RowMap>.from(results[0] as List);
        _products = List<RowMap>.from(results[1] as List);
        _profile = results[2] as RowMap?;
        _myOrders = List<RowMap>.from(results[3] as List);
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to load store: $e')));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  double _effectiveUnitPrice(RowMap product) {
    final basePrice = (product['price'] as num).toDouble();
    final discountPrice = product['discount_price'] != null
        ? (product['discount_price'] as num).toDouble()
        : null;
    if (discountPrice != null &&
        discountPrice > 0 &&
        discountPrice < basePrice) {
      return discountPrice;
    }
    return basePrice;
  }

  double get _cartSubtotal {
    double sum = 0;
    for (final entry in _cart.entries) {
      final prod = _products.where((p) => p['id'] == entry.key).firstOrNull;
      if (prod != null) {
        sum += _effectiveUnitPrice(prod) * entry.value;
      }
    }
    return sum;
  }

  double get _deliveryFee =>
      _cartSubtotal == 0 ? 0 : (_cartSubtotal > 1999 ? 0 : 80);

  double get _grandTotal => _cartSubtotal + _deliveryFee;

  int get _totalCartCount => _cart.values.fold(0, (a, b) => a + b);

  void _updateCart(RowMap product, int delta) {
    final id = product['id'] as String;
    final stock = (product['stock_qty'] as num).toInt();
    final current = _cart[id] ?? 0;
    final next = current + delta;

    if (next <= 0) {
      setState(() => _cart.remove(id));
    } else if (next > stock) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Only $stock in stock for ${product['name']}')),
      );
    } else {
      setState(() => _cart[id] = next);
    }
  }

  List<RowMap> get _filteredProducts {
    return _products.where((p) {
      final matchesCat =
          _selectedCategoryId == null ||
          p['category_id'] == _selectedCategoryId;
      final matchesSearch =
          _searchQuery.isEmpty ||
          (p['name'] as String).toLowerCase().contains(
            _searchQuery.toLowerCase(),
          );
      return matchesCat && matchesSearch;
    }).toList();
  }

  void _openCartSheet() {
    final phoneCtrl = TextEditingController(
      text: (_profile?['phone'] ?? '').toString(),
    );
    final addressCtrl = TextEditingController(
      text: (_profile?['address'] ?? '').toString(),
    );
    final formKey = GlobalKey<FormState>();
    bool submitting = false;

    final activeOrders = _myOrders.where((o) {
      final st = (o['status'] ?? '').toString();
      return st == 'pending' || st == 'preparing' || st == 'out_for_delivery';
    }).toList();

    String? appendToOrderId;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final itemsPayload = _cart.entries
                .map((e) => {'product_id': e.key, 'quantity': e.value})
                .toList();

            return Padding(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 16,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
              ),
              child: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Your Basket ($_totalCartCount items)',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                      const Divider(),
                      if (_cart.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 24),
                          child: Center(child: Text('Your basket is empty.')),
                        )
                      else ...[
                        ..._cart.entries.map((entry) {
                          final prod = _products.firstWhere(
                            (p) => p['id'] == entry.key,
                          );
                          final unit = _effectiveUnitPrice(prod);
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(prod['name']),
                            subtitle: Text(
                              '${unit.toStringAsFixed(0)} BDT x ${entry.value}',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.remove_circle_outline),
                                  onPressed: () {
                                    _updateCart(prod, -1);
                                    setSheetState(() {});
                                  },
                                ),
                                Text('${entry.value}'),
                                IconButton(
                                  icon: const Icon(Icons.add_circle_outline),
                                  onPressed: () {
                                    _updateCart(prod, 1);
                                    setSheetState(() {});
                                  },
                                ),
                              ],
                            ),
                          );
                        }),
                        const Divider(),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Subtotal'),
                            Text('${_cartSubtotal.toStringAsFixed(2)} BDT'),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Delivery Fee (>1,999 BDT Free)'),
                            Text(
                              _deliveryFee == 0
                                  ? 'FREE'
                                  : '${_deliveryFee.toStringAsFixed(2)} BDT',
                              style: TextStyle(
                                color: _deliveryFee == 0 ? Colors.green : null,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Grand Total',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text(
                              '${_grandTotal.toStringAsFixed(2)} BDT',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        if (activeOrders.isNotEmpty) ...[
                          DropdownButtonFormField<String?>(
                            value: appendToOrderId,
                            decoration: const InputDecoration(
                              labelText: 'Checkout Mode',
                              border: OutlineInputBorder(),
                            ),
                            items: [
                              const DropdownMenuItem<String?>(
                                value: null,
                                child: Text('Place as New Order'),
                              ),
                              ...activeOrders.map((o) {
                                final shortId = o['id'].toString().substring(
                                  0,
                                  8,
                                );
                                return DropdownMenuItem<String?>(
                                  value: o['id'] as String,
                                  child: Text(
                                    'Add to Active Order #$shortId (${o['status']})',
                                  ),
                                );
                              }),
                            ],
                            onChanged: (val) =>
                                setSheetState(() => appendToOrderId = val),
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (appendToOrderId == null) ...[
                          TextFormField(
                            controller: phoneCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Contact Phone (max 11 digits)',
                              border: OutlineInputBorder(),
                            ),
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(11),
                            ],
                            validator: (v) {
                              final s = v?.trim() ?? '';
                              if (s.isEmpty) return 'Phone number is required';
                              if (s.length > 11) return 'Max 11 digits allowed';
                              return null;
                            },
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: addressCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Delivery Address',
                              border: OutlineInputBorder(),
                            ),
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? 'Delivery address is required'
                                : null,
                          ),
                          const SizedBox(height: 16),
                        ],
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            icon: const Icon(Icons.check_circle),
                            label: Text(
                              submitting
                                  ? 'Processing...'
                                  : (appendToOrderId == null
                                        ? 'Place Order'
                                        : 'Add Items to Active Order'),
                            ),
                            onPressed: submitting
                                ? null
                                : () async {
                                    if (!formKey.currentState!.validate()) {
                                      return;
                                    }
                                    setSheetState(() => submitting = true);
                                    try {
                                      if (appendToOrderId == null) {
                                        await _supabase.rpc(
                                          'place_order',
                                          params: {
                                            'p_delivery_address': addressCtrl
                                                .text
                                                .trim(),
                                            'p_phone': phoneCtrl.text.trim(),
                                            'p_items': itemsPayload,
                                          },
                                        );
                                      } else {
                                        await _supabase.rpc(
                                          'add_items_to_order',
                                          params: {
                                            'p_order_id': appendToOrderId,
                                            'p_items': itemsPayload,
                                          },
                                        );
                                      }

                                      setState(() => _cart.clear());
                                      if (ctx.mounted) Navigator.pop(ctx);
                                      await _loadStoreData();
                                      if (mounted) {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              appendToOrderId == null
                                                  ? 'Order placed successfully!'
                                                  : 'Items added to active order!',
                                            ),
                                          ),
                                        );
                                      }
                                    } catch (e) {
                                      setSheetState(() => submitting = false);
                                      if (mounted) {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text('Order error: $e'),
                                          ),
                                        );
                                      }
                                    }
                                  },
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _openMyOrdersSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          builder: (_, scrollCtrl) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'My Orders (${_myOrders.length})',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const Divider(),
                  Expanded(
                    child: _myOrders.isEmpty
                        ? const Center(child: Text('No orders placed yet.'))
                        : ListView.builder(
                            controller: scrollCtrl,
                            itemCount: _myOrders.length,
                            itemBuilder: (_, i) {
                              final o = _myOrders[i];
                              final shortId = o['id'].toString().substring(
                                0,
                                8,
                              );
                              final items = (o['order_items'] as List?) ?? [];
                              return Card(
                                child: ExpansionTile(
                                  title: Text(
                                    'Order #$shortId • ${o['total_amount']} BDT',
                                  ),
                                  subtitle: Text(
                                    'Status: ${o['status']} • Delivery: ${o['delivery_fee']} BDT',
                                  ),
                                  children: items.map((item) {
                                    final prodName =
                                        item['products']?['name'] ?? 'Product';
                                    return ListTile(
                                      dense: true,
                                      title: Text(prodName),
                                      trailing: Text(
                                        '${item['quantity']} x ${item['unit_price']} BDT',
                                      ),
                                    );
                                  }).toList(),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final products = _filteredProducts;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Image.asset(
              'assets/images/daily_basket_logo.jpg',
              height: 32,
              errorBuilder: (_, __, ___) => const Icon(Icons.shopping_basket),
            ),
            const SizedBox(width: 8),
            const Text('Daily Basket'),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.receipt_long),
            tooltip: 'My Orders',
            onPressed: _openMyOrdersSheet,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: _loadStoreData,
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Sign out',
            onPressed: () => _supabase.auth.signOut(),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search groceries...',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (val) => setState(() => _searchQuery = val),
                  ),
                ),
                SizedBox(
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
                          onSelected: (_) =>
                              setState(() => _selectedCategoryId = null),
                        ),
                      ),
                      ..._categories.map((cat) {
                        final id = cat['id'] as String;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(cat['name'] ?? ''),
                            selected: _selectedCategoryId == id,
                            onSelected: (_) =>
                                setState(() => _selectedCategoryId = id),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
                Expanded(
                  child: products.isEmpty
                      ? const Center(
                          child: Text(
                            'No products found.\nAdd categories & products from the Inventory Manager role or Supabase Table Editor.',
                            textAlign: TextAlign.center,
                          ),
                        )
                      : GridView.builder(
                          padding: const EdgeInsets.all(12),
                          gridDelegate:
                              const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 260,
                                childAspectRatio: 0.78,
                                crossAxisSpacing: 12,
                                mainAxisSpacing: 12,
                              ),
                          itemCount: products.length,
                          itemBuilder: (_, index) {
                            final p = products[index];
                            final id = p['id'] as String;
                            final stock = (p['stock_qty'] as num).toInt();
                            final basePrice = (p['price'] as num).toDouble();
                            final effective = _effectiveUnitPrice(p);
                            final hasDiscount = effective < basePrice;
                            final inCart = _cart[id] ?? 0;
                            final imageUrl = p['image_url'] as String?;

                            return Card(
                              clipBehavior: Clip.antiAlias,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Container(
                                      width: double.infinity,
                                      color: Colors.grey.shade100,
                                      child:
                                          (imageUrl != null &&
                                              imageUrl.isNotEmpty)
                                          ? Image.network(
                                              imageUrl,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, ___) =>
                                                  const Icon(
                                                    Icons.local_grocery_store,
                                                    size: 48,
                                                  ),
                                            )
                                          : const Icon(
                                              Icons.local_grocery_store,
                                              size: 48,
                                            ),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.all(8),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          p['name'] ?? '',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Row(
                                          children: [
                                            Text(
                                              '${effective.toStringAsFixed(0)} BDT',
                                              style: const TextStyle(
                                                color: Colors.green,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            if (hasDiscount) ...[
                                              const SizedBox(width: 6),
                                              Text(
                                                '${basePrice.toStringAsFixed(0)}',
                                                style: const TextStyle(
                                                  decoration: TextDecoration
                                                      .lineThrough,
                                                  color: Colors.grey,
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        Text(
                                          stock > 0
                                              ? 'In stock: $stock'
                                              : 'Out of stock',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: stock > 0
                                                ? Colors.black54
                                                : Colors.red,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        if (inCart == 0)
                                          SizedBox(
                                            width: double.infinity,
                                            child: OutlinedButton(
                                              onPressed: stock > 0
                                                  ? () => _updateCart(p, 1)
                                                  : null,
                                              child: const Text(
                                                'Add to Basket',
                                              ),
                                            ),
                                          )
                                        else
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              IconButton(
                                                icon: const Icon(Icons.remove),
                                                onPressed: () =>
                                                    _updateCart(p, -1),
                                              ),
                                              Text(
                                                '$inCart',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              IconButton(
                                                icon: const Icon(Icons.add),
                                                onPressed: () =>
                                                    _updateCart(p, 1),
                                              ),
                                            ],
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
      floatingActionButton: _totalCartCount > 0
          ? FloatingActionButton.extended(
              onPressed: _openCartSheet,
              icon: const Icon(Icons.shopping_basket),
              label: Text(
                'Basket ($_totalCartCount) • ${_grandTotal.toStringAsFixed(0)} BDT',
              ),
            )
          : null,
    );
  }
}
