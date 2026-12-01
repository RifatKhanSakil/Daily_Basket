// lib/admin_ration.dart
//
// Admin → Ration tab: Daily Basket Monthly applications. The Admin sees who
// applied (name, phone, address), what they chose, what they paid and, once
// approved, the subscription duration. Paid applications wait for Approve /
// Reject; a rejection refunds the bKash payment. "Settings" holds the flat
// subscriber discount and the product each ration item takes its price from.

import 'dart:async';

import 'package:flutter/material.dart';

import 'common.dart';
import 'category_tree.dart';
import 'ration.dart';
import 'ration_deliveries.dart';
import 'theme/app_theme.dart';

class RationAdminTab extends StatefulWidget {
  const RationAdminTab({super.key});

  @override
  State<RationAdminTab> createState() => _RationAdminTabState();
}

enum _Filter { review, payment, paid, active, other, all }

class _RationAdminTabState extends State<RationAdminTab> {
  List<RowMap> _subs = const [];

  /// Ration id → the products the customer chose for their budget items.
  Map<String, List<RowMap>> _picks = const {};
  bool _loading = true;
  String? _error;
  _Filter _filter = _Filter.review;
  final Set<Object> _busy = {};
  VoidCallback? _unsubscribe;

  @override
  void initState() {
    super.initState();
    _load();
    _unsubscribe = listenToTables('admin-ration', [
      'ration_subscriptions',
    ], () => _load(silent: true));
  }

  @override
  void dispose() {
    _unsubscribe?.call();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final rows = await db
          .from('ration_subscriptions')
          .select()
          .neq('status', 'cancelled')
          .order('created_at', ascending: false);
      final picks = <String, List<RowMap>>{};
      try {
        final pickRows = await db
            .from('ration_picks')
            .select('ration_id, item_key, qty, products(name, unit_type)');
        for (final r in List<RowMap>.from(pickRows)) {
          picks.putIfAbsent('${r['ration_id']}', () => []).add(r);
        }
      } catch (_) {
        // picks are a nice-to-have on the card
      }
      if (!mounted) return;
      setState(() {
        _subs = List<RowMap>.from(rows);
        _picks = picks;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = errorText(e);
        _loading = false;
      });
    }
  }

  bool _matches(RowMap s, _Filter f) {
    final status = rationStatusOf(s);
    return switch (f) {
      _Filter.review => status == 'pending_review',
      _Filter.payment => status == 'awaiting_payment',
      _Filter.paid => status == 'pending_approval',
      _Filter.active => status == 'active',
      _Filter.other => const {'rejected', 'expired'}.contains(status),
      _Filter.all => true,
    };
  }

  /// Step 1: accept the application; the customer can then pay.
  Future<void> _confirm(RowMap s) async {
    final ok = await confirmDialog(
      context,
      title: 'Confirm this application?',
      message:
          '${s['customer_name'] ?? 'The customer'} will be asked to pay '
          '${taka(asDouble(s['total_amount']))} with bKash. The amount is '
          'locked now.',
      action: 'Confirm',
    );
    if (!ok) return;
    await _run(s, () async {
      await db.rpc('confirm_ration', params: {'p_id': s['id']});
      if (mounted) toast(context, 'Confirmed. The customer can pay now.');
    });
  }

  Future<void> _approve(RowMap s) async {
    final ok = await confirmDialog(
      context,
      title: 'Approve this ration?',
      message:
          '${s['customer_name'] ?? 'The customer'} paid ${taka(asDouble(s['paid_amount']))}. '
          'Their month starts today.',
      action: 'Approve',
    );
    if (!ok) return;
    await _run(s, () async {
      await db.rpc('approve_ration', params: {'p_id': s['id']});
      if (mounted) toast(context, 'Ration approved. The month starts today.');
    });
  }

  Future<void> _reject(RowMap s) async {
    final reason = TextEditingController();
    final paid = asDouble(s['paid_amount']) > 0;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reject this ration?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              paid
                  ? '${taka(asDouble(s['paid_amount']))} will be refunded to '
                        'the customer\'s bKash.'
                  : 'Nothing was paid, so there is nothing to refund.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reason,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Reason (shown to the customer)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(paid ? 'Reject & refund' : 'Reject'),
          ),
        ],
      ),
    );
    final text = reason.text.trim();
    reason.dispose();
    if (go != true) return;
    await _run(s, () async {
      await db.rpc(
        'reject_ration',
        params: {'p_id': s['id'], 'p_reason': text},
      );
      if (paid) await _refund(s, quiet: true);
      if (mounted) toast(context, 'Ration rejected.');
    });
  }

  /// Asks the payment server to refund a rejected ration (safe to repeat to
  /// check progress).
  Future<void> _refund(RowMap s, {bool quiet = false}) async {
    try {
      final res = await db.functions.invoke(
        'sslcommerz/refund',
        body: {'ration_id': s['id'].toString()},
      );
      final data = res.data;
      if (!quiet && mounted && data is Map) {
        final status = '${data['refund_status']}';
        final error = data['error'];
        toast(
          context,
          status == 'refunded'
              ? 'Refunded${data['test'] == true ? ' (test mode)' : ''}.'
              : error != null
              ? 'Refund $status: $error'
              : 'Refund $status.',
          error: status == 'failed',
        );
      }
    } catch (e) {
      if (!quiet && mounted) toast(context, errorText(e), error: true);
    }
    await _load(silent: true);
  }

  Future<void> _markRefunded(RowMap s) async {
    final ok = await confirmDialog(
      context,
      title: 'Mark as refunded?',
      message:
          'Do this only after you refunded ${taka(asDouble(s['paid_amount']))} '
          'in the SSLCommerz merchant panel.',
      action: 'Mark refunded',
    );
    if (!ok) return;
    await _run(s, () async {
      await db.rpc('mark_ration_refunded', params: {'p_id': s['id']});
    });
  }

  Future<void> _run(RowMap s, Future<void> Function() action) async {
    final id = s['id'];
    if (_busy.contains(id)) return;
    setState(() => _busy.add(id));
    try {
      await action();
      await _load(silent: true);
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorView(message: _error!, onRetry: _load);

    final shown = _subs.where((s) => _matches(s, _filter)).toList();
    int count(_Filter f) => _subs.where((s) => _matches(s, f)).length;
    final labels = {
      _Filter.review: 'New applications (${count(_Filter.review)})',
      _Filter.payment: 'Awaiting payment (${count(_Filter.payment)})',
      _Filter.paid: 'Paid: approve (${count(_Filter.paid)})',
      _Filter.active: 'Active (${count(_Filter.active)})',
      _Filter.other: 'Ended / rejected (${count(_Filter.other)})',
      _Filter.all: 'All (${_subs.length})',
    };

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final f in _Filter.values)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(labels[f]!),
                            selected: _filter == f,
                            showCheckmark: false,
                            onSelected: (_) => setState(() => _filter = f),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Ration deliveries',
                icon: const Icon(Icons.local_shipping_outlined),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const RationDeliveriesScreen(),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Ration settings',
                icon: const Icon(Icons.tune_rounded),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const RationSettingsScreen(),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: shown.isEmpty
                ? ListView(
                    children: [
                      const SizedBox(height: 80),
                      Center(
                        child: Text(
                          _filter == _Filter.review
                              ? 'No new applications to review.'
                              : 'Nothing here yet.',
                          style: AppText.body.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: shown.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, i) => _RationCard(
                      sub: shown[i],
                      busy: _busy.contains(shown[i]['id']),
                      picks: _picks['${shown[i]['id']}'] ?? const [],
                      onConfirm: () => _confirm(shown[i]),
                      onApprove: () => _approve(shown[i]),
                      onReject: () => _reject(shown[i]),
                      onRefund: () => _refund(shown[i]),
                      onMarkRefunded: () => _markRefunded(shown[i]),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

class _RationCard extends StatelessWidget {
  const _RationCard({
    required this.sub,
    required this.busy,
    required this.picks,
    required this.onConfirm,
    required this.onApprove,
    required this.onReject,
    required this.onRefund,
    required this.onMarkRefunded,
  });

  final RowMap sub;
  final bool busy;
  final List<RowMap> picks;
  final VoidCallback onConfirm;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback onRefund;
  final VoidCallback onMarkRefunded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = rationStatusOf(sub);
    final lines = sub['items'] is List
        ? [
            for (final e in sub['items'] as List)
              Map<String, dynamic>.from(e as Map),
          ]
        : <RowMap>[];
    final refund = rationRefundLabel(sub);
    final refundOpen =
        status == 'rejected' &&
        const {
          'pending',
          'processing',
          'failed',
        }.contains(sub['refund_status']);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${sub['customer_name'] ?? 'Customer'}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                _StatusPill(status),
              ],
            ),
            const SizedBox(height: 6),
            if ('${sub['customer_phone'] ?? ''}'.isNotEmpty)
              _Line(Icons.phone_outlined, '${sub['customer_phone']}'),
            _Line(Icons.location_on_outlined, '${sub['delivery_address']}'),
            _Line(
              Icons.event_outlined,
              'Applied ${rationDate(sub['created_at'])}',
            ),
            if (status == 'active' || status == 'expired') ...[
              const SizedBox(height: 4),
              _Line(
                Icons.date_range_outlined,
                '${rationDate(sub['starts_on'])} → ${rationDate(sub['ends_on'])}'
                '${status == 'active' ? '  ·  ${rationDaysLeft(sub)} days left' : '  ·  ended'}',
                bold: true,
              ),
            ],
            if (asDouble(sub['paid_amount']) > 0)
              _Line(
                Icons.check_circle_outline,
                'Paid ${taka(asDouble(sub['paid_amount']))} with bKash on '
                '${rationDate(sub['paid_at'])}',
                bold: true,
              ),
            const Divider(height: 20),
            for (final l in lines)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${l['name']} · ${rationChoiceLabel(l, asDouble(l['qty']))}',
                      ),
                    ),
                    Text(taka(asDouble(l['line_total']))),
                  ],
                ),
              ),
            const Divider(height: 20),
            if (asDouble(sub['discount_percent']) > 0) ...[
              Row(
                children: [
                  const Text('Subtotal'),
                  const Spacer(),
                  Text(taka(asDouble(sub['subtotal_amount']))),
                ],
              ),
              Row(
                children: [
                  Text(
                    'Subscriber discount (${rationPercentLabel(asDouble(sub['discount_percent']))})',
                  ),
                  const Spacer(),
                  Text('-${taka(asDouble(sub['discount_amount']))}'),
                ],
              ),
            ],
            Row(
              children: [
                const Text('Total'),
                const Spacer(),
                Text(
                  taka(asDouble(sub['total_amount'])),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            Row(
              children: [
                const Text('Paid with bKash'),
                const Spacer(),
                Text(taka(asDouble(sub['paid_amount']))),
              ],
            ),
            if (picks.isNotEmpty) ...[
              const Divider(height: 20),
              const Text(
                'Customer\'s choice for each delivery',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              for (final line in lines.where((l) => l['unit'] == 'BDT'))
                if (picks.any((r) => r['item_key'] == line['key']))
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '${line['name']}: ${_picksText(picks.where((r) => r['item_key'] == line['key']))}',
                    ),
                  ),
            ],
            if ('${sub['rejected_reason'] ?? ''}'.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('Reason: ${sub['rejected_reason']}'),
            ],
            if (refund != null) ...[
              const SizedBox(height: 6),
              Text(refund, style: const TextStyle(fontWeight: FontWeight.w700)),
            ],
            if (status == 'pending_review') ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: busy ? null : onReject,
                      child: const Text('Reject'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: busy ? null : onConfirm,
                      child: const Text('Confirm'),
                    ),
                  ),
                ],
              ),
            ],
            if (status == 'awaiting_payment') ...[
              const SizedBox(height: 10),
              const Text(
                'Confirmed. Waiting for the customer to pay.',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: busy ? null : onReject,
                child: const Text('Reject'),
              ),
            ],
            if (status == 'pending_approval') ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: busy ? null : onReject,
                      child: const Text('Reject'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: busy ? null : onApprove,
                      child: busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Approve & start'),
                    ),
                  ),
                ],
              ),
            ],
            if (refundOpen) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: busy ? null : onRefund,
                      child: const Text('Refund / check'),
                    ),
                  ),
                  if (sub['refund_status'] == 'failed') ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: busy ? null : onMarkRefunded,
                        child: const Text('Mark refunded'),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// "Tomato 500 g, Potato 1 kg" from picks joined with their product.
String _picksText(Iterable<RowMap> rows) => rows
    .map((r) {
      final product = r['products'] is Map
          ? Map<String, dynamic>.from(r['products'] as Map)
          : <String, dynamic>{};
      return '${product['name'] ?? 'Product'} '
          '${rationPickLabel(product, asInt(r['qty']))}';
    })
    .join(', ');

class _Line extends StatelessWidget {
  const _Line(this.icon, this.text, {this.bold = false});

  final IconData icon;
  final String text;
  final bool bold;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: AppColors.textSecondary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontWeight: bold ? FontWeight.w700 : null),
          ),
        ),
      ],
    ),
  );
}

class _StatusPill extends StatelessWidget {
  const _StatusPill(this.status);

  final String status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      'active' => AppColors.primary,
      'pending_approval' => const Color(0xFFB26A00),
      'rejected' => const Color(0xFFC62828),
      _ => AppColors.textSecondary,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        rationStatusLabel(status),
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

// ── Settings: subscriber discount and the product behind each item ─────────────

/// Admin → Ration → settings. The flat subscriber discount applies to every
/// ration. Each subscription keeps the rate it was applied for with, so a new
/// rate takes effect for rations applied for or renewed after the change —
/// i.e. once the running subscriptions end. Ration prices come from the
/// product list; here the Admin chooses which product each item uses.
class RationSettingsScreen extends StatefulWidget {
  const RationSettingsScreen({super.key});

  @override
  State<RationSettingsScreen> createState() => _RationSettingsScreenState();
}

class _RationSettingsScreenState extends State<RationSettingsScreen> {
  List<RowMap> _items = const [];
  List<RowMap> _products = const [];
  List<RowMap> _categories = const [];
  double _discount = 0;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait<dynamic>([
        db
            .from('ration_items')
            .select('*, products(name, price, is_available)')
            .order('sort_order'),
        db.from('products').select('id, name, price').order('name'),
        db.from('ration_settings').select('discount_percent').maybeSingle(),
        db.from('categories').select('id, name, parent_id'),
      ]);
      if (!mounted) return;
      setState(() {
        _items = List<RowMap>.from(results[0] as List);
        _products = List<RowMap>.from(results[1] as List);
        _discount = asDouble((results[2] as RowMap?)?['discount_percent']);
        _categories = List<RowMap>.from(results[3] as List);
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = errorText(e);
        _loading = false;
      });
    }
  }

  Future<void> _editDiscount() async {
    final field = TextEditingController(text: rationNumberText(_discount));
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Subscriber discount'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: field,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Discount on the whole ration',
                suffixText: '%',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Rations that are already running keep their current rate. The '
              'new rate applies to rations applied for or renewed after you '
              'save.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    final rate = double.tryParse(field.text.trim());
    field.dispose();
    if (go != true || !mounted) return;
    if (rate == null || rate < 0 || rate > 100) {
      toast(context, 'Enter a rate from 0 to 100.', error: true);
      return;
    }
    try {
      await db
          .from('ration_settings')
          .update({
            'discount_percent': rate,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', true);
      await _load();
      if (mounted) toast(context, 'Subscriber discount saved.');
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  /// Budget items (vegetables, meat, fish): which category the customer
  /// spends the budget on. Products from it and its sub-categories appear.
  Future<void> _editCategory(RowMap item) async {
    final tree = CategoryTree(_categories);
    final flat = tree.flatten();
    Object? categoryId = item['category_id'];
    if (!_categories.any((c) => c['id'] == categoryId)) categoryId = null;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setInner) => AlertDialog(
          title: Text('${item['name']}: products'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<Object>(
                  initialValue: categoryId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Customers choose from this category',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final (c, depth) in flat)
                      DropdownMenuItem<Object>(
                        value: c['id'],
                        child: Text(
                          '${'    ' * depth}${c['name']}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => setInner(() => categoryId = v),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Tip: if meat and fish are separate categories, give each '
                  'its own so customers can only spend the meat budget on '
                  'meat.',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (go != true || !mounted) return;
    if (categoryId == null) {
      toast(context, 'Choose a category.', error: true);
      return;
    }
    try {
      await db
          .from('ration_items')
          .update({'category_id': categoryId})
          .eq('key', item['key']);
      await _load();
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  Future<void> _editItem(RowMap item) async {
    final unit = '${item['unit']}';
    Object? productId = item['product_id'];
    if (!_products.any((p) => p['id'] == productId)) productId = null;
    final qty = TextEditingController(
      text: rationNumberText(asDouble(item['product_qty'])),
    );
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setInner) => AlertDialog(
          title: Text('${item['name']}: product'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<Object>(
                  initialValue: productId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Product (price comes from it)',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final p in _products)
                      DropdownMenuItem<Object>(
                        value: p['id'],
                        child: Text(
                          '${p['name']} · ${taka(asDouble(p['price']))}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => setInner(() => productId = v),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: qty,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'One product contains',
                    suffixText: unit,
                    helperText: 'e.g. a 5 L oil bottle = 5, a dozen eggs = 12',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    final amount = double.tryParse(qty.text.trim());
    qty.dispose();
    if (go != true || !mounted) return;
    if (productId == null || amount == null || amount <= 0) {
      toast(context, 'Choose a product and how much it contains.', error: true);
      return;
    }
    try {
      await db
          .from('ration_items')
          .update({'product_id': productId, 'product_qty': amount})
          .eq('key', item['key']);
      await _load();
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ration settings')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? ErrorView(message: _error!, onRetry: _load)
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Card(
                  margin: const EdgeInsets.only(bottom: 16),
                  child: ListTile(
                    leading: const Icon(Icons.percent_rounded),
                    title: const Text('Subscriber discount'),
                    subtitle: const Text(
                      'Flat rate on every ration. Running rations keep their '
                      'rate; a new rate applies once they end and are renewed.',
                    ),
                    trailing: Text(
                      rationPercentLabel(_discount),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                      ),
                    ),
                    onTap: _editDiscount,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                  child: Text(
                    'Prices come from the product list. Daily items are '
                    'charged for 30 days, weekly items for 4 weeks.',
                    style: AppText.meta,
                  ),
                ),
                for (final item in _items) _itemTile(item),
              ],
            ),
    );
  }

  String _categoryName(Object? id) {
    final tree = CategoryTree(_categories);
    return _categories.any((c) => c['id'] == id)
        ? tree.pathLabel(id)
        : 'no category set';
  }

  Widget _itemTile(RowMap item) {
    final unit = '${item['unit']}';
    if (unit == 'BDT') {
      return Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          title: Text('${item['name']}'),
          subtitle: Text(
            'Budget in ৳ · ${rationPeriodLabel('${item['period']}')} · '
            '${_categoryName(item['category_id'])}',
            style: _categoryName(item['category_id']) == 'no category set'
                ? const TextStyle(color: Color(0xFFC62828))
                : null,
          ),
          trailing: const Icon(Icons.edit_outlined),
          onTap: () => _editCategory(item),
        ),
      );
    }
    final product = item['products'] is Map
        ? Map<String, dynamic>.from(item['products'] as Map)
        : null;
    final qty = asDouble(item['product_qty']);
    final String subtitle;
    var warn = false;
    if (product == null) {
      subtitle = 'No product linked: hidden from customers';
      warn = true;
    } else if (product['is_available'] == false) {
      subtitle = '${product['name']} is switched off: hidden from customers';
      warn = true;
    } else {
      final per = asDouble(product['price']) / (qty <= 0 ? 1 : qty);
      subtitle =
          '${product['name']} · ${taka(asDouble(product['price']))} → '
          '${taka(double.parse(per.toStringAsFixed(2)))} per $unit';
    }
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text('${item['name']}'),
        subtitle: Text(
          subtitle,
          style: warn ? const TextStyle(color: Color(0xFFC62828)) : null,
        ),
        trailing: const Icon(Icons.edit_outlined),
        onTap: () => _editItem(item),
      ),
    );
  }
}
