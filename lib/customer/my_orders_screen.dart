// lib/customer/my_orders_screen.dart
//
// My Orders (spec §3.5 → "My orders"): live list of the customer's orders,
// filter chips, status chips, totals and the PDF invoice (from confirmed
// onwards). Tapping an order opens its details (cancel while pending, add
// products until packed).

import 'dart:async';

import 'package:flutter/material.dart';

import '../common.dart';
import '../order_details_page.dart';
import '../theme/app_theme.dart';
import '../widgets/widgets.dart';

enum _OrderFilter { all, active, delivered, cancelled }

extension on _OrderFilter {
  String get label => switch (this) {
    _OrderFilter.all => 'All',
    _OrderFilter.active => 'Active',
    _OrderFilter.delivered => 'Delivered',
    _OrderFilter.cancelled => 'Cancelled',
  };

  bool matches(String status) => switch (this) {
    _OrderFilter.all => true,
    _OrderFilter.active => status != 'delivered' && status != 'cancelled',
    _OrderFilter.delivered => status == 'delivered',
    _OrderFilter.cancelled => status == 'cancelled',
  };
}

class MyOrdersScreen extends StatefulWidget {
  const MyOrdersScreen({super.key, required this.onAddItems});

  /// Starts "add products to this order" mode in the shell.
  final void Function(RowMap order) onAddItems;

  @override
  State<MyOrdersScreen> createState() => _MyOrdersScreenState();
}

class _MyOrdersScreenState extends State<MyOrdersScreen> {
  List<RowMap> _orders = const [];
  bool _loading = true;
  String? _error;
  _OrderFilter _filter = _OrderFilter.all;
  VoidCallback? _unsubscribe;

  /// Refreshes when the next pending order reaches its 2-minute mark.
  Timer? _autoConfirmTimer;

  @override
  void initState() {
    super.initState();
    _load();
    final uid = db.auth.currentUser?.id;
    if (uid != null) {
      _unsubscribe = listenToTables(
        'my-orders',
        ['orders'],
        _load,
        filterColumn: 'customer_id',
        filterValue: uid,
      );
    }
  }

  @override
  void dispose() {
    _unsubscribe?.call();
    _autoConfirmTimer?.cancel();
    super.dispose();
  }

  void _scheduleAutoConfirmRefresh() {
    _autoConfirmTimer?.cancel();
    final deadlines = _orders.map(autoConfirmAt).whereType<DateTime>().toList()
      ..sort();
    if (deadlines.isEmpty) return;
    final wait = deadlines.first.difference(DateTime.now());
    _autoConfirmTimer = Timer(
      (wait.isNegative ? Duration.zero : wait) + const Duration(seconds: 2),
      _load,
    );
  }

  Future<void> _load() async {
    final uid = db.auth.currentUser?.id;
    if (uid == null) return;
    await runAutoConfirm();
    try {
      final rows = await db
          .from('orders')
          .select('*, order_items(quantity)')
          .eq('customer_id', uid)
          .order('created_at', ascending: false);
      if (!mounted) return;
      setState(() {
        _orders = List<RowMap>.from(rows);
        _loading = false;
        _error = null;
      });
      _scheduleAutoConfirmRefresh();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = errorText(e);
      });
    }
  }

  Future<void> _open(RowMap o) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => OrderDetailsPage(
          orderId: o['id'] as Object,
          viewerRole: 'customer',
          onAddItems: widget.onAddItems,
        ),
      ),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final visible = _orders
        .where((o) => _filter.matches(o['status'].toString()))
        .toList();

    final Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null) {
      body = ErrorView(message: _error!, onRetry: _load);
    } else {
      body = RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screen,
            4,
            AppSpacing.screen,
            32,
          ),
          children: [
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _OrderFilter.values.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final f = _OrderFilter.values[i];
                  final n = _orders
                      .where((o) => f.matches(o['status'].toString()))
                      .length;
                  return AppChoiceChip(
                    label: '${f.label} ($n)',
                    selected: _filter == f,
                    onTap: () => setState(() => _filter = f),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            if (visible.isEmpty)
              _empty()
            else
              for (final o in visible) ...[
                _OrderCard(order: o, onTap: () => _open(o)),
                const SizedBox(height: AppSpacing.grid),
              ],
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, AppSpacing.screen, 12),
              child: Row(
                children: [
                  RoundIconButton(
                    icon: Icons.chevron_left_rounded,
                    tooltip: 'Back',
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('My Orders', style: AppText.screenTitle),
                        Text(
                          '${_orders.length} order${_orders.length == 1 ? '' : 's'}',
                          style: AppText.meta,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }

  Widget _empty() => Padding(
    padding: const EdgeInsets.only(top: 48),
    child: Column(
      children: [
        Container(
          width: 80,
          height: 80,
          decoration: BoxDecoration(
            color: AppColors.mintLight,
            borderRadius: BorderRadius.circular(28),
          ),
          child: const Icon(
            Icons.receipt_long_outlined,
            size: 34,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          _orders.isEmpty ? 'No orders yet' : 'Nothing here',
          style: AppText.screenTitle,
        ),
        const SizedBox(height: 8),
        Text(
          _orders.isEmpty
              ? 'Fill your basket and check out — your orders will appear here.'
              : 'No ${_filter.label.toLowerCase()} orders.',
          textAlign: TextAlign.center,
          style: AppText.body.copyWith(
            fontSize: 14,
            color: AppColors.iconToggle,
          ),
        ),
      ],
    ),
  );
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.order, required this.onTap});

  final RowMap order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final status = o['status'].toString();
    final created = asDate(o['created_at']);
    final qty = (o['order_items'] as List? ?? []).fold<int>(
      0,
      (a, it) => a + asInt((it as Map)['quantity']),
    );
    final radius = BorderRadius.circular(AppRadius.card);

    String? hint;
    final confirmAt = autoConfirmAt(o);
    if (customerCanCancelOrder(o) && confirmAt != null) {
      hint =
          'Confirms automatically at ${fmtTime(confirmAt)} — you can cancel '
          'or add products until then';
    } else if (status == 'pending') {
      hint = 'Being confirmed — you can still add products';
    } else if (customerCanAddItems(status)) {
      hint = 'Confirmed — you can add products until it is packed';
    } else if (status == 'out_for_delivery') {
      hint = 'On the way — open the order to see your delivery code';
    }
    if (amountDue(o) > 0 && status != 'cancelled' && status != 'delivered') {
      hint = '${taka(amountDue(o))} to pay — open the order and tap Pay now';
    }
    if (refundLabel(o) case final refund?) hint = refund;

    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: const BorderSide(color: AppColors.cardBorder),
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      invoiceNumber(o),
                      style: AppText.body.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  StatusChip(status, dense: true),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                [
                  if (created != null) fmtDateTime(created),
                  '$qty item${qty == 1 ? '' : 's'}',
                  paymentSummary(o),
                ].join(' • '),
                style: AppText.meta,
              ),
              if (hint != null) ...[
                const SizedBox(height: 8),
                Text(
                  hint,
                  style: AppText.meta.copyWith(color: AppColors.brandGreen),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Total', style: AppText.meta),
                        Text(
                          taka(asDouble(o['total_amount'])),
                          style: AppText.price,
                        ),
                      ],
                    ),
                  ),
                  if (status != 'cancelled' || invoiceAvailableFor(o)) ...[
                    InvoiceButton(
                      orderId: o['id'] as Object,
                      compact: true,
                      enabled: invoiceAvailableFor(o),
                      disabledTooltip: confirmAt == null
                          ? 'Available once the order is confirmed'
                          : 'Available from ${fmtTime(confirmAt)}, when the '
                                'order is confirmed',
                    ),
                    const SizedBox(width: 8),
                  ],
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.iconGrey,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
