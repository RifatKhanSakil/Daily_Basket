// lib/ration.dart
//
// Daily Basket Monthly (monthly ration): pricing, labels and status helpers.
// Pure functions — the server (supabase/ration.sql, apply_ration) prices the
// real application from the same rules, so what the customer sees here is
// what they are charged.

import 'common.dart';

/// Charges per month for each period: a daily item is delivered 30 times,
/// a weekly one 4 times, a monthly one once.
const kRationPeriods = {'day': 30, 'week': 4, 'month': 1};

int rationPeriodsOf(String? period) => kRationPeriods[period] ?? 1;

/// "per day" / "per week" / "per month".
String rationPeriodLabel(String? period) => 'per ${period ?? 'month'}';

String _trim(num n) => n == n.roundToDouble()
    ? n.round().toString()
    : n.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');

/// A chosen amount as text: 0.25 L → "250 ml", 1.5 → "1.5 L", 3 kg → "3 kg",
/// 6 eggs → "6 pcs", 500 BDT → "৳500".
String rationQtyLabel(String unit, num qty) {
  switch (unit) {
    case 'L':
      return qty < 1 ? '${(qty * 1000).round()} ml' : '${_trim(qty)} L';
    case 'kg':
      return '${_trim(qty)} kg';
    case 'pc':
      return qty == 1 ? '1 pc' : '${_trim(qty)} pcs';
    default:
      return taka(qty);
  }
}

/// Price for [qty] of a ration item over a whole month.
double rationLineTotal(RowMap item, num qty) =>
    (qty * asDouble(item['unit_price']) * rationPeriodsOf('${item['period']}'))
        .toDouble();

/// Month total for [chosen] (item key → amount; missing or 0 = not chosen).
double rationTotal(Iterable<RowMap> items, Map<String, num> chosen) {
  var total = 0.0;
  for (final item in items) {
    final qty = chosen['${item['key']}'] ?? 0;
    if (qty > 0) total += rationLineTotal(item, qty);
  }
  return total;
}

/// The flat subscriber discount in taka for a [subtotal] at [percent] %.
double rationDiscountAmount(double subtotal, num percent) =>
    round2(subtotal * percent / 100);

/// [subtotal] after the flat subscriber discount.
double rationNetTotal(double subtotal, num percent) =>
    round2(subtotal - rationDiscountAmount(subtotal, percent));

/// 10 → "10%", 2.5 → "2.5%".
String rationPercentLabel(num percent) => '${_trim(percent)}%';

/// The options of an item as numbers (Postgres numeric[] arrives as a list).
List<num> rationOptionsOf(RowMap item) {
  final raw = item['options'];
  if (raw is! List) return const [];
  return [
    for (final o in raw)
      if (o is num) o else if (num.tryParse('$o') != null) num.parse('$o'),
  ];
}

/// "1 L per day" / "3 kg per month" / "৳1,500 per week".
String rationChoiceLabel(RowMap itemOrLine, num qty) =>
    '${rationQtyLabel('${itemOrLine['unit']}', qty)} '
    '${rationPeriodLabel('${itemOrLine['period']}')}';

/// Display status of a subscription row. An approved ration whose month is
/// over shows as "expired" even before the server marks it.
String rationStatusOf(RowMap sub, {DateTime? now}) {
  final status = '${sub['status']}';
  if (status == 'active') {
    final end = asDate(sub['ends_on']);
    final today = now ?? DateTime.now();
    if (end != null &&
        DateTime(
          end.year,
          end.month,
          end.day,
        ).isBefore(DateTime(today.year, today.month, today.day))) {
      return 'expired';
    }
  }
  return status;
}

/// Days left in an active ration, counting today (0 once it has ended).
int rationDaysLeft(RowMap sub, {DateTime? now}) {
  final end = asDate(sub['ends_on']);
  if (end == null) return 0;
  final today = now ?? DateTime.now();
  final days = DateTime(
    end.year,
    end.month,
    end.day,
  ).difference(DateTime(today.year, today.month, today.day)).inDays;
  return days < 0 ? 0 : days + 1;
}

/// Total length of the ration period in days (start → end, inclusive).
int rationLengthDays(RowMap sub) {
  final s = asDate(sub['starts_on']);
  final e = asDate(sub['ends_on']);
  if (s == null || e == null) return 0;
  return DateTime(
        e.year,
        e.month,
        e.day,
      ).difference(DateTime(s.year, s.month, s.day)).inDays +
      1;
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "5 Dec 2026" from a date column / timestamp, or "—".
String rationDate(Object? v) {
  final d = asDate(v);
  return d == null ? '—' : '${d.day} ${_months[d.month - 1]} ${d.year}';
}

/// Friendly status name for customers and the Admin.
String rationStatusLabel(String status) => switch (status) {
  'pending_review' => 'Application sent',
  'awaiting_payment' => 'Confirmed: pay now',
  'pending_approval' => 'Paid: waiting for approval',
  'active' => 'Active',
  'expired' => 'Ended',
  'rejected' => 'Not approved',
  'cancelled' => 'Cancelled',
  _ => status,
};

/// "Refund requested" / "Refund processing" / "Refunded" / "Refund failed".
String? rationRefundLabel(RowMap sub) => switch (sub['refund_status']) {
  'pending' => 'Refund requested',
  'processing' => 'Refund processing',
  'refunded' => 'Refunded to bKash',
  'failed' => 'Refund failed — will be sent manually',
  _ => null,
};

/// A number without trailing zeros, for text fields: 10.0 → "10", 2.5 → "2.5".
String rationNumberText(num n) => _trim(n);

// ── Budget items: products picked within the budget ─────────────────────────

/// Weight products are priced per kg and chosen in grams; others per piece.
bool rationIsWeight(RowMap product) => product['unit_type'] == 'weight';

/// What [qty] of [product] costs (grams for weight products, pieces otherwise).
double rationPickCost(RowMap product, int qty) {
  final price = asDouble(product['price']);
  return rationIsWeight(product) ? price * qty / 1000 : price * qty;
}

/// How much one tap on + / − adds: 250 g, or one piece.
int rationPickStep(RowMap product) => rationIsWeight(product) ? 250 : 1;

/// "500 g", "1.5 kg", "3 pcs".
String rationPickLabel(RowMap product, int qty) {
  if (!rationIsWeight(product)) return qty == 1 ? '1 pc' : '$qty pcs';
  return qty < 1000 ? '$qty g' : '${_trim(qty / 1000)} kg';
}

/// "৳120 per kg" / "৳40 each".
String rationPriceLabel(RowMap product) =>
    '${taka(asDouble(product['price']))} ${rationIsWeight(product) ? 'per kg' : 'each'}';

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// When an item arrives: daily items every morning, weekly items on the
/// weekday the ration started, monthly items at the start of the month.
String rationDeliveryText(String? period, Object? startsOn) {
  switch (period) {
    case 'day':
      return 'Delivered every morning';
    case 'week':
      final d = asDate(startsOn);
      return d == null
          ? 'Delivered once a week'
          : 'Delivered every ${_weekdays[d.weekday - 1]}';
    default:
      return 'Delivered at the start of your month';
  }
}

// ── Skipping days and the delivery list ──────────────────────────────────────

/// The first day a delivery can still be skipped (or un-skipped): until 8 pm
/// Bangladesh time the day before, so after 8 pm the day after tomorrow.
DateTime rationEarliestSkip({DateTime? now}) {
  final dhaka = (now ?? DateTime.now()).toUtc().add(const Duration(hours: 6));
  return DateTime(
    dhaka.year,
    dhaka.month,
    dhaka.day + (dhaka.hour >= 20 ? 2 : 1),
  );
}

/// 2026-12-05 for the server's date parameters.
String rationIsoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// How many days a customer may skip per ration.
const kRationMaxSkips = 7;

/// One line of the delivery list: "Milk: 1 L", "Tomato: 500 g" or a note when
/// the customer has not chosen products for a budget item yet.
String rationDueLineText(RowMap line) => switch (line['kind']) {
  'fixed' =>
    '${line['item']}: ${rationQtyLabel('${line['unit']}', asDouble(line['qty']))}',
  'pick' =>
    '${line['product']}: ${rationPickLabel({'unit_type': line['unit_type']}, asInt(line['qty']))}',
  _ =>
    '${line['item']}: no products chosen yet (budget ${taka(asDouble(line['budget']))})',
};

/// Packing totals for a day's list: Milk 12 L · Eggs 40 pcs · Tomato 8.5 kg …
/// (skipped customers are left out).
List<(String, String)> rationPackingTotals(Iterable<RowMap> rows) {
  final fixed = <String, (String name, String unit, double qty)>{};
  final picks = <String, (String name, String type, int qty)>{};
  for (final r in rows) {
    if (r['skipped'] == true) continue;
    for (final l in (r['lines'] as List? ?? const [])) {
      final line = Map<String, dynamic>.from(l as Map);
      if (line['kind'] == 'fixed') {
        final key = '${line['key']}';
        final old = fixed[key];
        fixed[key] = (
          '${line['item']}',
          '${line['unit']}',
          (old?.$3 ?? 0) + asDouble(line['qty']),
        );
      } else if (line['kind'] == 'pick') {
        final key = '${line['product_id']}';
        final old = picks[key];
        picks[key] = (
          '${line['product']}',
          '${line['unit_type']}',
          (old?.$3 ?? 0) + asInt(line['qty']),
        );
      }
    }
  }
  final sortedPicks = picks.values.toList()
    ..sort((a, b) => a.$1.toLowerCase().compareTo(b.$1.toLowerCase()));
  return [
    for (final f in fixed.values) (f.$1, rationQtyLabel(f.$2, f.$3)),
    for (final p in sortedPicks)
      (p.$1, rationPickLabel({'unit_type': p.$2}, p.$3)),
  ];
}
