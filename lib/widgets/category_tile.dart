// lib/widgets/category_tile.dart
//
// Square frame (radius 22, categoryTile bg, padding 4) with a cover image
// (radius 18); label below (10 w600 #444, centered, max 2 lines, 8px gap).
// Unknown categories show a basket icon.

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'net_image.dart';

const _imgFruits =
    'https://images.unsplash.com/photo-1488459716781-31db52582fe9?auto=format&fit=crop&w=600&q=88';
const _imgVegetables =
    'https://images.unsplash.com/photo-1550989460-0adf9ea622e2?auto=format&fit=crop&w=800&q=88';
const _imgFish =
    'https://images.unsplash.com/photo-1591902060415-60a251d0ac68?auto=format&fit=crop&w=400&q=85';
const _imgMeat =
    'https://images.unsplash.com/photo-1604503468506-a8da13d82791?auto=format&fit=crop&w=400&q=85';
const _imgDairy =
    'https://images.unsplash.com/photo-1646834107441-507129033287?auto=format&fit=crop&w=400&q=85';
const _imgRice =
    'https://images.unsplash.com/photo-1586201375761-83865001e31c?auto=format&fit=crop&w=400&q=85';
const _imgSnacks =
    'https://images.unsplash.com/photo-1600271886742-f049cd451bba?auto=format&fit=crop&w=400&q=85';
const _imgHousehold =
    'https://images.unsplash.com/photo-1583947581924-860bda6a26df?auto=format&fit=crop&w=400&q=85';

/// Static banner/hero photos (spec §4).
abstract final class AppImages {
  static const homeBanner = _imgFruits;
  static const authHero = _imgVegetables;
  static const weekendSpecial =
      'https://images.unsplash.com/photo-1611693424421-3db00de93a89?auto=format&fit=crop&w=300&q=85';
}

/// Tile photo for a category, matched case-insensitively by name keywords.
/// Returns null for unknown categories (→ basket icon).
String? categoryImageFor(String name) {
  final n = name.toLowerCase();
  bool has(List<String> words) => words.any(n.contains);
  if (has(['vegetable', 'veg'])) return _imgVegetables;
  if (has(['fruit'])) return _imgFruits;
  if (has(['fish', 'seafood'])) return _imgFish;
  if (has(['meat', 'poultry', 'chicken'])) return _imgMeat;
  if (has(['dairy', 'egg', 'milk'])) return _imgDairy;
  if (has(['rice', 'grain', 'dal', 'oil', 'flour'])) return _imgRice;
  if (has(['snack', 'drink', 'beverage'])) return _imgSnacks;
  if (has(['household', 'cleaning', 'essential'])) return _imgHousehold;
  return null;
}

class CategoryTile extends StatelessWidget {
  const CategoryTile({
    super.key,
    required this.name,
    this.imageUrl,
    this.onTap,
  });

  /// Uses [categoryImageFor] when [imageUrl] is not given.
  factory CategoryTile.named(String name, {Key? key, VoidCallback? onTap}) =>
      CategoryTile(
        key: key,
        name: name,
        imageUrl: categoryImageFor(name),
        onTap: onTap,
      );

  final String name;
  final String? imageUrl;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: name,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.category),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppColors.categoryTile,
                  borderRadius: BorderRadius.circular(AppRadius.category),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: NetImage(
                    imageUrl,
                    background: AppColors.categoryTile,
                    fallbackIcon: Icons.shopping_basket_outlined,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              name,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: AppText.body.copyWith(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: AppColors.textLabel,
                height: 1.25,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
