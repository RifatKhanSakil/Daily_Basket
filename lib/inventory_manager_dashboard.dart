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

import 'common.dart';
import 'staff_orders_view.dart';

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
  const _Category({required this.id, required this.name});

  factory _Category.fromMap(Map<String, dynamic> m) =>
      _Category(id: m['id'] as Object, name: (m['name'] ?? '').toString());

  final Object id;
  final String name;
}

class _Product {
  const _Product({
    required this.id,
    required this.name,
    required this.price,
    required this.stockQty,
    required this.discountPercent,
    required this.isAvailable,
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
  final String? imageUrl;

  bool get hasDiscount => discountPercent > 0;

  double get effectivePrice => round2(price * (1 - discountPercent / 100));

  bool get sellable => isAvailable && stockQty > 0;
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

      if (!mounted) return;
      setState(() {
        _categories = cats.map(_Category.fromMap).toList();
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
            onChanged: _reload,
          ),
          _CategoriesTab(
            categories: _categories,
            products: _products,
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
              tooltip: 'Refresh',
              icon: const Icon(Icons.refresh),
              onPressed: _loading ? null : () => _loadAll(),
            ),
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
    required this.onChanged,
  });

  final List<_Product> products;
  final List<_Category> categories;
  final Future<void> Function() onChanged;

  @override
  State<_ProductsTab> createState() => _ProductsTabState();
}

class _ProductsTabState extends State<_ProductsTab> {
  final _search = TextEditingController();
  Object? _categoryFilter;
  bool _lowStockOnly = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<_Product> get _visible {
    final q = _search.text.trim().toLowerCase();
    return widget.products.where((p) {
      if (q.isNotEmpty && !p.name.toLowerCase().contains(q)) return false;
      if (_categoryFilter != null && p.categoryId != _categoryFilter) {
        return false;
      }
      if (_lowStockOnly && p.sellable && p.stockQty > _kLowStockThreshold) {
        return false;
      }
      return true;
    }).toList();
  }

  String _categoryName(Object? id) =>
      widget.categories.where((c) => c.id == id).firstOrNull?.name ??
      'Uncategorized';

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
    final lowCount = widget.products
        .where((p) => !p.sellable || p.stockQty <= _kLowStockThreshold)
        .length;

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
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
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
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                FilterChip(
                  avatar: const Icon(Icons.warning_amber_rounded, size: 18),
                  label: Text('Low / out of stock ($lowCount)'),
                  selected: _lowStockOnly,
                  onSelected: (v) => setState(() => _lowStockOnly = v),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('All'),
                  selected: _categoryFilter == null,
                  onSelected: (_) => setState(() => _categoryFilter = null),
                ),
                for (final c in widget.categories)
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
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.only(bottom: 96),
                      itemCount: items.length,
                      separatorBuilder: (context, index) =>
                          const Divider(height: 1),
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
    return ListTile(
      onTap: onTap,
      isThreeLine: true,
      leading: _ProductThumb(url: product.imageUrl),
      title: Text(product.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(categoryName, maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                _bdt(product.effectivePrice),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (product.hasDiscount)
                Text(
                  _bdt(product.price),
                  style: theme.textTheme.bodySmall?.copyWith(
                    decoration: TextDecoration.lineThrough,
                    color: theme.colorScheme.outline,
                  ),
                ),
              if (product.hasDiscount)
                Text(
                  '-${pct(product.discountPercent)}%',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.green.shade700,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              _StockBadge(
                qty: product.stockQty,
                available: product.isAvailable,
              ),
            ],
          ),
        ],
      ),
      trailing: PopupMenuButton<String>(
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
      ),
    );
  }
}

class _ProductThumb extends StatelessWidget {
  const _ProductThumb({this.url, this.size = 56});

  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: Icon(Icons.image_outlined, color: scheme.outline),
    );
    final u = url;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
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
  const _StockBadge({required this.qty, this.available = true});

  final int qty;
  final bool available;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (String label, Color bg, Color fg) = !available
        ? (
            'Marked out of stock ($qty)',
            scheme.errorContainer,
            scheme.onErrorContainer,
          )
        : qty <= 0
        ? ('Out of stock', scheme.errorContainer, scheme.onErrorContainer)
        : qty <= _kLowStockThreshold
        ? ('Low: $qty', scheme.tertiaryContainer, scheme.onTertiaryContainer)
        : (
            'Stock: $qty',
            scheme.secondaryContainer,
            scheme.onSecondaryContainer,
          );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: fg),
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
  late final TextEditingController _stock = TextEditingController(
    text: '${widget.product.stockQty}',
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

  void _bumpStock(int delta) {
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
            'stock_quantity': int.parse(_stock.text.trim()),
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
                    tooltip: '-1',
                    onPressed: _saving ? null : () => _bumpStock(-1),
                    icon: const Icon(Icons.remove),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      controller: _stock,
                      enabled: !_saving,
                      textAlign: TextAlign.center,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(labelText: 'Stock qty'),
                      validator: _validateStock,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    tooltip: '+1',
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
                      label: Text(delta > 0 ? '+$delta' : '$delta'),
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
                decoration: const InputDecoration(
                  labelText: 'Price (BDT)',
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
    _stock = TextEditingController(text: p == null ? '0' : '${p.stockQty}');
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
    if (!(_formKey.currentState?.validate() ?? false)) return;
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
        'stock_quantity': int.parse(_stock.text.trim()),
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
                items: [
                  for (final c in widget.categories)
                    DropdownMenuItem<Object>(value: c.id, child: Text(c.name)),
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
              const SizedBox(height: 12),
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
                      decoration: const InputDecoration(
                        labelText: 'Price',
                        prefixText: '৳ ',
                        border: OutlineInputBorder(),
                      ),
                      validator: _validatePrice,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _stock,
                      enabled: !_saving,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Stock quantity',
                        border: OutlineInputBorder(),
                      ),
                      validator: _validateStock,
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
              const SizedBox(height: 16),
              FilledButton.icon(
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
            ],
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
    required this.onChanged,
  });

  final List<_Category> categories;
  final List<_Product> products;
  final Future<void> Function() onChanged;

  int _productCount(Object id) =>
      products.where((p) => p.categoryId == id).length;

  Future<void> _addOrRename(BuildContext context, [_Category? category]) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(
        title: category == null ? 'New category' : 'Rename category',
        label: 'Category name',
        initial: category?.name ?? '',
      ),
    );
    if (name == null || !context.mounted) return;
    try {
      if (category == null) {
        await _db.from(_tCategories).insert({'name': name});
      } else {
        await _db
            .from(_tCategories)
            .update({'name': name})
            .eq('id', category.id);
      }
      await onChanged();
      if (context.mounted) {
        _toast(
          context,
          category == null ? 'Category added' : 'Category renamed',
        );
      }
    } catch (e) {
      if (context.mounted) _toast(context, _errorText(e), error: true);
    }
  }

  Future<void> _delete(BuildContext context, _Category c) async {
    final count = _productCount(c.id);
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
      message: '"${c.name}" will be removed.',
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
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_categories',
        onPressed: () => _addOrRename(context),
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
                  return ListTile(
                    leading: CircleAvatar(
                      child: Text(
                        c.name.isEmpty ? '?' : c.name[0].toUpperCase(),
                      ),
                    ),
                    title: Text(c.name),
                    subtitle: Text('$count product${count == 1 ? '' : 's'}'),
                    onTap: () => _addOrRename(context, c),
                    trailing: IconButton(
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _delete(context, c),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({
    required this.title,
    required this.label,
    required this.initial,
  });

  final String title;
  final String label;
  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState?.validate() ?? false) {
      Navigator.of(context).pop(_controller.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(labelText: widget.label),
          validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
          onFieldSubmitted: (_) => _submit(),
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
