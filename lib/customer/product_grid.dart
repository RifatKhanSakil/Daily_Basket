// lib/customer/product_grid.dart
//
// Maps a products row onto ProductCard (live stock + basket quantity) and
// lays cards out in a 2-column sliver grid. Weight products get a pack-size
// picker (100 gm / 250 gm / 500 gm / 1 kg …); ADD, then + and −, add or remove
// packs of the chosen size, so 1 kg × 5 = 5 kg. Tapping a card opens the
// product detail page (description, stock level).

import 'package:flutter/material.dart';

import '../common.dart';
import '../customer_storefront.dart' show cart, lineFor, productAvailable;
import '../theme/app_theme.dart';
import '../units.dart';
import '../widgets/widgets.dart';
import 'product_detail_screen.dart';

Widget productCardFor(BuildContext context, RowMap p) =>
    CatalogProductCard(key: ValueKey(p['id']), product: p);

class CatalogProductCard extends StatefulWidget {
  const CatalogProductCard({super.key, required this.product});

  final RowMap product;

  @override
  State<CatalogProductCard> createState() => _CatalogProductCardState();
}

class _CatalogProductCardState extends State<CatalogProductCard> {
  int? _pack;

  RowMap get p => widget.product;

  int? get _selectedPack {
    if (!isWeightProduct(p)) return null;
    final sizes = packSizesOf(p);
    final pack = _pack;
    return (pack != null && sizes.contains(pack)) ? pack : defaultPackOf(p);
  }

  @override
  Widget build(BuildContext context) {
    final id = p['id'] as String;
    final pack = _selectedPack;
    final key = cartKey(id, pack);
    final qty = cart.qtyOf(key);
    final line = lineFor(p, 1, packGrams: pack);
    final hasDiscount = line.discountPercent > 0;
    final remaining = stockOf(p) - basketUsage(cart.items, id);
    final canAddMore = remaining >= stockNeeded(1, pack);

    return ProductCard(
      name: (p['name'] ?? '').toString(),
      price: line.discountedUnit,
      oldPrice: hasDiscount ? line.unitPrice : null,
      unit: isWeightProduct(p)
          ? null
          : (p['description']?.toString().isNotEmpty ?? false)
          ? p['description'].toString()
          : priceUnitLabel(p),
      unitWidget: isWeightProduct(p)
          ? PackPicker(
              sizes: packSizesOf(p),
              selected: pack!,
              pricePerKg: lineFor(p, 1, packGrams: 1000).discountedUnit,
              onChanged: (g) => setState(() => _pack = g),
            )
          : null,
      imageUrl: p['image_url']?.toString(),
      quantity: qty,
      available: productAvailable(p),
      canIncrement: canAddMore,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => ProductDetailScreen(product: p)),
      ),
      // ADD also says how much of this product is left in stock.
      onAdd: () => addWithStockNote(context, p, pack),
      onIncrement: () => changeWithStockNote(context, p, 1, pack),
      onDecrement: () => changeWithStockNote(context, p, -1, pack),
    );
  }
}

/// Compact pack-size dropdown: "[ 1 kg ▾ ]  ৳100/kg".
class PackPicker extends StatelessWidget {
  const PackPicker({
    super.key,
    required this.sizes,
    required this.selected,
    required this.onChanged,
    this.pricePerKg,
  });

  final List<int> sizes;
  final int selected;
  final ValueChanged<int> onChanged;
  final double? pricePerKg;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          height: 28,
          padding: const EdgeInsets.only(left: 8, right: 2),
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.inputBorder),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<int>(
              value: selected,
              isDense: true,
              borderRadius: BorderRadius.circular(AppRadius.small),
              dropdownColor: AppColors.surface,
              icon: const Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 16,
                color: AppColors.textPrimary,
              ),
              style: AppText.body.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
              items: [
                for (final g in sizes)
                  DropdownMenuItem(value: g, child: Text(packLabel(g))),
              ],
              onChanged: (g) {
                if (g != null) onChanged(g);
              },
            ),
          ),
        ),
        if (pricePerKg != null) ...[
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              '${taka(pricePerKg!)}/kg',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.meta,
            ),
          ),
        ],
      ],
    );
  }
}

/// Height of a ProductCard for a given card width (square image + details).
double productCardHeight(BuildContext context, double cardWidth) {
  final ts = MediaQuery.textScalerOf(context).scale(1);
  return (cardWidth - 20) + 132 + (ts - 1) * 44;
}

class SliverProductGrid extends StatelessWidget {
  const SliverProductGrid({super.key, required this.products});

  final List<RowMap> products;

  @override
  Widget build(BuildContext context) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          final w = (constraints.crossAxisExtent - AppSpacing.grid) / 2;
          return SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: AppSpacing.grid,
              mainAxisSpacing: AppSpacing.grid,
              mainAxisExtent: productCardHeight(context, w),
            ),
            itemCount: products.length,
            itemBuilder: (context, i) => productCardFor(context, products[i]),
          );
        },
      ),
    );
  }
}
