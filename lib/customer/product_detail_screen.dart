// lib/customer/product_detail_screen.dart
//
// Opened by tapping a product card: big photo, price, how much is in stock,
// the description the Inventory Manager wrote, and an ADD button / stepper
// that works on the same basket as the product cards.

import 'package:flutter/material.dart';

import '../common.dart';
import '../customer_storefront.dart'
    show cart, changeCartQty, lineFor, productAvailable;
import '../theme/app_theme.dart';
import '../units.dart';
import '../widgets/widgets.dart';
import 'product_grid.dart' show PackPicker;

/// Pieces / grams at or below which the stock line warns "Only N left".
bool isLowStock(RowMap p) {
  final s = stockOf(p);
  return isWeightProduct(p) ? s <= 5000 : s <= 5;
}

class ProductDetailScreen extends StatefulWidget {
  const ProductDetailScreen({super.key, required this.product});

  final RowMap product;

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  int? _pack;

  RowMap get p => widget.product;

  int? get _selectedPack {
    if (!isWeightProduct(p)) return null;
    final sizes = packSizesOf(p);
    final pack = _pack;
    return (pack != null && sizes.contains(pack)) ? pack : defaultPackOf(p);
  }

  Widget _stockLine() {
    final available = productAvailable(p);
    final String text;
    final Color color;
    final IconData icon;
    if (!available) {
      text = 'Out of stock';
      color = Theme.of(context).colorScheme.error;
      icon = Icons.remove_shopping_cart_outlined;
    } else if (isLowStock(p)) {
      text = 'Only ${stockLabel(p)} left';
      color = AppColors.warningStrong;
      icon = Icons.warning_amber_rounded;
    } else {
      text = 'In stock: ${stockLabel(p)}';
      color = AppColors.primary;
      icon = Icons.inventory_2_outlined;
    }
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 6),
        Text(
          text,
          style: AppText.body.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final id = p['id'] as String;
    final name = (p['name'] ?? '').toString();
    final description = (p['description'] ?? '').toString().trim();
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(name, overflow: TextOverflow.ellipsis)),
      body: ListenableBuilder(
        listenable: cart,
        builder: (context, _) {
          final pack = _selectedPack;
          final line = lineFor(p, 1, packGrams: pack);
          final off = discountPercentOf(
            line.discountedUnit,
            line.discountPercent > 0 ? line.unitPrice : null,
          );
          final qty = cart.qtyOf(cartKey(id, pack));
          final remaining = stockOf(p) - basketUsage(cart.items, id);
          final canAddMore = remaining >= stockNeeded(1, pack);
          final available = productAvailable(p);

          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(AppSpacing.screen),
                  children: [
                    AspectRatio(
                      aspectRatio: 1,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadius.card),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            NetImage(
                              p['image_url']?.toString(),
                              fit: BoxFit.contain,
                              iconSize: 64,
                            ),
                            if (off > 0)
                              Positioned(
                                top: 10,
                                left: 10,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.accent,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '$off% OFF',
                                    style: AppText.body.copyWith(
                                      color: AppColors.onAccent,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      name,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          taka(line.discountedUnit),
                          style: AppText.price.copyWith(fontSize: 24),
                        ),
                        if (off > 0) ...[
                          const SizedBox(width: 8),
                          Text(
                            taka(line.unitPrice),
                            style: AppText.body.copyWith(
                              fontSize: 14,
                              color: AppColors.textHint,
                              decoration: TextDecoration.lineThrough,
                              decorationColor: AppColors.textHint,
                            ),
                          ),
                        ],
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            isWeightProduct(p)
                                ? 'per ${packLabel(pack!)}'
                                : priceUnitLabel(p),
                            style: AppText.meta,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _stockLine(),
                    if (isWeightProduct(p)) ...[
                      const SizedBox(height: 14),
                      Text('Pack size', style: theme.textTheme.labelLarge),
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: PackPicker(
                          sizes: packSizesOf(p),
                          selected: pack!,
                          pricePerKg: lineFor(
                            p,
                            1,
                            packGrams: 1000,
                          ).discountedUnit,
                          onChanged: (g) => setState(() => _pack = g),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    Text(
                      'Description',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      description.isEmpty
                          ? 'No description has been added for this product yet.'
                          : description,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        height: 1.45,
                        color: description.isEmpty ? AppColors.textHint : null,
                      ),
                    ),
                  ],
                ),
              ),
              SafeArea(
                minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: qty <= 0
                      ? FilledButton(
                          onPressed: available
                              ? () => addWithStockNote(context, p, pack)
                              : null,
                          child: const Text('ADD'),
                        )
                      : Row(
                          children: [
                            IconButton.filledTonal(
                              tooltip: 'Remove one',
                              onPressed: () =>
                                  changeWithStockNote(context, p, -1, pack),
                              icon: const Icon(Icons.remove_rounded),
                            ),
                            Expanded(
                              child: Text(
                                '$qty in basket',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            IconButton.filled(
                              tooltip: 'Add one',
                              onPressed: canAddMore
                                  ? () =>
                                        changeWithStockNote(context, p, 1, pack)
                                  : null,
                              icon: const Icon(Icons.add_rounded),
                            ),
                          ],
                        ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Adds one piece / pack and tells the customer how much stock is left.
void addWithStockNote(BuildContext context, RowMap p, int? pack) =>
    changeWithStockNote(context, p, 1, pack);

/// Adds (+1) or removes (−1) one piece / pack, then says how much of the
/// product is left once everything in the basket is taken: 70 kg in stock
/// with 3 × 1 kg in the basket → "67 kg left in stock".
void changeWithStockNote(BuildContext context, RowMap p, int delta, int? pack) {
  final id = p['id'] as String;
  final key = cartKey(id, pack);
  final before = cart.qtyOf(key);
  changeCartQty(context, p, delta, packGrams: pack);
  if (cart.qtyOf(key) == before) return; // blocked (out of stock / limit)
  final left = stockOf(p) - basketUsage(cart.items, id);
  final name = p['name'];
  toast(
    context,
    left <= 0
        ? '$name · that is all we have in stock'
        : '$name · ${amountLabel(p, left)} left in stock',
  );
}
