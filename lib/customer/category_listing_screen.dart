// lib/customer/category_listing_screen.dart
//
// Category listing (spec §3.3) — the Categories tab.
// Sticky top bar (back · title · search · cart), mint hero card, category
// chips, sort dropdown + Filter panel (On sale / Fresh today / Under ৳100),
// 2-column product grid. Search is scoped to the selected category
// (PRD: search globally on Home, category-wise here).

import 'package:flutter/material.dart';

import '../common.dart';
import '../customer_storefront.dart' show cart, lineFor, productAvailable;
import '../theme/app_theme.dart';
import '../widgets/widgets.dart';
import 'product_grid.dart';
import 'store_controller.dart';

enum _Sort { popular, priceLow, priceHigh, newest }

extension on _Sort {
  String get label => switch (this) {
    _Sort.popular => 'Popular',
    _Sort.priceLow => 'Price: Low to High',
    _Sort.priceHigh => 'Price: High to Low',
    _Sort.newest => 'Newest',
  };
}

enum _Quick { onSale, freshToday, under100 }

extension on _Quick {
  String get label => switch (this) {
    _Quick.onSale => 'On sale',
    _Quick.freshToday => 'Fresh today',
    _Quick.under100 => 'Under ${taka(100)}',
  };
}

class CategoryListingScreen extends StatefulWidget {
  const CategoryListingScreen({
    super.key,
    required this.selection,
    required this.onBack,
    required this.onOpenCart,
  });

  /// Selected category id (null = all). Shared with Home's category tiles.
  final ValueNotifier<String?> selection;
  final VoidCallback onBack;
  final VoidCallback onOpenCart;

  @override
  State<CategoryListingScreen> createState() => _CategoryListingScreenState();
}

class _CategoryListingScreenState extends State<CategoryListingScreen> {
  _Sort _sort = _Sort.popular;
  final Set<_Quick> _quick = {};
  bool _showFilters = false;
  bool _searching = false;
  final _search = TextEditingController();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    store.start();
    widget.selection.addListener(_onSelectionChanged);
  }

  @override
  void dispose() {
    widget.selection.removeListener(_onSelectionChanged);
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onSelectionChanged() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _select(String? id) => widget.selection.value = id;

  /// Back goes up one level (Fresh Vegetables → Fruits & Vegetables → Food
  /// → All Categories), then to Home.
  void _back() {
    final current = widget.selection.value;
    if (current == null) {
      widget.onBack();
    } else {
      _select(store.tree.parentOf(current) as String?);
    }
  }

  /// "Food › Fruits & Vegetables" above the title (parents only).
  String get _parentPath {
    final path = store.tree.pathOf(widget.selection.value);
    if (path.length < 2) return 'FARM-FRESH COLLECTION';
    return path
        .take(path.length - 1)
        .map((c) => (c['name'] ?? '').toString().toUpperCase())
        .join(' › ');
  }

  RowMap? get _category => store.categoryById(widget.selection.value);

  String get _title => (_category?['name'] ?? 'All Categories').toString();

  List<RowMap> get _products {
    final catId = widget.selection.value;
    // The category and everything below it.
    final inTree = catId == null ? null : store.tree.subtreeIds(catId);
    final q = _search.text.trim().toLowerCase();
    final today = DateUtils.dateOnly(DateTime.now());
    double price(RowMap p) => lineFor(p, 1).discountedUnit;

    final list = store.products.where((p) {
      if (inTree != null && !inTree.contains(p['category_id'])) return false;
      if (q.isNotEmpty &&
          !(p['name'] ?? '').toString().toLowerCase().contains(q) &&
          !(p['description'] ?? '').toString().toLowerCase().contains(q)) {
        return false;
      }
      if (_quick.contains(_Quick.onSale) &&
          lineFor(p, 1).discountPercent <= 0) {
        return false;
      }
      if (_quick.contains(_Quick.under100) && price(p) >= 100) return false;
      if (_quick.contains(_Quick.freshToday)) {
        // Added or restocked today.
        final touched = asDate(p['updated_at']) ?? asDate(p['created_at']);
        if (touched == null || DateUtils.dateOnly(touched) != today) {
          return false;
        }
      }
      return true;
    }).toList();

    int byAvailability(RowMap a, RowMap b) =>
        (productAvailable(b) ? 1 : 0) - (productAvailable(a) ? 1 : 0);
    String created(RowMap p) => (p['created_at'] ?? '').toString();

    switch (_sort) {
      case _Sort.popular:
        // No public sales data: in-stock first, then biggest discount.
        list.sort((a, b) {
          final av = byAvailability(a, b);
          if (av != 0) return av;
          return lineFor(
            b,
            1,
          ).discountPercent.compareTo(lineFor(a, 1).discountPercent);
        });
      case _Sort.priceLow:
        list.sort((a, b) => price(a).compareTo(price(b)));
      case _Sort.priceHigh:
        list.sort((a, b) => price(b).compareTo(price(a)));
      case _Sort.newest:
        list.sort((a, b) => created(b).compareTo(created(a)));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([store, cart, widget.selection, _search]),
      builder: (context, _) {
        final Widget content;
        if (store.loading && store.products.isEmpty) {
          content = const Center(child: CircularProgressIndicator());
        } else if (store.error != null && store.products.isEmpty) {
          content = ErrorView(message: store.error!, onRetry: store.load);
        } else {
          final products = _products;
          content = RefreshIndicator(
            color: AppColors.primary,
            onRefresh: () => store.load(silent: true),
            child: CustomScrollView(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                if (_searching)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.screen,
                        4,
                        AppSpacing.screen,
                        8,
                      ),
                      child: AppSearchBar(
                        controller: _search,
                        autofocus: true,
                        hint: 'Search in ${_title.toLowerCase()}...',
                      ),
                    ),
                  ),
                SliverToBoxAdapter(child: _hero()),
                SliverToBoxAdapter(child: _categoryChips()),
                SliverToBoxAdapter(child: _sortAndFilter(products.length)),
                if (_showFilters) SliverToBoxAdapter(child: _filterPanel()),
                const SliverToBoxAdapter(child: SizedBox(height: 16)),
                if (products.isEmpty)
                  SliverToBoxAdapter(child: _empty())
                else
                  SliverProductGrid(products: products),
                const SliverToBoxAdapter(child: SizedBox(height: 32)),
              ],
            ),
          );
        }
        return Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                _topBar(),
                Expanded(child: content),
              ],
            ),
          ),
        );
      },
    );
  }

  // 1. Sticky top bar
  Widget _topBar() => Container(
    color: AppColors.background.withValues(alpha: 0.95),
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
    child: Row(
      children: [
        RoundIconButton(
          icon: Icons.chevron_left_rounded,
          tooltip: widget.selection.value == null ? 'Back to Home' : 'Back',
          onPressed: _back,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            _title,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.sectionTitle,
          ),
        ),
        const SizedBox(width: 8),
        RoundIconButton(
          icon: _searching ? Icons.search_off_rounded : Icons.search_rounded,
          tooltip: _searching ? 'Close search' : 'Search this category',
          onPressed: () => setState(() {
            _searching = !_searching;
            if (!_searching) _search.clear();
          }),
        ),
        const SizedBox(width: 4),
        RoundIconButton(
          icon: Icons.shopping_bag_outlined,
          tooltip: 'Cart',
          badgeCount: cart.count,
          onPressed: widget.onOpenCart,
        ),
      ],
    ),
  );

  // 2. Hero card
  Widget _hero() => Container(
    margin: const EdgeInsets.fromLTRB(
      AppSpacing.screen,
      4,
      AppSpacing.screen,
      16,
    ),
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: AppColors.mint,
      borderRadius: BorderRadius.circular(AppRadius.category),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _parentPath,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppText.eyebrow.copyWith(fontSize: 10, letterSpacing: 1.2),
        ),
        const SizedBox(height: 6),
        Text(
          _title,
          style: AppText.display.copyWith(
            fontSize: 24,
            letterSpacing: -0.8,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(height: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 260),
          child: Text(
            'Carefully sourced, quality checked and delivered across Dhaka.',
            style: AppText.body.copyWith(
              fontSize: 12,
              color: AppColors.heroText,
              height: 1.5,
            ),
          ),
        ),
      ],
    ),
  );

  // 3. Category chips
  /// Chips = "All" + the sub-categories of where we are. On a category
  /// without sub-categories, its siblings are shown with it selected.
  Widget _categoryChips() {
    final tree = store.tree;
    final current = widget.selection.value;
    final level = (current == null || tree.hasChildren(current))
        ? current
        : tree.parentOf(current);
    final options = tree.childrenOf(level);
    if (options.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 36,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
        children: [
          AppChoiceChip(
            label: 'All',
            selected: current == level,
            onTap: () => _select(level as String?),
          ),
          for (final c in options) ...[
            const SizedBox(width: 8),
            AppChoiceChip(
              label: (c['name'] ?? '').toString(),
              selected: current == c['id'],
              icon: tree.hasChildren(c['id'])
                  ? Icons.chevron_right_rounded
                  : null,
              onTap: () => _select(c['id'] as String),
            ),
          ],
        ],
      ),
    );
  }

  // 4. Sort dropdown + Filter toggle
  Widget _sortAndFilter(int count) {
    final radius = BorderRadius.circular(AppRadius.small);
    final filtersOn = _quick.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        16,
        AppSpacing.screen,
        0,
      ),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: radius,
                border: Border.all(color: AppColors.border),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<_Sort>(
                  value: _sort,
                  isExpanded: true,
                  borderRadius: radius,
                  dropdownColor: AppColors.surface,
                  icon: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: AppColors.textPrimary,
                  ),
                  style: AppText.body.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  items: [
                    for (final s in _Sort.values)
                      DropdownMenuItem(value: s, child: Text(s.label)),
                  ],
                  onChanged: (s) => setState(() => _sort = s ?? _sort),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Material(
            color: _showFilters || filtersOn
                ? AppColors.primary
                : AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: radius,
              side: BorderSide(
                color: _showFilters || filtersOn
                    ? AppColors.primary
                    : AppColors.border,
              ),
            ),
            child: InkWell(
              borderRadius: radius,
              onTap: () => setState(() => _showFilters = !_showFilters),
              child: SizedBox(
                height: 40,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    children: [
                      Icon(
                        Icons.tune_rounded,
                        size: 17,
                        color: _showFilters || filtersOn
                            ? AppColors.surface
                            : AppColors.textPrimary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        filtersOn ? 'Filter (${_quick.length})' : 'Filter',
                        style: AppText.body.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _showFilters || filtersOn
                              ? AppColors.surface
                              : AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterPanel() => Container(
    margin: const EdgeInsets.fromLTRB(
      AppSpacing.screen,
      12,
      AppSpacing.screen,
      0,
    ),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.button),
      border: Border.all(color: AppColors.borderCard),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Quick filters',
                style: AppText.body.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (_quick.isNotEmpty)
              InkWell(
                onTap: () => setState(_quick.clear),
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Text('Clear', style: AppText.link),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [for (final q in _Quick.values) _quickChip(q)],
        ),
      ],
    ),
  );

  Widget _quickChip(_Quick q) {
    final on = _quick.contains(q);
    final radius = BorderRadius.circular(AppRadius.small);
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? AppColors.primary : AppColors.quickChip,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: () => setState(() => on ? _quick.remove(q) : _quick.add(q)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (on) ...[
                  const Icon(
                    Icons.check_rounded,
                    size: 13,
                    color: AppColors.surface,
                  ),
                  const SizedBox(width: 4),
                ],
                Text(
                  q.label,
                  style: AppText.body.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: on ? AppColors.surface : AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // 5. Empty state
  Widget _empty() {
    final filtered = _search.text.trim().isNotEmpty || _quick.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 40, 32, 0),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: AppColors.mintLight,
              borderRadius: BorderRadius.circular(AppRadius.category),
            ),
            child: const Icon(
              Icons.shopping_basket_outlined,
              color: AppColors.primary,
              size: 28,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            filtered
                ? 'No products match these filters.'
                : 'More products are coming soon.',
            textAlign: TextAlign.center,
            style: AppText.body.copyWith(
              fontSize: 14,
              color: AppColors.textSecondary,
            ),
          ),
          if (filtered)
            TextButton(
              onPressed: () => setState(() {
                _quick.clear();
                _search.clear();
              }),
              child: const Text('Clear filters'),
            ),
        ],
      ),
    );
  }
}
