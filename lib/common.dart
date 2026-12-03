// lib/common.dart
//
// Shared helpers for Daily Basket: Supabase access, formatting, order-status
// metadata, pricing rules (mirrors the SQL in supabase/schema.sql) and small
// reusable widgets.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'theme/app_theme.dart';

typedef RowMap = Map<String, dynamic>;

SupabaseClient get db => Supabase.instance.client;

const String kLogoAsset = 'assets/images/daily_basket_logo.jpg';
const String kTagline = 'Fresh Choices, Happy Living';

// ── Business rules ───────────────────────────────────────────────────────────

/// Orders whose (discounted) amount is above this get free delivery.
const double kFreeDeliveryAbove = 1999;
const double kDeliveryFee = 80;

double deliveryFeeFor(double netAmount) =>
    netAmount <= 0 ? 0 : (netAmount > kFreeDeliveryAbove ? 0 : kDeliveryFee);

/// Phone: digits only, 1–11 digits.
final RegExp kPhonePattern = RegExp(r'^[0-9]{1,11}$');

final List<TextInputFormatter> kPhoneFormatters = [
  FilteringTextInputFormatter.digitsOnly,
  LengthLimitingTextInputFormatter(11),
];

String? validatePhone(String? v) {
  final s = v?.trim() ?? '';
  if (s.isEmpty) return 'Phone number is required';
  if (!kPhonePattern.hasMatch(s)) return 'Digits only, maximum 11 digits';
  return null;
}

// ── Conversions & formatting ────────────────────────────────────────────────

double asDouble(Object? v) => switch (v) {
  num n => n.toDouble(),
  String s => double.tryParse(s) ?? 0.0,
  _ => 0.0,
};

int asInt(Object? v) => switch (v) {
  num n => n.toInt(),
  String s => int.tryParse(s) ?? 0,
  _ => 0,
};

DateTime? asDate(Object? v) =>
    v == null ? null : DateTime.tryParse(v.toString())?.toLocal();

double round2(double v) => (v * 100).roundToDouble() / 100;

String _groupThousands(String digits) {
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write(',');
    buf.write(digits[i]);
  }
  return buf.toString();
}

/// 1234.5 -> "1,234.50 BDT"
String bdt(num value, {bool withUnit = true}) {
  final v = value.toDouble();
  final neg = v < 0;
  final fixed = v.abs().toStringAsFixed(2);
  final parts = fixed.split('.');
  final s = '${neg ? '-' : ''}${_groupThousands(parts[0])}.${parts[1]}';
  return withUnit ? '$s BDT' : s;
}

/// 10.0 -> "10", 12.5 -> "12.5"
String pct(num v) {
  final d = v.toDouble();
  return d == d.truncateToDouble()
      ? d.toStringAsFixed(0)
      : d.toStringAsFixed(2).replaceAll(RegExp(r'0+$'), '');
}

String two(int n) => n.toString().padLeft(2, '0');

String fmtDate(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';

String fmtDateTime(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final ampm = d.hour < 12 ? 'AM' : 'PM';
  return '${fmtDate(d)}  $h:${two(d.minute)} $ampm';
}

String invoiceNumber(RowMap order) {
  final n = order['invoice_no'];
  if (n != null) return 'INV-${n.toString().padLeft(6, '0')}';
  return 'INV-${order['id'].toString().substring(0, 8).toUpperCase()}';
}

// ── Order status & payment metadata ─────────────────────────────────────────

const List<String> kOrderStatuses = [
  'pending',
  'confirmed',
  'packed',
  'out_for_delivery',
  'delivered',
  'cancelled',
];

/// Progress steps shown in the order timeline.
const List<String> kLifecycleSteps = [
  'pending',
  'confirmed',
  'packed',
  'out_for_delivery',
  'delivered',
];

String statusLabel(String s) => switch (s) {
  'pending' => 'Pending',
  'confirmed' => 'Confirmed',
  'packed' => 'Packed',
  'out_for_delivery' => 'Out for Delivery',
  'delivered' => 'Delivered',
  'cancelled' => 'Cancelled',
  _ => s,
};

IconData statusIcon(String s) => switch (s) {
  'pending' => Icons.hourglass_top_rounded,
  'confirmed' => Icons.verified_outlined,
  'packed' => Icons.inventory_2_outlined,
  'out_for_delivery' => Icons.local_shipping_outlined,
  'delivered' => Icons.home_outlined,
  'cancelled' => Icons.cancel_outlined,
  _ => Icons.help_outline,
};

Color statusColor(String s) => switch (s) {
  'pending' => AppColors.warning,
  'confirmed' => AppColors.info,
  'packed' =>
    AppColors.isDark ? const Color(0xFFCE93D8) : const Color(0xFF6A1B9A),
  'out_for_delivery' =>
    AppColors.isDark ? const Color(0xFF4DD0E1) : const Color(0xFF00838F),
  'delivered' => AppColors.success,
  'cancelled' => AppColors.danger,
  _ => Colors.grey,
};

/// Invoices can be downloaded from confirmation onwards.
bool invoiceAvailable(String status) => const {
  'confirmed',
  'packed',
  'out_for_delivery',
  'delivered',
}.contains(status);

/// Like [invoiceAvailable], plus cancelled orders that had been confirmed or
/// paid: their invoice shows CANCELLED and the refund.
bool invoiceAvailableFor(RowMap order) {
  final status = (order['status'] ?? '').toString();
  if (invoiceAvailable(status)) return true;
  return status == 'cancelled' &&
      (order['confirmed_at'] != null || asDouble(order['paid_amount']) > 0);
}

/// Refund of a cancelled order that was paid online (supabase/refunds.sql):
/// null when there is nothing to refund.
String? refundStatusOf(RowMap order) {
  if (order['status'] != 'cancelled') return null;
  if (asDouble(order['paid_amount']) <= 0) return null;
  return (order['refund_status'] ?? 'pending').toString();
}

/// "Refunded ৳850", "Refund processing", "Refund pending".
String? refundLabel(RowMap order, {String Function(num) money = taka}) {
  final paid = asDouble(order['paid_amount']);
  return switch (refundStatusOf(order)) {
    null => null,
    'refunded' =>
      'Refunded ${money(paid)}${kPaymentsTestMode ? ' (test)' : ''}',
    'processing' => 'Refund of ${money(paid)} processing',
    _ => 'Refund of ${money(paid)} pending',
  };
}

bool customerCanCancel(String status) => status == 'pending';

/// Customers may add products until the order is packed.
bool customerCanAddItems(String status) =>
    status == 'pending' || status == 'confirmed';

/// Next status an inventory manager / admin can move the order to.
String? nextStaffStatus(String status) => switch (status) {
  'pending' => 'confirmed',
  'confirmed' => 'packed',
  'packed' => 'out_for_delivery',
  'out_for_delivery' => 'delivered',
  _ => null,
};

String staffActionLabel(String next) => switch (next) {
  'confirmed' => 'Confirm order',
  'packed' => 'Mark as packed',
  'out_for_delivery' => 'Dispatch',
  'delivered' => 'Enter delivery code',
  _ => statusLabel(next),
};

bool staffCanCancel(String status) =>
    status == 'pending' || status == 'confirmed';

const Map<String, String> kPaymentMethods = {
  'bkash': 'bKash',
  'bank': 'Card / Bank',
  'cod': 'Cash on Delivery',
};

String paymentLabel(Object? pm) =>
    kPaymentMethods[pm?.toString()] ?? (pm?.toString() ?? '-');

IconData paymentIcon(String pm) => switch (pm) {
  'bkash' => Icons.phone_android,
  'bank' => Icons.credit_card,
  _ => Icons.payments_outlined,
};

/// The SSLCommerz store is a sandbox: payments are simulated, no real money,
/// and refunds are simulated too (the Edge Function marks them refunded
/// without contacting SSLCommerz). Set to false when the live store keys are
/// in Supabase (and SSLCZ_LIVE=true).
const bool kPaymentsTestMode = true;

/// bKash and Card / Bank are paid online (SSLCommerz) before delivery.
bool isOnlinePayment(Object? pm) => pm == 'bkash' || pm == 'bank';

/// What is still owed online (0 for cash orders and fully paid ones).
double amountDue(RowMap order) {
  if (!isOnlinePayment(order['payment_method'])) return 0;
  final due = asDouble(order['total_amount']) - asDouble(order['paid_amount']);
  return due < 0.005 ? 0 : (due * 100).round() / 100;
}

/// Cash the delivery person collects at the door: the whole total for cash
/// orders, and whatever is still unpaid for online ones (e.g. products the
/// customer added after paying).
double amountToCollect(RowMap order) {
  if (isOnlinePayment(order['payment_method'])) return amountDue(order);
  final total = asDouble(order['total_amount']);
  return total < 0.005 ? 0 : (total * 100).round() / 100;
}

/// "bKash • Paid", "Card / Bank • ৳120 due", "Cash on Delivery".
String paymentSummary(
  RowMap order, {
  String Function(num) money = taka,
  String separator = ' • ',
}) {
  final label = paymentLabel(order['payment_method']);
  if (!isOnlinePayment(order['payment_method'])) return label;
  final refund = refundStatusOf(order);
  if (refund != null) {
    return '$label$separator${refund == 'refunded' ? 'Refunded' : 'Refund pending'}';
  }
  final due = amountDue(order);
  if (due == 0) return '$label${separator}Paid';
  if (asDouble(order['paid_amount']) > 0) {
    return '$label$separator${money(due)} due';
  }
  return '$label${separator}Unpaid';
}

// ── Pricing (mirrors recalc_order_totals in SQL) ────────────────────────────

class PriceLine {
  const PriceLine({
    required this.unitPrice,
    required this.discountPercent,
    required this.quantity,
  });

  final double unitPrice;
  final double discountPercent;
  final int quantity;

  double get discountedUnit => round2(unitPrice * (1 - discountPercent / 100));
  double get gross => unitPrice * quantity;
  double get lineTotal => discountedUnit * quantity;
}

class PriceBreakdown {
  const PriceBreakdown({
    required this.itemsTotal,
    required this.productDiscount,
    required this.subtotal,
    required this.flatPercent,
    required this.flatAmount,
    required this.deliveryFee,
    required this.total,
  });

  factory PriceBreakdown.compute(Iterable<PriceLine> lines, double flatPct) {
    var gross = 0.0;
    var sub = 0.0;
    for (final l in lines) {
      gross += l.gross;
      sub += l.lineTotal;
    }
    gross = round2(gross);
    sub = round2(sub);
    final flat = round2(sub * flatPct / 100);
    final net = round2(sub - flat);
    final fee = deliveryFeeFor(net);
    return PriceBreakdown(
      itemsTotal: gross,
      productDiscount: round2(gross - sub),
      subtotal: sub,
      flatPercent: flatPct,
      flatAmount: flat,
      deliveryFee: fee,
      total: round2(net + fee),
    );
  }

  /// Uses the totals stored on an order row.
  factory PriceBreakdown.fromOrder(RowMap o) => PriceBreakdown(
    itemsTotal: asDouble(o['items_total']),
    productDiscount: asDouble(o['product_discount_total']),
    subtotal: asDouble(o['subtotal']),
    flatPercent: asDouble(o['flat_discount_percent']),
    flatAmount: asDouble(o['flat_discount_amount']),
    deliveryFee: asDouble(o['delivery_fee']),
    total: asDouble(o['total_amount']),
  );

  final double itemsTotal;
  final double productDiscount;
  final double subtotal;
  final double flatPercent;
  final double flatAmount;
  final double deliveryFee;
  final double total;

  double get net => round2(subtotal - flatAmount);

  /// How much more to spend for free delivery (0 when already free).
  double get toFreeDelivery =>
      net > kFreeDeliveryAbove ? 0 : round2(kFreeDeliveryAbove + 1 - net);
}

/// Product discount that applies to a sale. During an occasional discount
/// products sell at their regular price and only the occasion discount is
/// taken off the order — discounts never stack (mirrors _add_order_lines).
double effectiveProductDiscount(Object? productPercent, double occasionPct) =>
    occasionPct > 0 ? 0 : asDouble(productPercent);

PriceLine priceLineFromItem(RowMap item) => PriceLine(
  unitPrice: asDouble(item['unit_price']),
  discountPercent: asDouble(item['discount_percent']),
  quantity: asInt(item['quantity']),
);

/// Customers see a switched-on offer this many days before it starts.
const int kOfferPreviewDays = 7;

/// Switched on and within its dates.
bool promoIsLive(RowMap p, DateTime now) {
  if (p['is_active'] != true) return false;
  final s = asDate(p['starts_at']);
  final e = asDate(p['ends_at']);
  return (s == null || !now.isBefore(s)) && (e == null || !now.isAfter(e));
}

/// Switched on and starting within [kOfferPreviewDays].
bool promoIsUpcoming(RowMap p, DateTime now) {
  if (p['is_active'] != true) return false;
  final s = asDate(p['starts_at']);
  if (s == null || !now.isBefore(s)) return false;
  return s.difference(now) <= const Duration(days: kOfferPreviewDays);
}

/// Active occasional flat discount (0 when none).
Future<double> fetchActiveFlatDiscount() async {
  try {
    final v = await db.rpc('get_active_flat_discount');
    return asDouble(v);
  } catch (_) {
    return 0;
  }
}

// ── Errors & feedback ───────────────────────────────────────────────────────

String errorText(Object e) {
  if (e is PostgrestException) {
    if (e.code == '23505') return 'That item already exists.';
    if (e.code == '23503') {
      return 'This record is still referenced elsewhere (e.g. by orders).';
    }
    if (e.code == 'PGRST202') {
      return 'Database function missing — run supabase/schema.sql in the '
          'Supabase SQL editor.';
    }
    return e.message;
  }
  if (e is StorageException) return 'Storage: ${e.message}';
  if (e is AuthException) return e.message;
  return e.toString();
}

void toast(BuildContext context, String message, {bool error = false}) {
  final scheme = Theme.of(context).colorScheme;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? scheme.error : null,
        behavior: SnackBarBehavior.floating,
      ),
    );
}

Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String action = 'Confirm',
  bool destructive = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Back'),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: Theme.of(ctx).colorScheme.error,
                )
              : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok ?? false;
}

// ── Widgets ─────────────────────────────────────────────────────────────────

class BrandTitle extends StatelessWidget {
  const BrandTitle({super.key, this.subtitle});

  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Image.asset(
            kLogoAsset,
            height: 32,
            width: 32,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const Icon(Icons.shopping_basket),
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Daily Basket', overflow: TextOverflow.ellipsis),
              if (subtitle != null)
                Text(
                  subtitle!,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key, this.dense = false});

  final String status;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final c = statusColor(status);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 8 : 10,
        vertical: dense ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(statusIcon(status), size: dense ? 13 : 15, color: c),
          const SizedBox(width: 4),
          Text(
            statusLabel(status),
            style: TextStyle(
              color: c,
              fontWeight: FontWeight.w600,
              fontSize: dense ? 11 : 12,
            ),
          ),
        ],
      ),
    );
  }
}

/// The theme makes Filled/Outlined buttons full width (Size.fromHeight).
/// Buttons that sit in a Row next to others need this, or the row has
/// "infinite width" and nothing in it is drawn.
const Size kCompactButtonSize = Size(0, 40);

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    // Scrollable so RefreshIndicator still works.
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 120),
        Icon(icon, size: 56, color: Theme.of(context).colorScheme.outline),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text(message, textAlign: TextAlign.center),
        ),
      ],
    );
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline,
              size: 48,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Label/value row used in bill summaries.
class SummaryRow extends StatelessWidget {
  const SummaryRow(
    this.label,
    this.value, {
    super.key,
    this.bold = false,
    this.valueColor,
  });

  final String label;
  final String value;
  final bool bold;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final base = bold
        ? Theme.of(context).textTheme.titleMedium
        : Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: base)),
          Text(
            value,
            style: base?.copyWith(
              color: valueColor,
              fontWeight: bold ? FontWeight.bold : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class BillSummary extends StatelessWidget {
  const BillSummary(this.b, {super.key});

  final PriceBreakdown b;

  @override
  Widget build(BuildContext context) {
    final green = AppColors.success;
    return Column(
      children: [
        SummaryRow('Items total', bdt(b.itemsTotal)),
        if (b.productDiscount > 0)
          SummaryRow(
            'Product discounts',
            '- ${bdt(b.productDiscount)}',
            valueColor: green,
          ),
        SummaryRow('Subtotal', bdt(b.subtotal)),
        if (b.flatPercent > 0)
          SummaryRow(
            'Occasional discount (${pct(b.flatPercent)}%)',
            '- ${bdt(b.flatAmount)}',
            valueColor: green,
          ),
        SummaryRow(
          'Delivery charge',
          b.deliveryFee == 0 ? 'FREE' : bdt(b.deliveryFee),
          valueColor: b.deliveryFee == 0 ? green : null,
        ),
        const Divider(),
        SummaryRow('Total payable', bdt(b.total), bold: true),
      ],
    );
  }
}

// ── Realtime ────────────────────────────────────────────────────────────────

/// Subscribes to Postgres changes on [tables] and calls [onChange]
/// (debounced). Returns a disposer. Silently does nothing if Realtime is not
/// enabled for the table.
VoidCallback listenToTables(
  String channelName,
  List<String> tables,
  VoidCallback onChange, {
  String? filterColumn,
  Object? filterValue,
}) {
  Timer? debounce;
  var channel = db.channel(
    '$channelName-${DateTime.now().microsecondsSinceEpoch}',
  );
  for (final t in tables) {
    channel = channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: t,
      filter: (filterColumn != null && filterValue != null)
          ? PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: filterColumn,
              value: filterValue,
            )
          : null,
      callback: (_) {
        debounce?.cancel();
        debounce = Timer(const Duration(milliseconds: 400), onChange);
      },
    );
  }
  channel.subscribe();
  return () {
    debounce?.cancel();
    db.removeChannel(channel);
  };
}

// ── Customer UI price format ────────────────────────────────────────────────

/// Customer-facing price: 120 -> "৳120", 1234.5 -> "৳1,234.50".
String taka(num value) {
  final v = value.toDouble();
  final neg = v < 0;
  final whole = v.abs() == v.abs().truncateToDouble();
  final fixed = v.abs().toStringAsFixed(whole ? 0 : 2);
  final parts = fixed.split('.');
  final s =
      _groupThousands(parts[0]) + (parts.length > 1 ? '.${parts[1]}' : '');
  return '${neg ? '-' : ''}৳$s';
}

// ── Greeting ────────────────────────────────────────────────────────────────

/// Time-of-day greeting:
///   05:30–11:59 Good morning · 12:00–14:59 Good noon ·
///   15:00–17:30 Good afternoon · 17:31–19:30 Good evening ·
///   19:31–05:29 Good night.
String greetingFor(DateTime t) {
  final m = t.hour * 60 + t.minute;
  if (m >= 5 * 60 + 30 && m < 12 * 60) return 'Good morning';
  if (m >= 12 * 60 && m < 15 * 60) return 'Good noon';
  if (m >= 15 * 60 && m <= 17 * 60 + 30) return 'Good afternoon';
  if (m > 17 * 60 + 30 && m <= 19 * 60 + 30) return 'Good evening';
  return 'Good night';
}

// ── Auto-confirm (supabase/auto_confirm_orders.sql) ─────────────────────────

/// Pending orders the store hasn't confirmed are confirmed automatically
/// after this long; customers can cancel only before then.
const Duration kAutoConfirmAfter = Duration(minutes: 2);

/// When a pending order will be confirmed automatically (null otherwise).
DateTime? autoConfirmAt(RowMap order) {
  if (order['status'] != 'pending') return null;
  return asDate(order['created_at'])?.add(kAutoConfirmAfter);
}

/// Customer may cancel: still pending and within the first 2 minutes.
bool customerCanCancelOrder(RowMap order, {DateTime? now}) {
  if (!customerCanCancel((order['status'] ?? '').toString())) return false;
  final at = autoConfirmAt(order);
  return at == null || (now ?? DateTime.now()).isBefore(at);
}

/// "2:31 PM"
String fmtTime(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${two(d.minute)} ${d.hour < 12 ? 'AM' : 'PM'}';
}

/// Confirms overdue pending orders now (backup for the database schedule).
/// Never throws.
Future<void> runAutoConfirm() async {
  try {
    await db.rpc('auto_confirm_pending_orders');
  } catch (_) {
    // Not deployed yet, offline, or signed out — the schedule still runs.
  }
}
