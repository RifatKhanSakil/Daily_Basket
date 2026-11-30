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
// Wikimedia Commons, CC0 — "Baby drinks milk.jpg".
const _imgBaby =
    'https://upload.wikimedia.org/wikipedia/commons/thumb/d/d0/Baby_drinks_milk.jpg/500px-Baby_drinks_milk.jpg';
// Wikimedia Commons, public domain — "Kitchen utensils hanging below a spice
// rack.jpg".
const _imgKitchen =
    'https://upload.wikimedia.org/wikipedia/commons/thumb/5/53/Kitchen_utensils_hanging_below_a_spice_rack.jpg/500px-Kitchen_utensils_hanging_below_a_spice_rack.jpg';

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
  if (has(['baby'])) return _imgBaby; // before "food": Baby Food ≠ Food
  if (has(['pet'])) return null;
  if (has(['vegetable', 'veg'])) return _imgVegetables;
  if (has(['fruit'])) return _imgFruits;
  if (has(['fish', 'seafood'])) return _imgFish;
  if (has(['meat', 'poultry', 'chicken'])) return _imgMeat;
  if (has(['dairy', 'egg', 'milk'])) return _imgDairy;
  if (has(['rice', 'grain', 'dal', 'oil', 'flour', 'cooking'])) {
    return _imgRice;
  }
  if (has(['snack', 'drink', 'beverage'])) return _imgSnacks;
  if (has(['household', 'cleaning', 'cleaner', 'laundry', 'essential'])) {
    return _imgHousehold;
  }
  if (has(['kitchen', 'home', 'appliance', 'tool', 'hardware'])) {
    return _imgKitchen; // after "cleaning": Home Cleaning keeps its photo
  }
  if (n == 'food') return _imgFruits;
  return null;
}

/// Icon for categories without a photo.
IconData categoryIconFor(String name) {
  final n = name.toLowerCase();
  bool has(List<String> words) => words.any(n.contains);
  if (has(['baby'])) return Icons.child_care_outlined;
  if (has(['pest'])) return Icons.bug_report_outlined;
  if (has(['trash'])) return Icons.delete_outline_rounded;
  if (has(['air fresh'])) return Icons.air_rounded;
  if (has(['toilet', 'clean', 'laundry', 'dish'])) {
    return Icons.cleaning_services_outlined;
  }
  if (has(['electric', 'power'])) return Icons.electrical_services_rounded;
  if (has(['tool', 'hardware'])) return Icons.handyman_outlined;
  if (has(['appliance'])) return Icons.blender_outlined;
  if (has(['kitchen'])) return Icons.kitchen_outlined;
  if (has(['home'])) return Icons.chair_outlined;
  if (has(['ice cream'])) return Icons.icecream_outlined;
  if (has(['candy', 'chocolate'])) return Icons.cake_outlined;
  if (has(['frozen'])) return Icons.ac_unit_rounded;
  if (has(['baking'])) return Icons.bakery_dining_outlined;
  if (has(['breakfast'])) return Icons.free_breakfast_outlined;
  if (has(['sauce', 'pickle'])) return Icons.soup_kitchen_outlined;
  if (has(['canned'])) return Icons.inventory_2_outlined;
  if (has(['egg'])) return Icons.egg_outlined;
  if (has(['drink'])) return Icons.local_drink_outlined;
  if (has(['snack'])) return Icons.cookie_outlined;
  return Icons.shopping_basket_outlined;
}

class CategoryTile extends StatelessWidget {
  const CategoryTile({
    super.key,
    required this.name,
    this.imageUrl,
    this.icon = Icons.shopping_basket_outlined,
    this.onTap,
  });

  /// Uses [categoryImageFor] when [imageUrl] is not given.
  factory CategoryTile.named(String name, {Key? key, VoidCallback? onTap}) =>
      CategoryTile(
        key: key,
        name: name,
        imageUrl: categoryImageFor(name),
        icon: categoryIconFor(name),
        onTap: onTap,
      );

  final String name;
  final String? imageUrl;

  /// Shown when there is no photo.
  final IconData icon;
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
                    fallbackIcon: icon,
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
