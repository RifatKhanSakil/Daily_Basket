// lib/staff_orders_view.dart
//
// Order list for inventory managers and admins: filter by status, search,
// live updates, one-tap lifecycle actions and invoice downloads. Pending
// orders older than 2 minutes are confirmed automatically.

import 'dart:async';

import 'package:flutter/material.dart';

import 'common.dart';
import 'delivery_code.dart';
import 'invoice_pdf.dart';
import 'order_details_page.dart';

class StaffOrdersView extends StatefulWidget {
  const StaffOrdersView({
    super.key,
    required this.role,
    this.initialStatus,
    this.onlyStatuses,
  });

  /// 'inventory_manager' or 'admin'.
  final String role;
  final String? initialStatus;

  /// When set, only orders with these statuses are listed (and only their
  /// filter chips are shown). Used by the admin Overview tiles.
  final Set<String>? onlyStatuses;

  @override
  State<StaffOrdersView> createState() => _StaffOrdersViewState();
}

class _StaffOrdersViewState extends State<StaffOrdersView> {
  List<RowMap> _orders = const [];
  bool _loading = true;
  String? _error;
  String? _status;
  final _search = TextEditingController();
  VoidCallback? _unsubscribe;
  final Set<Object> _busy = {};

  /// Backup for the database schedule: confirm overdue orders while open.
  /// Any change arrives through the realtime listener and reloads the list.
  Timer? _autoConfirmTicker;

  @override
  void initState() {
    super.initState();
    _status = widget.initialStatus;
    _load();
    _unsubscribe = listenToTables('staff-orders', ['orders'], _load);
    _autoConfirmTicker = Timer.periodic(
      const Duration(seconds: 20),
      (_) => runAutoConfirm(),
    );
  }

  @override
  void dispose() {
    _unsubscribe?.call();
    _autoConfirmTicker?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    await runAutoConfirm();
    try {
      final rows = await db
          .from('orders')
          .select(
            'id, invoice_no, status, customer_name, phone, payment_method, paid_amount, '
            'total_amount, created_at, confirmed_at, refund_status, '
            'order_items(quantity)',
          )
          .order('created_at', ascending: false)
          .limit(500);
      if (!mounted) return;
      setState(() {
        final only = widget.onlyStatuses;
        _orders = List<RowMap>.from(
          rows,
        ).where((o) => only == null || only.contains(o['status'])).toList();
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

  List<RowMap> get _visible {
    final q = _search.text.trim().toLowerCase();
    return _orders.where((o) {
      if (_status != null && o['status'] != _status) return false;
      if (q.isEmpty) return true;
      return invoiceNumber(o).toLowerCase().contains(q) ||
          (o['customer_name'] ?? '').toString().toLowerCase().contains(q) ||
          (o['phone'] ?? '').toString().contains(q);
    }).toList();
  }

  int _count(String s) => _orders.where((o) => o['status'] == s).length;

  Future<void> _advance(RowMap o, String next) async {
    final id = o['id'] as Object;
    if (next == 'delivered') {
      // Only the customer's delivery code can mark an order delivered.
      if (await showDeliveryCodeDialog(context, o)) await _load();
      return;
    }
    setState(() => _busy.add(id));
    try {
      await db.from('orders').update({'status': next}).eq('id', id);
      await _load();
      if (mounted) {
        toast(context, '${invoiceNumber(o)} → ${statusLabel(next)}');
      }
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  Future<void> _invoice(RowMap o) async {
    final id = o['id'] as Object;
    setState(() => _busy.add(id));
    await downloadInvoice(context, id);
    if (mounted) setState(() => _busy.remove(id));
  }

  Future<void> _open(RowMap o) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => OrderDetailsPage(
          orderId: o['id'] as Object,
          viewerRole: widget.role,
        ),
      ),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorView(message: _error!, onRetry: _load);
    final items = _visible;
    final only = widget.onlyStatuses;
    final chipStatuses = kOrderStatuses
        .where((s) => only == null || only.contains(s))
        .toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              isDense: true,
              hintText: 'Search invoice no., customer or phone',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
          ),
        ),
        if (chipStatuses.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                ChoiceChip(
                  label: Text('All (${_orders.length})'),
                  selected: _status == null,
                  onSelected: (_) => setState(() => _status = null),
                ),
                for (final s in chipStatuses)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ChoiceChip(
                      avatar: Icon(statusIcon(s), size: 16),
                      label: Text('${statusLabel(s)} (${_count(s)})'),
                      selected: _status == s,
                      onSelected: (_) => setState(() => _status = s),
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: items.isEmpty
                ? const EmptyState(
                    icon: Icons.receipt_long_outlined,
                    message: 'No orders here yet.',
                  )
                : ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 24),
                    itemCount: items.length,
                    itemBuilder: (_, i) => _tile(items[i]),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _tile(RowMap o) {
    final status = o['status'].toString();
    final next = nextStaffStatus(status);
    final busy = _busy.contains(o['id']);
    final created = asDate(o['created_at']);
    final qty = (o['order_items'] as List? ?? []).fold<int>(
      0,
      (a, it) => a + asInt((it as Map)['quantity']),
    );
    return Card(
      child: InkWell(
        onTap: () => _open(o),
        borderRadius: BorderRadius.circular(12),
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
                  StatusChip(status, dense: true),
                  const Spacer(),
                  Text(
                    bdt(asDouble(o['total_amount'])),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${o['customer_name'] ?? 'Customer'} • ${o['phone'] ?? ''} • '
                '$qty item${qty == 1 ? '' : 's'} • ${paymentSummary(o)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (created != null)
                Text(
                  fmtDateTime(created),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.outline,
                  ),
                ),
              if (next != null || invoiceAvailableFor(o)) ...[
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (busy)
                      const Padding(
                        padding: EdgeInsets.only(right: 12),
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    if (invoiceAvailableFor(o))
                      TextButton.icon(
                        onPressed: busy ? null : () => _invoice(o),
                        icon: const Icon(Icons.picture_as_pdf_outlined),
                        label: const Text('Invoice'),
                      ),
                    if (next != null)
                      FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          minimumSize: kCompactButtonSize,
                        ),
                        onPressed: busy ? null : () => _advance(o, next),
                        icon: Icon(statusIcon(next), size: 18),
                        label: Text(staffActionLabel(next)),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
