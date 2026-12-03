// lib/delivery_dashboard.dart
//
// Home screen for delivery people (profiles.role = 'delivery'): the orders
// that are out for delivery, with the address, phone and cash to collect.
// At the door they enter the customer's delivery code, which marks the order
// delivered for the store and the customer at once. Also lists what they
// delivered in the last 24 hours.

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'common.dart';
import 'ration_deliveries.dart';
import 'delivery_code.dart';
import 'theme/app_theme.dart';
import 'widgets/appearance.dart';

class DeliveryDashboardScreen extends StatefulWidget {
  const DeliveryDashboardScreen({super.key});

  @override
  State<DeliveryDashboardScreen> createState() =>
      _DeliveryDashboardScreenState();
}

class _DeliveryDashboardScreenState extends State<DeliveryDashboardScreen> {
  List<RowMap> _orders = const [];
  bool _loading = true;
  String? _error;
  VoidCallback? _unsubscribe;

  @override
  void initState() {
    super.initState();
    _load();
    _unsubscribe = listenToTables('deliveries', ['orders'], _load);
  }

  @override
  void dispose() {
    _unsubscribe?.call();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      // Row-level security only returns what a delivery person may see.
      final rows = await db
          .from('orders')
          .select(
            'id, invoice_no, status, customer_name, phone, delivery_address, '
            'payment_method, total_amount, paid_amount, out_for_delivery_at, '
            'delivered_at, order_items(quantity)',
          )
          .inFilter('status', ['out_for_delivery', 'delivered'])
          .order('out_for_delivery_at', ascending: true)
          .limit(200);
      if (!mounted) return;
      setState(() {
        _orders = List<RowMap>.from(rows);
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = errorText(e);
      });
    }
  }

  Future<void> _deliver(RowMap o) async {
    if (await showDeliveryCodeDialog(context, o)) await _load();
  }

  Future<void> _call(String phone) async {
    try {
      await launchUrl(Uri(scheme: 'tel', path: phone));
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final toDeliver = _orders
        .where((o) => o['status'] == 'out_for_delivery')
        .toList();
    final delivered = _orders.where((o) => o['status'] == 'delivered').toList()
      ..sort(
        (a, b) => (b['delivered_at'] ?? '').toString().compareTo(
          (a['delivered_at'] ?? '').toString(),
        ),
      );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Deliveries'),
        actions: [
          IconButton(
            tooltip: 'Ration deliveries',
            icon: const Icon(Icons.calendar_month_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const RationDeliveriesScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
          const AppearanceButton(),
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: () => db.auth.signOut(),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? ErrorView(message: _error!, onRetry: _load)
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                children: [
                  Text(
                    'To deliver (${toDeliver.length})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  // Not EmptyState: that is a ListView itself, and a list
                  // inside this list has no height to fill (blank page).
                  if (toDeliver.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      child: Column(
                        children: [
                          Icon(
                            Icons.local_shipping_outlined,
                            size: 56,
                            color: Theme.of(context).colorScheme.outline,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Nothing to deliver right now.\nOrders appear here '
                            'as soon as the store dispatches them.',
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  for (final o in toDeliver) _tile(o, active: true),
                  if (delivered.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Delivered in the last 24 hours (${delivered.length})',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    for (final o in delivered) _tile(o, active: false),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _tile(RowMap o, {required bool active}) {
    final theme = Theme.of(context);
    final collect = amountToCollect(o);
    final phone = (o['phone'] ?? '').toString();
    final qty = (o['order_items'] as List? ?? []).fold<int>(
      0,
      (a, it) => a + asInt((it as Map)['quantity']),
    );
    final deliveredAt = asDate(o['delivered_at']);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  invoiceNumber(o),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(width: 8),
                StatusChip(o['status'].toString(), dense: true),
                const Spacer(),
                Text('$qty item${qty == 1 ? '' : 's'}'),
              ],
            ),
            const SizedBox(height: 8),
            _line(Icons.person_outline, o['customer_name'] ?? 'Customer'),
            _line(Icons.place_outlined, o['delivery_address'] ?? '-'),
            _line(Icons.phone_outlined, phone.isEmpty ? '-' : phone),
            if (active) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: collect > 0
                      ? AppColors.warningBg
                      : AppColors.successBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  collect > 0
                      ? 'Collect ${taka(collect)} cash'
                      : 'Paid online — nothing to collect',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (phone.isNotEmpty)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: kCompactButtonSize,
                      ),
                      onPressed: () => _call(phone),
                      icon: const Icon(Icons.call_outlined),
                      label: const Text('Call'),
                    ),
                  const Spacer(),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: kCompactButtonSize,
                    ),
                    onPressed: () => _deliver(o),
                    icon: const Icon(Icons.pin_outlined),
                    label: const Text('Enter delivery code'),
                  ),
                ],
              ),
            ] else if (deliveredAt != null)
              Text(
                'Delivered ${fmtDateTime(deliveredAt)}',
                style: theme.textTheme.bodySmall,
              ),
          ],
        ),
      ),
    );
  }

  Widget _line(IconData icon, Object text) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18),
        const SizedBox(width: 8),
        Expanded(child: Text(text.toString())),
      ],
    ),
  );
}
