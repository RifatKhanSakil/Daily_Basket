// Shared test data: product and order rows shaped like Supabase results.

import 'package:daily_basket/common.dart';

RowMap product({
  String id = 'p1',
  String name = 'Potato',
  num price = 100,
  num discountPercent = 0,
  int stock = 10,
  bool available = true,
  String? categoryId = 'c1',
  String? description,
  String? createdAt,
  String unitType = 'piece',
  List<int> packSizes = const [],
}) => {
  'id': id,
  'name': name,
  'price': price,
  'discount_percent': discountPercent,
  'stock_quantity': stock,
  'is_available': available,
  'category_id': categoryId,
  'description': description,
  'image_url': null,
  'created_at': createdAt,
  'unit_type': unitType,
  'pack_sizes_g': packSizes,
};

/// A product sold by weight: [pricePerKg], [stockGrams], pack sizes in grams.
RowMap weightProduct({
  String id = 'w1',
  String name = 'Kacha Morich',
  num pricePerKg = 100,
  num discountPercent = 0,
  int stockGrams = 5000,
  List<int> packs = const [100, 250, 500, 1000],
  bool available = true,
}) => product(
  id: id,
  name: name,
  price: pricePerKg,
  discountPercent: discountPercent,
  stock: stockGrams,
  available: available,
  unitType: 'weight',
  packSizes: packs,
);

RowMap category({String id = 'c1', String name = 'Vegetables'}) => {
  'id': id,
  'name': name,
};

RowMap orderItem({
  String name = 'Potato',
  num unitPrice = 100,
  num discountPercent = 0,
  int quantity = 1,
  bool addedAfterConfirmation = false,
}) {
  final line = PriceLine(
    unitPrice: unitPrice.toDouble(),
    discountPercent: discountPercent.toDouble(),
    quantity: quantity,
  );
  return {
    'product_name': name,
    'unit_price': unitPrice,
    'discount_percent': discountPercent,
    'discounted_unit_price': line.discountedUnit,
    'quantity': quantity,
    'line_total': line.lineTotal,
    'added_after_confirmation': addedAfterConfirmation,
    'created_at': '2026-11-27T10:00:00Z',
  };
}

/// An order row whose totals are computed the same way as the database.
RowMap order({
  List<RowMap> items = const [],
  String status = 'confirmed',
  num flatPercent = 0,
  int? invoiceNo = 42,
  String paymentMethod = 'cod',
}) {
  final b = PriceBreakdown.compute(
    items.map(priceLineFromItem),
    flatPercent.toDouble(),
  );
  return {
    'id': '0a1b2c3d-1111-2222-3333-444455556666',
    'invoice_no': invoiceNo,
    'status': status,
    'customer_name': 'Rifat',
    'phone': '01712345678',
    'delivery_address': 'Uttara-11, Dhaka',
    'payment_method': paymentMethod,
    'created_at': '2026-11-27T09:30:00Z',
    'items_total': b.itemsTotal,
    'product_discount_total': b.productDiscount,
    'subtotal': b.subtotal,
    'flat_discount_percent': flatPercent,
    'flat_discount_amount': b.flatAmount,
    'delivery_fee': b.deliveryFee,
    'total_amount': b.total,
  };
}
