// lib/order_details_page.dart
//
// Order details shared by all roles.
//  - Customer: cancel within 2 minutes while pending (it is then confirmed
//    automatically); add products until packed; invoice once confirmed;
//    pay online (bKash / card / bank) what is still due.
//    While the order is out for delivery: the delivery code to tell the
//    delivery person (lib/delivery_code.dart).
//  - Inventory manager / admin: advance the lifecycle (confirm → pack →
//    dispatch), deliver with the customer's code, cancel pending/confirmed
//    orders, download invoice.

import 'dart:async';

import 'package:flutter/material.dart';

import 'common.dart';
import 'delivery_code.dart';
import 'invoice_pdf.dart';
import 'payments.dart';

/// Set by the customer app frame: starts "add products to this order" mode.
/// Used when an order page was opened without its own [onAddItems] (e.g.
/// straight after checkout or after adding products).
void Function(RowMap order)? customerAddItemsHandler;

class OrderDetailsPage extends StatefulWidget {
  const OrderDetailsPage({
    super.key,
    required this.orderId,
    required this.viewerRole,
    this.onAddItems,
  });

  final Object orderId;

  /// 'customer', 'inventory_manager' or 'admin'.
  final String viewerRole;

  /// Customer only: called when the user wants to add products to this order.
  final void Function(RowMap order)? onAddItems;

  @override
  State<OrderDetailsPage> createState() => _OrderDetailsPageState();
}

class _OrderDetailsPageState extends State<OrderDetailsPage> {
  RowMap? _order;
  List<RowMap> _items = const [];
  bool _loading = true;
  bool _busy = false;
  String? _error;
  VoidCallback? _unsubscribe;

  /// Refreshes when a pending order reaches its 2-minute auto-confirm mark.
  Timer? _autoConfirmTimer;

  bool get _isStaff => widget.viewerRole != 'customer';

  @override
  void initState() {
    super.initState();
    _load();
    _unsubscribe = listenToTables(
      'order-${widget.orderId}',
      ['orders'],
      _load,
      filterColumn: 'id',
      filterValue: widget.orderId,
    );
  }

  @override
  void dispose() {
    _unsubscribe?.call();
    _autoConfirmTimer?.cancel();
    super.dispose();
  }

  void _scheduleAutoConfirmRefresh(RowMap order) {
    _autoConfirmTimer?.cancel();
    final at = autoConfirmAt(order);
    if (at == null) return;
    final wait = at.difference(DateTime.now());
    _autoConfirmTimer = Timer(
      (wait.isNegative ? Duration.zero : wait) + const Duration(seconds: 2),
      _load,
    );
  }

  Future<void> _load() async {
    await runAutoConfirm();
    try {
      final o = await db
          .from('orders')
          .select('*, order_items(*)')
          .eq('id', widget.orderId)
          .single();
      final items = List<RowMap>.from(o['order_items'] as List? ?? [])
        ..sort(
          (a, b) => (a['created_at'] ?? '').toString().compareTo(
            (b['created_at'] ?? '').toString(),
          ),
        );
      if (!mounted) return;
      setState(() {
        _order = o;
        _items = items;
        _loading = false;
        _error = null;
      });
      _scheduleAutoConfirmRefresh(o);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = errorText(e);
      });
    }
  }

  Future<void> _run(Future<void> Function() action, String success) async {
    setState(() => _busy = true);
    try {
      await action();
      await _load();
      if (mounted) toast(context, success);
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    final ok = await confirmDialog(
      context,
      title: 'Cancel this order?',
      message:
          'The order will be cancelled and all of its items returned to stock. '
          'This cannot be undone.',
      action: 'Cancel order',
      destructive: true,
    );
    if (!ok) return;
    await _run(
      () => db.rpc('cancel_order', params: {'p_order_id': widget.orderId}),
      'Order cancelled — items returned to stock',
    );
    await _refundIfPaid();
  }

  /// A cancelled order that was paid online gets its money back.
  Future<void> _refundIfPaid() async {
    final o = _order;
    if (!mounted || o == null || refundStatusOf(o) == null) return;
    setState(() => _busy = true);
    await requestRefund(context, widget.orderId, isStaff: _isStaff);
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _checkRefund() async {
    setState(() => _busy = true);
    await requestRefund(context, widget.orderId, isStaff: true);
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _markRefunded() async {
    final o = _order;
    if (o == null) return;
    final ok = await confirmDialog(
      context,
      title: 'Mark as refunded?',
      message:
          'Only do this after refunding ${taka(asDouble(o['paid_amount']))} '
          'to the customer from the SSLCommerz merchant panel (Refunds). The '
          'customer will see the order as refunded.',
      action: 'Mark refunded',
    );
    if (!ok) return;
    await _run(
      () =>
          db.rpc('mark_order_refunded', params: {'p_order_id': widget.orderId}),
      'Refund recorded',
    );
  }

  Future<void> _advance(String next) async {
    if (next == 'delivered') {
      // Only the customer's delivery code can mark an order delivered.
      final o = _order;
      if (o != null && await showDeliveryCodeDialog(context, o)) await _load();
      return;
    }
    final msg = switch (next) {
      'out_for_delivery' =>
        'A delivery code is sent to the customer\'s app. The order is marked '
            'delivered when the delivery person enters it at the door.',
      'confirmed' =>
        'Once confirmed, the customer can no longer cancel. They can still '
            'add products until you mark it as packed.',
      'packed' => 'Once packed, the customer can no longer add any products.',
      _ => 'Move this order to "${statusLabel(next)}"?',
    };
    final ok = await confirmDialog(
      context,
      title: staffActionLabel(next),
      message: msg,
      action: staffActionLabel(next),
    );
    if (!ok) return;
    await _run(
      () => db.from('orders').update({'status': next}).eq('id', widget.orderId),
      'Order ${statusLabel(next).toLowerCase()}',
    );
  }

  Future<void> _invoice() async {
    setState(() => _busy = true);
    await downloadInvoice(context, widget.orderId);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final o = _order;
    return Scaffold(
      appBar: AppBar(
        title: Text(o == null ? 'Order' : invoiceNumber(o)),
        actions: [
          if (o != null && invoiceAvailableFor(o))
            IconButton(
              tooltip: 'Download invoice (PDF)',
              icon: const Icon(Icons.picture_as_pdf_outlined),
              onPressed: _busy ? null : _invoice,
            ),
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _busy ? null : _load,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? ErrorView(message: _error!, onRetry: _load)
          : RefreshIndicator(onRefresh: _load, child: _body(o!)),
      bottomNavigationBar: (o == null) ? null : _actionsBar(o),
    );
  }

  Widget _body(RowMap o) {
    final theme = Theme.of(context);
    final status = o['status'].toString();
    final created = asDate(o['created_at']);
    final b = PriceBreakdown.fromOrder(o);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Row(
          children: [
            StatusChip(status),
            const Spacer(),
            if (created != null)
              Text(fmtDateTime(created), style: theme.textTheme.bodySmall),
          ],
        ),
        const SizedBox(height: 12),
        if (status == 'cancelled') ...[
          _CancelledBanner(order: o, isStaff: _isStaff),
          const SizedBox(height: 12),
        ] else ...[
          _Timeline(order: o),
          const SizedBox(height: 12),
        ],
        if (!_isStaff && status == 'out_for_delivery') ...[
          DeliveryCodeCard(orderId: widget.orderId),
          const SizedBox(height: 8),
        ],
        _hintCard(status),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Delivery details', style: theme.textTheme.titleSmall),
                const SizedBox(height: 8),
                _info(Icons.person_outline, o['customer_name'] ?? '-'),
                _info(Icons.phone_outlined, o['phone'] ?? '-'),
                _info(Icons.place_outlined, o['delivery_address'] ?? '-'),
                _info(
                  paymentIcon(o['payment_method']?.toString() ?? 'cod'),
                  paymentSummary(o),
                ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Items (${_items.length})',
                  style: theme.textTheme.titleSmall,
                ),
                for (final it in _items) _itemTile(it),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: BillSummary(b),
          ),
        ),
      ],
    );
  }

  Widget _info(IconData icon, Object text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: Theme.of(context).colorScheme.outline),
        const SizedBox(width: 8),
        Expanded(child: Text(text.toString())),
      ],
    ),
  );

  Widget _itemTile(RowMap it) {
    final disc = asDouble(it['discount_percent']);
    final unit = asDouble(it['unit_price']);
    final dUnit = asDouble(it['discounted_unit_price']);
    final added = it['added_after_confirmation'] == true;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text((it['product_name'] ?? 'Product').toString()),
      subtitle: Wrap(
        spacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('${asInt(it['quantity'])} × ${bdt(dUnit)}'),
          if (disc > 0)
            Text(
              bdt(unit),
              style: const TextStyle(decoration: TextDecoration.lineThrough),
            ),
          if (disc > 0)
            Text(
              '-${pct(disc)}%',
              style: TextStyle(color: Colors.green.shade700),
            ),
          if (added)
            Text(
              '• added after confirmation',
              style: TextStyle(color: Theme.of(context).colorScheme.primary),
            ),
        ],
      ),
      trailing: Text(
        bdt(asDouble(it['line_total'])),
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _hintCard(String status) {
    String? text;
    final o = _order;
    final paidOnline = o == null ? 0.0 : asDouble(o['paid_amount']);
    if (status == 'cancelled' && paidOnline > 0) {
      text = _isStaff
          ? 'Cancelled after the customer paid ${taka(paidOnline)} online — '
                'refund it to the customer.'
          : 'This order was cancelled. The ${taka(paidOnline)} you paid '
                'online will be refunded.';
    } else if (!_isStaff) {
      text = switch (status) {
        'pending' => switch (_order == null ? null : autoConfirmAt(_order!)) {
          final at? when customerCanCancelOrder(_order!) =>
            'Waiting for the store to confirm. It will be confirmed '
                'automatically at ${fmtTime(at)} — until then you can cancel '
                'this order or add more products.',
          _ =>
            'Being confirmed now. You can no longer cancel, but you can still '
                'add products until it is packed.',
        },
        'confirmed' =>
          'Confirmed by the store — it can no longer be cancelled. You can '
              'still add products until it is packed. Your invoice is ready.',
        'packed' =>
          'Packed and ready for dispatch. No more products can be added.',
        'out_for_delivery' =>
          'Your order is on the way! Check your items, then tell the delivery '
              'person the code above.',
        'delivered' => 'Delivered. Thank you for shopping with Daily Basket!',
        'cancelled' =>
          'This order was cancelled and its items returned to stock.',
        _ => null,
      };
    } else {
      text = switch (status) {
        'pending' => switch (_order == null ? null : autoConfirmAt(_order!)) {
          final at? =>
            'Review and confirm this order. If not confirmed, it is confirmed '
                'automatically at ${fmtTime(at)}.',
          _ => 'Review the order and confirm it to lock cancellation.',
        },
        'confirmed' =>
          'Customer may still add products. Mark as packed when packing is done.',
        _ => null,
      };
    }
    final due = o == null ? 0.0 : amountDue(o);
    if (due > 0 && status != 'cancelled' && status != 'delivered') {
      final payNote = _isStaff
          ? 'The customer still has to pay ${taka(due)} online.'
          : '${taka(due)} is still to be paid — tap Pay now (any time '
                'before delivery).';
      text = text == null ? payNote : '$text\n\n$payNote';
    }
    if (text == null) return const SizedBox.shrink();
    final c = statusColor(status);
    return Card(
      color: c.withValues(alpha: 0.08),
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(Icons.info_outline, color: c),
            const SizedBox(width: 10),
            Expanded(child: Text(text)),
          ],
        ),
      ),
    );
  }

  Widget? _actionsBar(RowMap o) {
    final status = o['status'].toString();
    final buttons = <Widget>[];

    if (_isStaff) {
      if (staffCanCancel(status)) {
        buttons.add(
          OutlinedButton.icon(
            onPressed: _busy ? null : _staffCancel,
            icon: const Icon(Icons.cancel_outlined),
            label: const Text('Cancel'),
          ),
        );
      }
      final next = nextStaffStatus(status);
      if (next != null) {
        buttons.add(
          FilledButton.icon(
            onPressed: _busy ? null : () => _advance(next),
            icon: Icon(statusIcon(next)),
            label: Text(staffActionLabel(next)),
          ),
        );
      }
    } else {
      if (amountDue(o) > 0 && status != 'cancelled' && status != 'delivered') {
        buttons.add(
          FilledButton.icon(
            onPressed: _busy ? null : _pay,
            icon: const Icon(Icons.lock_outline_rounded),
            label: Text(
              asDouble(o['paid_amount']) > 0 ? 'Pay rest' : 'Pay now',
            ),
          ),
        );
      }
      if (customerCanCancelOrder(o)) {
        buttons.add(
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: _busy ? null : _cancel,
            icon: const Icon(Icons.cancel_outlined),
            label: const Text('Cancel order'),
          ),
        );
      }
      final onAddItems = widget.onAddItems ?? customerAddItemsHandler;
      if (customerCanAddItems(status) && onAddItems != null) {
        buttons.add(
          FilledButton.tonalIcon(
            onPressed: _busy ? null : () => onAddItems(o),
            icon: const Icon(Icons.add_shopping_cart),
            label: const Text('Add products'),
          ),
        );
      }
    }
    final refund = refundStatusOf(o);
    if (_isStaff && refund != null && refund != 'refunded') {
      buttons.add(
        FilledButton.tonalIcon(
          onPressed: _busy ? null : _checkRefund,
          icon: const Icon(Icons.currency_exchange),
          label: Text(refund == 'failed' ? 'Retry refund' : 'Check refund'),
        ),
      );
      buttons.add(
        OutlinedButton.icon(
          onPressed: _busy ? null : _markRefunded,
          icon: const Icon(Icons.done_all),
          label: const Text('Mark refunded'),
        ),
      );
    }
    if (invoiceAvailableFor(o)) {
      buttons.add(
        FilledButton.icon(
          onPressed: _busy ? null : _invoice,
          icon: const Icon(Icons.download),
          label: const Text('Invoice'),
        ),
      );
    }
    if (buttons.isEmpty) return null;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        // At most two buttons per row, so labels never break mid-word.
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var r = 0; r < buttons.length; r += 2) ...[
              if (r > 0) const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: buttons[r]),
                  if (r + 1 < buttons.length) ...[
                    const SizedBox(width: 8),
                    Expanded(child: buttons[r + 1]),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _pay() async {
    setState(() => _busy = true);
    final outcome = await payOnline(context, widget.orderId);
    await _load();
    if (!mounted) return;
    setState(() => _busy = false);
    switch (outcome) {
      case PaymentOutcome.paid:
        toast(context, 'Payment received — your order is confirmed!');
      case PaymentOutcome.failed:
        toast(context, 'The payment did not go through.', error: true);
      case PaymentOutcome.cancelled:
        toast(context, 'Payment cancelled — you can pay later.');
      case null:
        break; // the reason was already shown
    }
  }

  Future<void> _staffCancel() async {
    final ok = await confirmDialog(
      context,
      title: 'Cancel this order?',
      message: [
        'All items will be returned to stock.',
        if (_order != null && asDouble(_order!['paid_amount']) > 0)
          'The ${taka(asDouble(_order!['paid_amount']))} paid online will be '
              'refunded to the customer.',
      ].join(' '),
      action: 'Cancel order',
      destructive: true,
    );
    if (!ok) return;
    await _run(
      () => db
          .from('orders')
          .update({'status': 'cancelled'})
          .eq('id', widget.orderId),
      'Order cancelled — items returned to stock',
    );
    await _refundIfPaid();
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.order});

  final RowMap order;

  @override
  Widget build(BuildContext context) {
    final status = order['status'].toString();
    if (status == 'cancelled') {
      final at = asDate(order['cancelled_at']);
      return Card(
        color: statusColor('cancelled').withValues(alpha: 0.08),
        elevation: 0,
        child: ListTile(
          leading: Icon(Icons.cancel, color: statusColor('cancelled')),
          title: const Text('Order cancelled'),
          subtitle: at == null ? null : Text(fmtDateTime(at)),
        ),
      );
    }
    final reached = kLifecycleSteps.indexOf(status);
    final stamps = {
      'pending': order['created_at'],
      'confirmed': order['confirmed_at'],
      'packed': order['packed_at'],
      'out_for_delivery': order['out_for_delivery_at'],
      'delivered': order['delivered_at'],
    };
    final scheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < kLifecycleSteps.length; i++) ...[
            if (i > 0)
              Container(
                width: 22,
                height: 2,
                color: i <= reached ? scheme.primary : scheme.outlineVariant,
              ),
            _step(context, kLifecycleSteps[i], i <= reached, stamps),
          ],
        ],
      ),
    );
  }

  Widget _step(
    BuildContext context,
    String s,
    bool done,
    Map<String, Object?> stamps,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final at = asDate(stamps[s]);
    return Column(
      children: [
        CircleAvatar(
          radius: 16,
          backgroundColor: done ? scheme.primary : scheme.surfaceContainerHigh,
          child: Icon(
            statusIcon(s),
            size: 16,
            color: done ? scheme.onPrimary : scheme.outline,
          ),
        ),
        const SizedBox(height: 4),
        Text(statusLabel(s), style: Theme.of(context).textTheme.labelSmall),
        Text(
          at == null ? ' ' : '${two(at.hour)}:${two(at.minute)}',
          style: Theme.of(
            context,
          ).textTheme.labelSmall?.copyWith(color: scheme.outline),
        ),
      ],
    );
  }
}

/// Big CANCELLED notice with the refund, instead of the progress timeline.
class _CancelledBanner extends StatelessWidget {
  const _CancelledBanner({required this.order, required this.isStaff});

  final RowMap order;
  final bool isStaff;

  @override
  Widget build(BuildContext context) {
    const red = Color(0xFFC62828);
    final refund = refundStatusOf(order);
    final label = refundLabel(order);
    final refundColor = switch (refund) {
      'refunded' => const Color(0xFF2E7D32),
      'failed' when isStaff => red,
      _ => const Color(0xFFE65100),
    };
    final cancelledAt = asDate(order['cancelled_at']);
    final refundedAt = asDate(order['refunded_at']);
    final note = switch (refund) {
      null => null,
      'refunded' =>
        isStaff
            ? 'The payment has been returned to the customer.'
            : 'The money has been sent back to your '
                  '${paymentLabel(order['payment_method'])} account.',
      'processing' =>
        'SSLCommerz is sending the money back. It can take a few working days.',
      'failed' when isStaff =>
        'SSLCommerz could not refund automatically. Refund it from the '
            'SSLCommerz merchant panel, then tap “Mark refunded”.',
      _ =>
        isStaff
            ? 'Tap “Check refund” to send the money back.'
            : 'The store is sending your money back.',
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
      decoration: BoxDecoration(
        color: red.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: red.withValues(alpha: 0.35), width: 1.5),
      ),
      child: Column(
        children: [
          const Text(
            'CANCELLED',
            style: TextStyle(
              color: red,
              fontSize: 30,
              fontWeight: FontWeight.w900,
              letterSpacing: 3,
            ),
          ),
          if (cancelledAt != null)
            Text(
              fmtDateTime(cancelledAt),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          if (label != null) ...[
            const SizedBox(height: 10),
            Text(
              label.toUpperCase(),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: refundColor,
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: 1,
              ),
            ),
            if (refund == 'refunded' && refundedAt != null)
              Text(
                fmtDateTime(refundedAt),
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
          if (note != null) ...[
            const SizedBox(height: 8),
            Text(note, textAlign: TextAlign.center),
          ],
          if (refund != null && kPaymentsTestMode) ...[
            const SizedBox(height: 6),
            Text(
              'Test mode — this refund is simulated, no real money moves.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}
