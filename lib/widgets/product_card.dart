// lib/widgets/product_card.dart
//
// White card, radius 20, 1px borderCard, padding 10, soft shadow.
// Square image (radius 16, productImageBg) with an "NN% OFF" accent badge.
// Below: name, unit, then price (+ struck-through old price) ⟷ add button
// (outlined "ADD" button). With qty > 0 the button becomes a stepper
// (h40, radius 12, primary: − qty +).
//
// Pure presentation — callers map their data and pass callbacks.

import 'package:flutter/material.dart';

import '../common.dart' show taka;
import '../theme/app_theme.dart';
import 'net_image.dart';

/// round((1 - price / oldPrice) * 100), or 0 when there's no saving.
int discountPercentOf(double price, double? oldPrice) {
  if (oldPrice == null || oldPrice <= 0 || price >= oldPrice) return 0;
  return ((1 - price / oldPrice) * 100).round();
}

class ProductCard extends StatelessWidget {
  const ProductCard({
    super.key,
    required this.name,
    required this.price,
    this.oldPrice,
    this.unit,
    this.unitWidget,
    this.imageUrl,
    this.quantity = 0,
    this.available = true,
    this.canIncrement = true,
    this.onAdd,
    this.onIncrement,
    this.onDecrement,
    this.onTap,
  });

  final String name;

  /// Price the customer pays (after product discount).
  final double price;

  /// Original unit price; shown struck through when higher than [price].
  final double? oldPrice;

  /// e.g. "1 kg" or a short description; one line.
  final String? unit;

  /// Replaces the [unit] line, e.g. a pack-size picker for weight items.
  final Widget? unitWidget;
  final String? imageUrl;

  /// Quantity already in the basket.
  final int quantity;

  /// False → "Out of stock" overlay and add disabled.
  final bool available;

  /// False when the basket already holds all remaining stock.
  final bool canIncrement;

  final VoidCallback? onAdd;
  final VoidCallback? onIncrement;
  final VoidCallback? onDecrement;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final off = discountPercentOf(price, oldPrice);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.borderCard),
        boxShadow: AppShadows.card,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.card),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(
                  aspectRatio: 1,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.image),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        NetImage(imageUrl),
                        if (off > 0)
                          Positioned(
                            top: 8,
                            left: 8,
                            child: _Badge('$off% OFF'),
                          ),
                        if (!available)
                          Container(
                            color: AppColors.imageScrim,
                            alignment: Alignment.center,
                            child: Text(
                              'Out of stock',
                              style: AppText.body.copyWith(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.productName,
                      ),
                      const SizedBox(height: 2),
                      SizedBox(
                        height: 30,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child:
                              unitWidget ??
                              Text(
                                unit ?? '',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.meta,
                              ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    taka(price),
                                    style: AppText.price,
                                  ),
                                ),
                                if (off > 0)
                                  Text(
                                    taka(oldPrice!),
                                    style: AppText.body.copyWith(
                                      fontSize: 9,
                                      color: AppColors.textHint,
                                      decoration: TextDecoration.lineThrough,
                                      decorationColor: AppColors.textHint,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          if (quantity <= 0)
                            AddButton(
                              tooltip: 'Add $name',
                              onPressed: available ? onAdd : null,
                            )
                          else
                            _Stepper(
                              quantity: quantity,
                              onDecrement: onDecrement,
                              onIncrement: canIncrement ? onIncrement : null,
                            ),
                        ],
                      ),
                    ],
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

class _Badge extends StatelessWidget {
  const _Badge(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: AppColors.accent,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      text,
      style: AppText.body.copyWith(
        color: AppColors.onAccent,
        fontSize: 9,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

/// Outlined "ADD" button shown until the product is in the basket.
class AddButton extends StatelessWidget {
  const AddButton({super.key, this.onPressed, this.tooltip});

  final VoidCallback? onPressed;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.small);
    final color = onPressed == null
        ? AppColors.primary.withValues(alpha: 0.35)
        : AppColors.primary;
    return Tooltip(
      message: tooltip ?? '',
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: color, width: 1.5),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onPressed,
          child: SizedBox(
            width: 62,
            height: 40,
            child: Center(
              child: Text(
                'ADD',
                style: AppText.body.copyWith(
                  color: color,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.quantity, this.onDecrement, this.onIncrement});

  final int quantity;
  final VoidCallback? onDecrement;
  final VoidCallback? onIncrement;

  @override
  Widget build(BuildContext context) {
    Widget tap(IconData icon, VoidCallback? cb, String label) => Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: cb,
        borderRadius: BorderRadius.circular(AppRadius.small),
        child: SizedBox(
          width: 28,
          height: 40,
          child: Icon(
            icon,
            size: 16,
            color: cb == null ? Colors.white38 : Colors.white,
          ),
        ),
      ),
    );

    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: AppColors.primaryFill,
        borderRadius: BorderRadius.circular(AppRadius.small),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          tap(Icons.remove_rounded, onDecrement, 'Remove one'),
          Text(
            '$quantity',
            style: AppText.body.copyWith(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          tap(Icons.add_rounded, onIncrement, 'Add one'),
        ],
      ),
    );
  }
}
