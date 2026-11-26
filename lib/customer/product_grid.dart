// lib/customer/product_grid.dart
//
// Maps a products row onto ProductCard (live stock + basket quantity) and
// lays cards out in a 2-column sliver grid.

import 'package:flutter/material.dart';

import '../common.dart';
import '../customer_storefront.dart'
    show cart, changeCartQty, lineFor, productAvailable;
import '../theme/app_theme.dart';
import '../widgets/widgets.dart';

Widget productCardFor(BuildContext context, RowMap p) {
  final id = p['id'] as String;
  final qty = cart.qtyOf(id);
  final line = lineFor(p, 1);
  final hasDiscount = asDouble(p['discount_percent']) > 0;
  return ProductCard(
    name: (p['name'] ?? '').toString(),
    price: line.discountedUnit,
    oldPrice: hasDiscount ? line.unitPrice : null,
    unit: p['description']?.toString(),
    imageUrl: p['image_url']?.toString(),
    quantity: qty,
    available: productAvailable(p),
    canIncrement: qty < asInt(p['stock_quantity']),
    onAdd: () => changeCartQty(context, p, 1),
    onIncrement: () => changeCartQty(context, p, 1),
    onDecrement: () => changeCartQty(context, p, -1),
  );
}

/// Height of a ProductCard for a given card width (square image + details).
double productCardHeight(BuildContext context, double cardWidth) {
  final ts = MediaQuery.textScalerOf(context).scale(1);
  return (cardWidth - 20) + 118 + (ts - 1) * 44;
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
