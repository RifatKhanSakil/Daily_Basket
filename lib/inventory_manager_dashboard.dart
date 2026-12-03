// lib/inventory_manager_dashboard.dart
//
// Inventory Manager dashboard for Daily Basket.
//  - Products:   list / search / filter, create & edit (with image upload to
//                the `product-images` bucket), quick stock/price edit, mark
//                Out of Stock / Available.
//  - Categories: add, rename, delete.
//  - Orders:     confirm pending orders, mark confirmed orders as packed,
//                dispatch / deliver, download invoices.
//
// Product discounts and occasional flat discounts are managed by the Admin.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'category_tree.dart';
import 'common.dart';
import 'ration_deliveries.dart';
import 'staff_orders_view.dart';
import 'units.dart';
import 'theme/app_theme.dart';
import 'widgets/appearance.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Config & helpers
// ─────────────────────────────────────────────────────────────────────────────

const String _kBucket = 'product-images';
const int _kLowStockThreshold = 10;

const String _tCategories = 'categories';
const String _tProducts = 'products';

SupabaseClient get _db => Supabase.instance.client;

double _asDouble(Object? v) => asDouble(v);
int _asInt(Object? v) => asInt(v);

/// 120 -> "120", 99.5 -> "99.50"
String _plain(double v) =>
    v == v.truncateToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

String _bdt(double v) => '৳${_plain(v)}';

String _errorText(Object e) {
  if (e is PostgrestException && e.code == '42501') {
    return 'Permission denied: ${e.message}';
  }
  return errorText(e);
}

void _toast(BuildContext context, String message, {bool error = false}) =>
    toast(context, message, error: error);

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String message,
  String action = 'Delete',
}) => confirmDialog(
  context,
  title: title,
  message: message,
  action: action,
  destructive: action == 'Delete',
);

// Validators ------------------------------------------------------------------

final _moneyFormatter = FilteringTextInputFormatter.allow(
  RegExp(r'^\d*\.?\d{0,2}'),
);

String? _validatePrice(String? v) {
  final d = double.tryParse(v?.trim() ?? '');
  if (d == null) return 'Enter a valid amount';
  if (d <= 0) return 'Must be greater than 0';
  return null;
}

String? _validateStock(String? v) {
  final n = int.tryParse(v?.trim() ?? '');
  if (n == null || n < 0) return 'Enter 0 or more';
  return null;
}

// Weight products: stock is stored in grams but edited in kg.
final _kgFormatter = FilteringTextInputFormatter.allow(
  RegExp(r'^\d*\.?\d{0,3}'),
);

String? _validateKg(String? v) {
  final d = double.tryParse(v?.trim() ?? '');
  if (d == null || d < 0) return 'Enter 0 or more (kg)';
  return null;
}

/// 12500 g → "12.5"
String _kgText(int grams) {
  final kg = grams / 1000;
  return kg == kg.truncateToDouble()
      ? kg.toStringAsFixed(0)
      : kg.toStringAsFixed(3).replaceFirst(RegExp(r'0+$'), '');
}

int _gramsFromKg(String text) => (double.parse(text.trim()) * 1000).round();

// Storage ---------------------------------------------------------------------

String _extensionOf(String fileName) {
  final dot = fileName.lastIndexOf('.');
  if (dot == -1 || dot == fileName.length - 1) return 'jpg';
  return fileName.substring(dot + 1).toLowerCase();
}

String _mimeFor(String ext) => switch (ext) {
  'png' => 'image/png',
  'webp' => 'image/webp',
  'gif' => 'image/gif',
  'heic' => 'image/heic',
  _ => 'image/jpeg',
};

/// Uploads image bytes to the `product-images` bucket and returns its public URL.
Future<String> _uploadProductImage(XFile file, Uint8List bytes) async {
  final ext = _extensionOf(file.name);
  final path = 'products/${DateTime.now().millisecondsSinceEpoch}.$ext';
  await _db.storage
      .from(_kBucket)
      .uploadBinary(
        path,
        bytes,
        fileOptions: FileOptions(
          contentType: file.mimeType ?? _mimeFor(ext),
          upsert: false,
        ),
      );
  return _db.storage.from(_kBucket).getPublicUrl(path);
}

/// Best-effort removal of an object given its public URL. Never throws.
Future<void> _deleteStorageObjectByUrl(String? publicUrl) async {
  if (publicUrl == null || publicUrl.isEmpty) return;
  final marker = '/$_kBucket/';
  final idx = publicUrl.indexOf(marker);
  if (idx == -1) return; // not one of our bucket's URLs
  final path = Uri.decodeComponent(
    publicUrl.substring(idx + marker.length).split('?').first,
  );
  try {
    await _db.storage.from(_kBucket).remove([path]);
  } catch (_) {
    // Ignore: an orphaned image is harmless.
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Models
// ─────────────────────────────────────────────────────────────────────────────

class _Category {
  const _Category({
    required this.id,
    required this.name,
    this.parentId,
    this.depth = 0,
    this.path = '',
  });

  /// [depth] and [path] ("Food › Fruits & Vegetables") come from the tree.
  factory _Category.fromMap(
    Map<String, dynamic> m, {
    int depth = 0,
    String path = '',
  }) => _Category(
    id: m['id'] as Object,
    name: (m['name'] ?? '').toString(),
    parentId: m['parent_id'],
    depth: depth,
    path: path.isEmpty ? (m['name'] ?? '').toString() : path,
  );

  final Object id;
  final String name;
  final Object? parentId;
  final int depth;
  final String path;
}

class _Product {
  const _Product({
    required this.id,
    required this.name,
    required this.price,
    required this.stockQty,
    required this.discountPercent,
    required this.isAvailable,
    this.unitType = 'piece',
    this.packSizes = const [],
    this.description,
    this.categoryId,
    this.imageUrl,
  });

  factory _Product.fromMap(Map<String, dynamic> m) => _Product(
    id: m['id'] as Object,
    name: (m['name'] ?? '').toString(),
    description: m['description']?.toString(),
    categoryId: m['category_id'],
    price: _asDouble(m['price']),
    discountPercent: _asDouble(m['discount_percent']),
    stockQty: _asInt(m['stock_quantity']),
    isAvailable: m['is_available'] != false,
    unitType: m['unit_type'] == 'weight' ? 'weight' : 'piece',
    packSizes: packSizesOf(m),
    imageUrl: m['image_url']?.toString(),
  );

  final Object id;
  final String name;
  final String? description;
  final Object? categoryId;
  final double price;
  final double discountPercent;
  final int stockQty;
  final bool isAvailable;

  /// 'piece', or 'weight' (price per kg, [stockQty] in grams).
  final String unitType;

  /// Pack sizes in grams (weight products).
  final List<int> packSizes;
  final String? imageUrl;

  bool get isWeight => unitType == 'weight';

  bool get hasDiscount => discountPercent > 0;

  double get effectivePrice => round2(price * (1 - discountPercent / 100));

  /// Can be bought: switched on and at least a piece / the smallest pack.
  bool get sellable =>
      isAvailable && stockQty >= (isWeight ? packSizes.first : 1);

  /// Low: ≤ 10 pieces, or ≤ 10 kg for weight products.
  bool get isLow =>
      stockQty <= (isWeight ? _kLowStockThreshold * 1000 : _kLowStockThreshold);

  /// "12.5 kg" / "40"
  String get stockText => isWeight ? packLabel(stockQty) : '$stockQty';

  /// "৳100 / kg" style suffix for the price.
  String get priceSuffix => isWeight ? ' / kg' : '';
}

// ─────────────────────────────────────────────────────────────────────────────
// Dashboard screen
// ─────────────────────────────────────────────────────────────────────────────

class InventoryManagerDashboardScreen extends StatefulWidget {
  const InventoryManagerDashboardScreen({super.key, this.embedded = false});

  /// True when opened from the admin dashboard (no sign-out button).
  final bool embedded;

  @override
  State<InventoryManagerDashboardScreen> createState() =>
      _InventoryManagerDashboardScreenState();
}

class _InventoryManagerDashboardScreenState
    extends State<InventoryManagerDashboardScreen> {
  List<_Category> _categories = const [];
  CategoryTree _tree = CategoryTree(const []);
  List<_Product> _products = const [];
  bool _loading = true;
  String? _error;
  VoidCallback? _unsubscribe;

  @override
  void initState() {
    super.initState();
    _loadAll(showSpinner: false); // _loading is already true
    // Live stock: orders deduct / cancellations restore inventory.
    _unsubscribe = listenToTables('inventory', ['products'], _reload);
  }

  @override
  void dispose() {
    _unsubscribe?.call();
    super.dispose();
  }

  Future<void> _loadAll({bool showSpinner = true}) async {
    if (showSpinner) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final cats = await _db.from(_tCategories).select().order('name');
      final prods = await _db.from(_tProducts).select().order('name');
      final tree = CategoryTree(List<Map<String, dynamic>>.from(cats));

      if (!mounted) return;
      setState(() {
        _tree = tree;
        // Tree order (parents before children) with depth and full path.
        _categories = [
          for (final (c, depth) in tree.flatten())
            _Category.fromMap(c, depth: depth, path: tree.pathLabel(c['id'])),
        ];
        _products = prods.map(_Product.fromMap).toList();
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _errorText(e);
      });
    }
  }

  Future<void> _reload() => _loadAll(showSpinner: false);

  Future<void> _signOut() async {
    try {
      await _db.auth.signOut();
    } catch (e) {
      if (mounted) _toast(context, _errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null) {
      body = _ErrorView(message: _error!, onRetry: () => _loadAll());
    } else {
      body = TabBarView(
        children: [
          _ProductsTab(
            products: _products,
            categories: _categories,
            tree: _tree,
            onChanged: _reload,
          ),
          _CategoriesTab(
            categories: _categories,
            products: _products,
            tree: _tree,
            onChanged: _reload,
          ),
          StaffOrdersView(
            role: widget.embedded ? 'admin' : 'inventory_manager',
          ),
        ],
      );
    }

    return DefaultTabController(
      length: 3,
      initialIndex: widget.embedded ? 0 : 2,
      child: Scaffold(
        appBar: AppBar(
          title: BrandTitle(
            subtitle: widget.embedded ? 'Inventory' : 'Inventory Manager',
          ),
          actions: [
            IconButton(
              tooltip: 'Ration deliveries',
              icon: const Icon(Icons.calendar_month_outlined),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const RationDeliveriesScreen(),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Refresh',
              icon: const Icon(Icons.refresh),
              onPressed: _loading ? null : () => _loadAll(),
            ),
            if (!widget.embedded) const AppearanceButton(),
            if (!widget.embedded)
              IconButton(
                tooltip: 'Sign out',
                icon: const Icon(Icons.logout),
                onPressed: _signOut,
              ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.inventory_2_outlined), text: 'Products'),
              Tab(icon: Icon(Icons.category_outlined), text: 'Categories'),
              Tab(icon: Icon(Icons.receipt_long_outlined), text: 'Orders'),
            ],
          ),
        ),
        body: body,
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline,
              size: 48,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Scrollable empty-state so RefreshIndicator still works.
class _EmptyList extends StatelessWidget {
  const _EmptyList({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 120),
        Icon(icon, size: 56, color: Theme.of(context).colorScheme.outline),
        const SizedBox(height: 12),
        Text(message, textAlign: TextAlign.center),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Products tab
// ─────────────────────────────────────────────────────────────────────────────

class _ProductsTab extends StatefulWidget {
  const _ProductsTab({
    required this.products,
    required this.categories,
    required this.tree,
    required this.onChanged,
  });

  final List<_Product> products;
  final List<_Category> categories;
  final CategoryTree tree;
  final Future<void> Function() onChanged;

  @override
  State<_ProductsTab> createState() => _ProductsTabState();
}

class _ProductsTabState extends State<_ProductsTab> {
  final _search = TextEditingController();
  Object? _categoryFilter;

  /// null = all, 'low' = low but still sellable, 'out' = cannot be bought.
  String? _stockFilter;
  bool _lowestFirst = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<_Product> get _visible {
    final q = _search.text.trim().toLowerCase();
    final list = widget.products.where((p) {
      if (q.isNotEmpty && !p.name.toLowerCase().contains(q)) return false;
      // A main group (e.g. Food) includes everything below it.
      if (_categoryFilter != null &&
          !widget.tree.subtreeIds(_categoryFilter).contains(p.categoryId)) {
        return false;
      }
      if (_stockFilter == 'low' && !(p.sellable && p.isLow)) return false;
      if (_stockFilter == 'out' && p.sellable) return false;
      return true;
    }).toList();
    if (_lowestFirst) {
      // Out of stock first, then the smallest stock (kg compared to pieces).
      double level(_Product p) => !p.sellable
          ? -1
          : (p.isWeight ? p.stockQty / 1000 : p.stockQty * 1.0);
      list.sort((a, b) => level(a).compareTo(level(b)));
    }
    return list;
  }

  String _categoryName(Object? id) {
    final path = widget.tree.pathLabel(id);
    return path.isEmpty ? 'Uncategorized' : path;
  }

  Future<void> _openForm([_Product? product]) async {
    if (widget.categories.isEmpty) {
      _toast(context, 'Create a category first (Categories tab).');
      return;
    }
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            _ProductFormPage(product: product, categories: widget.categories),
      ),
    );
    if (saved == true) {
      await widget.onChanged();
      if (mounted) {
        _toast(
          context,
          product == null ? 'Product created' : 'Product updated',
        );
      }
    }
  }

  Future<void> _quickUpdate(_Product p) async {
    final updated = await showDialog<bool>(
      context: context,
      builder: (_) => _QuickUpdateDialog(product: p),
    );
    if (updated == true) {
      await widget.onChanged();
      if (mounted) _toast(context, '${p.name} updated');
    }
  }

  Future<void> _toggleAvailable(_Product p) async {
    try {
      await _db
          .from(_tProducts)
          .update({'is_available': !p.isAvailable})
          .eq('id', p.id);
      await widget.onChanged();
      if (mounted) {
        _toast(
          context,
          p.isAvailable
              ? '${p.name} marked Out of Stock'
              : '${p.name} is available again',
        );
      }
    } catch (e) {
      if (mounted) _toast(context, _errorText(e), error: true);
    }
  }

  Future<void> _delete(_Product p) async {
    final ok = await _confirm(
      context,
      title: 'Delete product?',
      message:
          '"${p.name}" will be removed. Products that appear in past orders '
          'cannot be deleted — set their stock to 0 instead.',
    );
    if (!ok || !mounted) return;
    try {
      await _db.from(_tProducts).delete().eq('id', p.id);
      await _deleteStorageObjectByUrl(p.imageUrl);
      await widget.onChanged();
      if (mounted) _toast(context, 'Product deleted');
    } catch (e) {
      if (mounted) _toast(context, _errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _visible;
    final lowCount = widget.products.where((p) => p.sellable && p.isLow).length;
    final outCount = widget.products.where((p) => !p.sellable).length;
    void pick(String? f) =>
        setState(() => _stockFilter = _stockFilter == f ? null : f);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_products',
        onPressed: () => _openForm(),
        icon: const Icon(Icons.add),
        label: const Text('Product'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Search products',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear',
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _search.clear();
                          setState(() {});
                        },
                      ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Row(
              children: [
                _StatTile(
                  label: 'All products',
                  count: widget.products.length,
                  icon: Icons.inventory_2_outlined,
                  color: Theme.of(context).colorScheme.primary,
                  selected: _stockFilter == null,
                  onTap: () => setState(() => _stockFilter = null),
                ),
                const SizedBox(width: 8),
                _StatTile(
                  label: 'Low stock',
                  count: lowCount,
                  icon: Icons.warning_amber_rounded,
                  color: _StockColors.onPage(_StockColors.low),
                  selected: _stockFilter == 'low',
                  onTap: () => pick('low'),
                ),
                const SizedBox(width: 8),
                _StatTile(
                  label: 'Out of stock',
                  count: outCount,
                  icon: Icons.remove_shopping_cart_outlined,
                  color: _StockColors.onPage(_StockColors.out),
                  selected: _stockFilter == 'out',
                  onTap: () => pick('out'),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                FilterChip(
                  avatar: const Icon(Icons.sort_rounded, size: 18),
                  label: const Text('Lowest stock first'),
                  selected: _lowestFirst,
                  showCheckmark: false,
                  onSelected: (v) => setState(() => _lowestFirst = v),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('All'),
                  selected: _categoryFilter == null,
                  onSelected: (_) => setState(() => _categoryFilter = null),
                ),
                // Main groups only; each includes its sub-categories.
                for (final c in widget.categories.where((c) => c.depth == 0))
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ChoiceChip(
                      label: Text(c.name),
                      selected: _categoryFilter == c.id,
                      onSelected: (_) => setState(() => _categoryFilter = c.id),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: widget.onChanged,
              child: items.isEmpty
                  ? const _EmptyList(
                      icon: Icons.inventory_2_outlined,
                      message: 'No products match.',
                    )
                  : ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.only(top: 4, bottom: 96),
                      itemCount: items.length,
                      itemBuilder: (context, index) {
                        final p = items[index];
                        return _ProductTile(
                          product: p,
                          categoryName: _categoryName(p.categoryId),
                          onTap: () => _quickUpdate(p),
                          onEdit: () => _openForm(p),
                          onToggleAvailable: () => _toggleAvailable(p),
                          onDelete: () => _delete(p),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Stock colours: red for low and out of stock, green when healthy.
abstract final class _StockColors {
  static const low = Color(0xFFC62828);
  static const out = Color(0xFF8E1B1B);
  static Color get lowBg =>
      AppColors.isDark ? const Color(0xFF33201F) : const Color(0xFFFFEBEE);
  static Color get lowBorder =>
      AppColors.isDark ? const Color(0xFF6E3835) : const Color(0xFFF5B5B5);
  static Color get ok => AppColors.success;
  static Color get okBg => AppColors.successBg;

  /// [low] and [out] are fills behind white text; as text or icons on the
  /// page they need to be lighter in dark mode.
  static Color onPage(Color c) =>
      AppColors.isDark ? Color.lerp(c, Colors.white, 0.45)! : c;
}

class _ProductTile extends StatelessWidget {
  const _ProductTile({
    required this.product,
    required this.categoryName,
    required this.onTap,
    required this.onEdit,
    required this.onToggleAvailable,
    required this.onDelete,
  });

  final _Product product;
  final String categoryName;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onToggleAvailable;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final needsStock = !product.sellable || product.isLow;
    final radius = BorderRadius.circular(18);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: Material(
        color: needsStock ? _StockColors.lowBg : theme.colorScheme.surface,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: needsStock
                    ? _StockColors.lowBorder
                    : AppColors.borderCard,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 2, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ProductThumb(url: product.imageUrl),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          product.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          categoryName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: _bdt(product.effectivePrice),
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      color: theme.colorScheme.primary,
                                    ),
                                  ),
                                  TextSpan(
                                    text: product.priceSuffix,
                                    style: theme.textTheme.bodySmall,
                                  ),
                                  if (product.hasDiscount) ...[
                                    const TextSpan(text: ' '),
                                    TextSpan(
                                      text: _bdt(product.price),
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            decoration:
                                                TextDecoration.lineThrough,
                                          ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            if (product.hasDiscount)
                              _Pill(
                                text: '-${pct(product.discountPercent)}%',
                                bg: AppColors.butterLight,
                                fg: AppColors.promoBrown,
                              ),
                            _StockBadge(product: product),
                          ],
                        ),
                        if (needsStock) ...[
                          const SizedBox(height: 8),
                          SizedBox(
                            height: 32,
                            child: FilledButton.tonalIcon(
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 32),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                backgroundColor: _StockColors.low,
                                foregroundColor: Colors.white,
                                textStyle: theme.textTheme.labelMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              onPressed: onTap,
                              icon: const Icon(
                                Icons.add_box_outlined,
                                size: 16,
                              ),
                              label: const Text('Restock'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  _menu(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _menu() {
    return PopupMenuButton<String>(
      tooltip: 'More',
      onSelected: (value) {
        switch (value) {
          case 'quick':
            onTap();
          case 'edit':
            onEdit();
          case 'toggle':
            onToggleAvailable();
          case 'delete':
            onDelete();
        }
      },
      itemBuilder: (context) => [
        const PopupMenuItem(
          value: 'quick',
          child: ListTile(
            leading: Icon(Icons.tune),
            title: Text('Stock & price'),
          ),
        ),
        const PopupMenuItem(
          value: 'edit',
          child: ListTile(
            leading: Icon(Icons.edit_outlined),
            title: Text('Edit details'),
          ),
        ),
        PopupMenuItem(
          value: 'toggle',
          child: ListTile(
            leading: Icon(
              product.isAvailable
                  ? Icons.remove_shopping_cart_outlined
                  : Icons.add_shopping_cart,
            ),
            title: Text(
              product.isAvailable ? 'Mark Out of Stock' : 'Mark Available',
            ),
          ),
        ),
        const PopupMenuItem(
          value: 'delete',
          child: ListTile(
            leading: Icon(Icons.delete_outline),
            title: Text('Delete'),
          ),
        ),
      ],
    );
  }
}

class _ProductThumb extends StatelessWidget {
  const _ProductThumb({this.url});

  final String? url;
  final double size = 56;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: Icon(Icons.image_outlined, color: scheme.outline),
    );
    final u = url;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: size,
        height: size,
        child: (u == null || u.isEmpty)
            ? placeholder
            : Image.network(
                u,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => placeholder,
              ),
      ),
    );
  }
}

class _StockBadge extends StatelessWidget {
  const _StockBadge({required this.product});

  final _Product product;

  @override
  Widget build(BuildContext context) {
    final p = product;
    final stock = p.stockText;
    final (String label, IconData icon, Color bg, Color fg) = !p.isAvailable
        ? (
            'Marked out of stock ($stock)',
            Icons.block_rounded,
            _StockColors.out,
            Colors.white,
          )
        : !p.sellable
        ? (
            'Out of stock',
            Icons.remove_shopping_cart_outlined,
            _StockColors.out,
            Colors.white,
          )
        : p.isLow
        ? (
            'Low stock: $stock',
            Icons.warning_amber_rounded,
            _StockColors.low,
            Colors.white,
          )
        : (
            'In stock: $stock',
            Icons.check_circle_outline_rounded,
            _StockColors.okBg,
            _StockColors.ok,
          );
    return _Pill(text: label, icon: icon, bg: bg, fg: fg);
  }
}

/// Small rounded label with an optional icon.
class _Pill extends StatelessWidget {
  const _Pill({
    required this.text,
    required this.bg,
    required this.fg,
    this.icon,
  });

  final String text;
  final IconData? icon;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: fg,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tappable count at the top of the Products tab; filters the list.
class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.count,
    required this.icon,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final IconData icon;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final radius = BorderRadius.circular(16);
    final ink = _StockColors.onPage(color);
    return Expanded(
      child: Material(
        color: selected ? color : color.withValues(alpha: 0.08),
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 18, color: selected ? Colors.white : ink),
                const SizedBox(height: 6),
                Text(
                  '$count',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: selected ? Colors.white : ink,
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: selected
                        ? Colors.white.withValues(alpha: 0.9)
                        : theme.colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Quick stock / price / discount dialog ---------------------------------------

class _QuickUpdateDialog extends StatefulWidget {
  const _QuickUpdateDialog({required this.product});

  final _Product product;

  @override
  State<_QuickUpdateDialog> createState() => _QuickUpdateDialogState();
}

class _QuickUpdateDialogState extends State<_QuickUpdateDialog> {
  final _formKey = GlobalKey<FormState>();
  bool get _weight => widget.product.isWeight;

  /// Pieces, or kg for weight products.
  late final TextEditingController _stock = TextEditingController(
    text: _weight
        ? _kgText(widget.product.stockQty)
        : '${widget.product.stockQty}',
  );
  late final TextEditingController _price = TextEditingController(
    text: _plain(widget.product.price),
  );
  late bool _available = widget.product.isAvailable;
  bool _saving = false;

  @override
  void dispose() {
    _stock.dispose();
    _price.dispose();
    super.dispose();
  }

  /// [delta] pieces, or [delta] kg for weight products.
  void _bumpStock(int delta) {
    if (_weight) {
      final grams = (double.tryParse(_stock.text.trim()) ?? 0) * 1000;
      final next = grams + delta * 1000;
      _stock.text = _kgText(next < 0 ? 0 : next.round());
      return;
    }
    final current = int.tryParse(_stock.text.trim()) ?? 0;
    final next = current + delta < 0 ? 0 : current + delta;
    _stock.text = '$next';
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      await _db
          .from(_tProducts)
          .update({
            'stock_quantity': _weight
                ? _gramsFromKg(_stock.text)
                : int.parse(_stock.text.trim()),
            'price': double.parse(_price.text.trim()),
            'is_available': _available,
          })
          .eq('id', widget.product.id);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _toast(context, _errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.product.name),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  IconButton.outlined(
                    tooltip: _weight ? '-1 kg' : '-1',
                    onPressed: _saving ? null : () => _bumpStock(-1),
                    icon: const Icon(Icons.remove),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      controller: _stock,
                      enabled: !_saving,
                      textAlign: TextAlign.center,
                      keyboardType: _weight
                          ? const TextInputType.numberWithOptions(decimal: true)
                          : TextInputType.number,
                      inputFormatters: [
                        _weight
                            ? _kgFormatter
                            : FilteringTextInputFormatter.digitsOnly,
                      ],
                      decoration: InputDecoration(
                        labelText: _weight ? 'Stock (kg)' : 'Stock qty',
                        suffixText: _weight ? 'kg' : null,
                      ),
                      validator: _weight ? _validateKg : _validateStock,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    tooltip: _weight ? '+1 kg' : '+1',
                    onPressed: _saving ? null : () => _bumpStock(1),
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final delta in const [-10, 10, 50])
                    ActionChip(
                      label: Text(
                        '${delta > 0 ? '+' : ''}$delta${_weight ? ' kg' : ''}',
                      ),
                      onPressed: _saving ? null : () => _bumpStock(delta),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _price,
                enabled: !_saving,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [_moneyFormatter],
                decoration: InputDecoration(
                  labelText: _weight ? 'Price per kg (BDT)' : 'Price (BDT)',
                  prefixText: '৳ ',
                ),
                validator: _validatePrice,
              ),
              if (widget.product.hasDiscount)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Admin discount: ${pct(widget.product.discountPercent)}% '
                    '→ customers pay ${_bdt(widget.product.effectivePrice)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              const SizedBox(height: 4),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Available for sale'),
                subtitle: const Text('Turn off to mark as Out of Stock'),
                value: _available,
                onChanged: _saving
                    ? null
                    : (v) => setState(() => _available = v),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save'),
        ),
      ],
    );
  }
}

// Create / edit product page --------------------------------------------------

class _ProductFormPage extends StatefulWidget {
  const _ProductFormPage({required this.categories, this.product});

  final _Product? product;
  final List<_Category> categories;

  @override
  State<_ProductFormPage> createState() => _ProductFormPageState();
}

class _ProductFormPageState extends State<_ProductFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _description;
  late final TextEditingController _price;
  late final TextEditingController _stock;
  late bool _available;
  Object? _categoryId;

  /// 'piece' or 'weight' (price per kg, stock in kg, pack sizes).
  late String _unitType;
  late Set<int> _packs;
  String? _packError;

  bool get _weight => _unitType == 'weight';

  XFile? _pickedFile;
  Uint8List? _pickedBytes;
  bool _removeImage = false;
  bool _saving = false;

  bool get _isEdit => widget.product != null;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _name = TextEditingController(text: p?.name ?? '');
    _description = TextEditingController(text: p?.description ?? '');
    _price = TextEditingController(text: p == null ? '' : _plain(p.price));
    _available = p?.isAvailable ?? true;
    _unitType = p?.unitType ?? 'piece';
    _packs = {...?p?.packSizes};
    if (_packs.isEmpty) _packs = {250, 500, 1000};
    _stock = TextEditingController(
      text: p == null
          ? '0'
          : (p.isWeight ? _kgText(p.stockQty) : '${p.stockQty}'),
    );
    // Only preselect if the category still exists (avoids Dropdown assertion).
    final catId = p?.categoryId;
    _categoryId = widget.categories.any((c) => c.id == catId) ? catId : null;
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _price.dispose();
    _stock.dispose();
    super.dispose();
  }

  Future<void> _chooseImageSource() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Gallery'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Camera'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
          ],
        ),
      ),
    );
    if (source != null) await _pickImage(source);
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 85,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _pickedFile = file;
        _pickedBytes = bytes;
        _removeImage = false;
      });
    } catch (e) {
      if (mounted) {
        _toast(context, 'Could not pick image: ${_errorText(e)}', error: true);
      }
    }
  }

  void _clearImage() {
    setState(() {
      _pickedFile = null;
      _pickedBytes = null;
      _removeImage = true;
    });
  }

  Future<void> _save() async {
    final formOk = _formKey.currentState?.validate() ?? false;
    if (_weight && _packs.isEmpty) {
      setState(() => _packError = 'Choose at least one pack size');
      return;
    }
    if (!formOk) return;
    setState(() => _saving = true);

    final existing = widget.product;
    String? uploadedUrl;
    try {
      String? imageUrl = _removeImage ? null : existing?.imageUrl;
      final file = _pickedFile;
      final bytes = _pickedBytes;
      if (file != null && bytes != null) {
        uploadedUrl = await _uploadProductImage(file, bytes);
        imageUrl = uploadedUrl;
      }

      final description = _description.text.trim();
      final payload = <String, dynamic>{
        'name': _name.text.trim(),
        'description': description.isEmpty ? null : description,
        'category_id': _categoryId,
        'price': double.parse(_price.text.trim()),
        'unit_type': _unitType,
        'pack_sizes_g': _weight ? (_packs.toList()..sort()) : <int>[],
        // Weight products keep stock in grams.
        'stock_quantity': _weight
            ? _gramsFromKg(_stock.text)
            : int.parse(_stock.text.trim()),
        'is_available': _available,
        'image_url': imageUrl,
      };

      if (existing == null) {
        await _db.from(_tProducts).insert(payload);
      } else {
        await _db.from(_tProducts).update(payload).eq('id', existing.id);
        // Old image replaced or removed → clean it up.
        if (existing.imageUrl != null && existing.imageUrl != imageUrl) {
          await _deleteStorageObjectByUrl(existing.imageUrl);
        }
      }

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      // Don't leave an orphaned upload behind if the DB write failed.
      if (uploadedUrl != null) await _deleteStorageObjectByUrl(uploadedUrl);
      if (!mounted) return;
      setState(() => _saving = false);
      _toast(context, _errorText(e), error: true);
    }
  }

  Widget _imagePreview() {
    final scheme = Theme.of(context).colorScheme;
    final bytes = _pickedBytes;
    final url = widget.product?.imageUrl;
    final Widget image;
    if (bytes != null) {
      image = Image.memory(bytes, fit: BoxFit.cover);
    } else if (!_removeImage && url != null && url.isNotEmpty) {
      image = Image.network(
        url,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) =>
            Icon(Icons.broken_image_outlined, size: 48, color: scheme.outline),
      );
    } else {
      image = Icon(
        Icons.add_photo_alternate_outlined,
        size: 48,
        color: scheme.outline,
      );
    }
    final hasImage =
        bytes != null || (!_removeImage && url != null && url.isNotEmpty);

    return Column(
      children: [
        InkWell(
          onTap: _saving ? null : _chooseImageSource,
          borderRadius: BorderRadius.circular(12),
          child: Ink(
            height: 180,
            width: double.infinity,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Center(child: image),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextButton.icon(
              onPressed: _saving ? null : _chooseImageSource,
              icon: const Icon(Icons.upload_outlined),
              label: Text(hasImage ? 'Change photo' : 'Add photo'),
            ),
            if (hasImage)
              TextButton.icon(
                onPressed: _saving ? null : _clearImage,
                icon: const Icon(Icons.delete_outline),
                label: const Text('Remove'),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(title: Text(_isEdit ? 'Edit product' : 'New product')),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _imagePreview(),
              const SizedBox(height: 16),
              TextFormField(
                controller: _name,
                enabled: !_saving,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Product name',
                  border: OutlineInputBorder(),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Name is required' : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<Object>(
                initialValue: _categoryId,
                decoration: const InputDecoration(
                  labelText: 'Category',
                  border: OutlineInputBorder(),
                ),
                isExpanded: true,
                items: [
                  // Indented tree: Food / Fruits & Vegetables / Fresh ...
                  for (final c in widget.categories)
                    DropdownMenuItem<Object>(
                      value: c.id,
                      child: Text(
                        '${'    ' * c.depth}${c.name}',
                        overflow: TextOverflow.ellipsis,
                        style: c.depth == 0
                            ? const TextStyle(fontWeight: FontWeight.w700)
                            : null,
                      ),
                    ),
                ],
                selectedItemBuilder: (context) => [
                  for (final c in widget.categories)
                    Text(c.path, overflow: TextOverflow.ellipsis),
                ],
                onChanged: _saving
                    ? null
                    : (v) => setState(() => _categoryId = v),
                validator: (v) => v == null ? 'Choose a category' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _description,
                enabled: !_saving,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              Text('Sold by', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'piece',
                    icon: Icon(Icons.inventory_2_outlined),
                    label: Text('Piece'),
                  ),
                  ButtonSegment(
                    value: 'weight',
                    icon: Icon(Icons.scale_outlined),
                    label: Text('Weight (kg)'),
                  ),
                ],
                selected: {_unitType},
                onSelectionChanged: _saving
                    ? null
                    : (v) => setState(() {
                        final toWeight = v.first == 'weight';
                        if (toWeight != _weight) {
                          // Convert the stock figure between pieces and kg.
                          final n = double.tryParse(_stock.text.trim()) ?? 0;
                          _stock.text = toWeight
                              ? _kgText((n * 1000).round())
                              : '${n.round()}';
                        }
                        _unitType = v.first;
                      }),
              ),
              if (_weight) ...[
                const SizedBox(height: 12),
                Text(
                  'Pack sizes customers can choose',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final g in const [100, 250, 500, 1000, 2000, 5000])
                      FilterChip(
                        label: Text(packLabel(g)),
                        selected: _packs.contains(g),
                        onSelected: _saving
                            ? null
                            : (on) => setState(() {
                                on ? _packs.add(g) : _packs.remove(g);
                                _packError = null;
                              }),
                      ),
                  ],
                ),
                if (_packError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4, left: 4),
                    child: Text(
                      _packError!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _price,
                      enabled: !_saving,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [_moneyFormatter],
                      decoration: InputDecoration(
                        labelText: _weight ? 'Price per kg' : 'Price',
                        prefixText: '৳ ',
                        border: const OutlineInputBorder(),
                      ),
                      validator: _validatePrice,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _stock,
                      enabled: !_saving,
                      keyboardType: _weight
                          ? const TextInputType.numberWithOptions(decimal: true)
                          : TextInputType.number,
                      inputFormatters: [
                        _weight
                            ? _kgFormatter
                            : FilteringTextInputFormatter.digitsOnly,
                      ],
                      decoration: InputDecoration(
                        labelText: _weight ? 'Stock (kg)' : 'Stock quantity',
                        suffixText: _weight ? 'kg' : null,
                        border: const OutlineInputBorder(),
                      ),
                      validator: _weight ? _validateKg : _validateStock,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Available for sale'),
                subtitle: const Text(
                  'Turn off to mark as Out of Stock. Discounts are set by '
                  'the Admin.',
                ),
                value: _available,
                onChanged: _saving
                    ? null
                    : (v) => setState(() => _available = v),
              ),
            ],
          ),
        ),
        // Pinned below the form and kept clear of the phone's navigation bar.
        bottomNavigationBar: SafeArea(
          // Extra lift so the button clears the 3-button / gesture bar.
          minimum: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          child: FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_outlined),
            label: Text(_isEdit ? 'Save changes' : 'Create product'),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Categories tab
// ─────────────────────────────────────────────────────────────────────────────

class _CategoriesTab extends StatelessWidget {
  const _CategoriesTab({
    required this.categories,
    required this.products,
    required this.tree,
    required this.onChanged,
  });

  /// In tree order (parents first), with depth and path.
  final List<_Category> categories;
  final List<_Product> products;
  final CategoryTree tree;
  final Future<void> Function() onChanged;

  /// Products in this category and every sub-category.
  int _productCount(Object id) {
    final ids = tree.subtreeIds(id);
    return products.where((p) => ids.contains(p.categoryId)).length;
  }

  Future<void> _addOrEdit(
    BuildContext context, {
    _Category? category,
    Object? parentId,
  }) async {
    final result = await showDialog<(String, Object?)>(
      context: context,
      builder: (_) => _CategoryDialog(
        category: category,
        initialParent: category?.parentId ?? parentId,
        categories: categories,
        tree: tree,
      ),
    );
    if (result == null || !context.mounted) return;
    final (name, parent) = result;
    try {
      if (category == null) {
        await _db.from(_tCategories).insert({
          'name': name,
          'parent_id': parent,
          // New categories go to the end of their group.
          'sort_order': tree.childrenOf(parent).length + 1,
        });
      } else {
        await _db
            .from(_tCategories)
            .update({'name': name, 'parent_id': parent})
            .eq('id', category.id);
      }
      await onChanged();
      if (context.mounted) {
        _toast(context, category == null ? 'Category added' : 'Category saved');
      }
    } catch (e) {
      if (context.mounted) _toast(context, _errorText(e), error: true);
    }
  }

  Future<void> _delete(BuildContext context, _Category c) async {
    final subs = tree.childrenOf(c.id).length;
    if (subs > 0) {
      _toast(
        context,
        'Delete or move the $subs sub-categor${subs == 1 ? 'y' : 'ies'} of '
        '"${c.name}" first.',
        error: true,
      );
      return;
    }
    final count = products.where((p) => p.categoryId == c.id).length;
    if (count > 0) {
      _toast(
        context,
        'Move or delete the $count product(s) in "${c.name}" first.',
        error: true,
      );
      return;
    }
    final ok = await _confirm(
      context,
      title: 'Delete category?',
      message: '"${c.path}" will be removed.',
    );
    if (!ok || !context.mounted) return;
    try {
      await _db.from(_tCategories).delete().eq('id', c.id);
      await onChanged();
      if (context.mounted) _toast(context, 'Category deleted');
    } catch (e) {
      if (context.mounted) _toast(context, _errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_categories',
        onPressed: () => _addOrEdit(context),
        icon: const Icon(Icons.add),
        label: const Text('Category'),
      ),
      body: RefreshIndicator(
        onRefresh: onChanged,
        child: categories.isEmpty
            ? const _EmptyList(
                icon: Icons.category_outlined,
                message: 'No categories yet.\nTap “Category” to add one.',
              )
            : ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 96),
                itemCount: categories.length,
                separatorBuilder: (context, index) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final c = categories[index];
                  final count = _productCount(c.id);
                  final subs = tree.childrenOf(c.id).length;
                  final top = c.depth == 0;
                  return ListTile(
                    contentPadding: EdgeInsets.only(
                      left: 16.0 + c.depth * 24,
                      right: 4,
                    ),
                    leading: top
                        ? CircleAvatar(
                            child: Text(
                              c.name.isEmpty ? '?' : c.name[0].toUpperCase(),
                            ),
                          )
                        : Icon(
                            subs > 0
                                ? Icons.folder_outlined
                                : Icons.subdirectory_arrow_right_rounded,
                            color: scheme.outline,
                          ),
                    title: Text(
                      c.name,
                      style: top
                          ? const TextStyle(fontWeight: FontWeight.w700)
                          : null,
                    ),
                    subtitle: Text(
                      [
                        '$count product${count == 1 ? '' : 's'}',
                        if (subs > 0)
                          '$subs sub-categor${subs == 1 ? 'y' : 'ies'}',
                      ].join(' · '),
                    ),
                    onTap: () => _addOrEdit(context, category: c),
                    trailing: PopupMenuButton<String>(
                      tooltip: 'More',
                      onSelected: (v) => switch (v) {
                        'sub' => _addOrEdit(context, parentId: c.id),
                        'edit' => _addOrEdit(context, category: c),
                        _ => _delete(context, c),
                      },
                      itemBuilder: (context) => const [
                        PopupMenuItem(
                          value: 'sub',
                          child: ListTile(
                            leading: Icon(Icons.create_new_folder_outlined),
                            title: Text('Add sub-category'),
                          ),
                        ),
                        PopupMenuItem(
                          value: 'edit',
                          child: ListTile(
                            leading: Icon(Icons.edit_outlined),
                            title: Text('Rename / move'),
                          ),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: ListTile(
                            leading: Icon(Icons.delete_outline),
                            title: Text('Delete'),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}

/// Name + optional parent ("Top level" or any category that isn't this one
/// or below it). Pops with (name, parentId).
class _CategoryDialog extends StatefulWidget {
  const _CategoryDialog({
    required this.categories,
    required this.tree,
    this.category,
    this.initialParent,
  });

  final List<_Category> categories;
  final CategoryTree tree;
  final _Category? category;
  final Object? initialParent;

  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller = TextEditingController(
    text: widget.category?.name ?? '',
  );
  late Object? _parent = widget.initialParent;

  /// A category can't be moved under itself or its own sub-categories.
  late final Set<Object?> _blocked = widget.category == null
      ? const {}
      : widget.tree.subtreeIds(widget.category!.id);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState?.validate() ?? false) {
      Navigator.of(context).pop((_controller.text.trim(), _parent));
    }
  }

  @override
  Widget build(BuildContext context) {
    final options = widget.categories
        .where((c) => !_blocked.contains(c.id))
        .toList();
    if (!options.any((c) => c.id == _parent)) _parent = null;
    return AlertDialog(
      title: Text(widget.category == null ? 'New category' : 'Edit category'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _controller,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Category name'),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Required' : null,
              onFieldSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<Object?>(
              initialValue: _parent,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Inside'),
              items: [
                const DropdownMenuItem<Object?>(
                  value: null,
                  child: Text('Top level (main group)'),
                ),
                for (final c in options)
                  DropdownMenuItem<Object?>(
                    value: c.id,
                    child: Text(
                      '${'    ' * c.depth}${c.name}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              selectedItemBuilder: (context) => [
                const Text('Top level (main group)'),
                for (final c in options)
                  Text(c.path, overflow: TextOverflow.ellipsis),
              ],
              onChanged: (v) => setState(() => _parent = v),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Save')),
      ],
    );
  }
}
