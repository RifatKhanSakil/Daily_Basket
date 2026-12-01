// lib/units.dart
//
// Products are sold either per piece or by weight (see
// supabase/categories_and_units.sql):
//  - piece:  price per piece, stock_quantity = pieces.
//  - weight: price per kg, stock_quantity = GRAMS, pack_sizes_g = the packs a
//            customer can pick (e.g. 100, 250, 500, 1000). Buying "1 kg" ×5
//            means five 1 kg packs = 5 kg.
// The basket stores one entry per product + pack size: "productId" for piece
// items, "productId@250" for a 250 gm pack.

import 'common.dart';

bool isWeightProduct(RowMap p) => p['unit_type'] == 'weight';

/// Allowed pack sizes in grams, ascending (weight products only).
List<int> packSizesOf(RowMap p) {
  if (!isWeightProduct(p)) return const [];
  final raw = p['pack_sizes_g'];
  final sizes = <int>{
    if (raw is List)
      for (final v in raw)
        if (asInt(v) > 0) asInt(v),
  }.toList()..sort();
  return sizes.isEmpty ? const [1000] : sizes;
}

/// Pack shown first: 1 kg when offered, otherwise the largest.
int defaultPackOf(RowMap p) {
  final sizes = packSizesOf(p);
  return sizes.contains(1000) ? 1000 : sizes.last;
}

/// 250 → "250 gm", 1000 → "1 kg", 1500 → "1.5 kg".
String packLabel(int grams) {
  if (grams < 1000) return '$grams gm';
  final kg = grams / 1000;
  final s = kg == kg.truncateToDouble()
      ? kg.toStringAsFixed(0)
      : kg.toStringAsFixed(3).replaceFirst(RegExp(r'0+$'), '');
  return '$s kg';
}

/// Price of one unit the customer adds: a piece, or one pack.
double unitPriceFor(RowMap p, {int? packGrams}) {
  final price = asDouble(p['price']);
  if (!isWeightProduct(p)) return price;
  return round2(price * (packGrams ?? defaultPackOf(p)) / 1000);
}

/// "per piece" / "per kg" (or a custom unit label for piece items).
String priceUnitLabel(RowMap p) {
  if (isWeightProduct(p)) return 'per kg';
  final label = (p['unit_label'] ?? '').toString().trim();
  return label.isEmpty ? 'per piece' : label;
}

/// Stock in the product's own unit: grams for weight, pieces otherwise.
int stockOf(RowMap p) => asInt(p['stock_quantity']);

/// Human stock text: "12.5 kg" / "40 pcs".
String stockLabel(RowMap p) => amountLabel(p, stockOf(p));

/// [amount] (grams for weight products, pieces otherwise) as text.
String amountLabel(RowMap p, int amount) =>
    isWeightProduct(p) ? packLabel(amount) : '$amount pcs';

/// How much stock [quantity] units use: grams for packs, pieces otherwise.
int stockNeeded(int quantity, int? packGrams) =>
    packGrams == null ? quantity : quantity * packGrams;

/// The smallest amount that can be bought (one piece or the smallest pack).
int minimumPurchase(RowMap p) => isWeightProduct(p) ? packSizesOf(p).first : 1;

// ── Basket keys ─────────────────────────────────────────────────────────────

String cartKey(String productId, int? packGrams) =>
    packGrams == null ? productId : '$productId@$packGrams';

/// "abc@250" → ("abc", 250); "abc" → ("abc", null).
(String, int?) parseCartKey(String key) {
  final at = key.lastIndexOf('@');
  if (at <= 0) return (key, null);
  final grams = int.tryParse(key.substring(at + 1));
  return grams == null ? (key, null) : (key.substring(0, at), grams);
}

/// Stock a basket already uses for [productId], across all its pack sizes.
int basketUsage(Map<String, int> items, String productId) {
  var used = 0;
  items.forEach((key, qty) {
    final (pid, grams) = parseCartKey(key);
    if (pid == productId) used += stockNeeded(qty, grams);
  });
  return used;
}
