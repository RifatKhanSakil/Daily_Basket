// lib/ration_deliveries.dart
//
// Daily Basket Monthly — the delivery list for one day, for the Admin, the
// Inventory Manager and delivery people. It shows who gets what (daily items
// every day, weekly items on the ration's weekday, monthly items on the first
// day), a packing summary, and who skipped. "Mark delivered" records the
// delivery and takes the delivered products out of stock.

import 'package:flutter/material.dart';

import 'common.dart';
import 'ration.dart';
import 'theme/app_theme.dart';

class RationDeliveriesScreen extends StatefulWidget {
  const RationDeliveriesScreen({super.key});

  @override
  State<RationDeliveriesScreen> createState() => _RationDeliveriesScreenState();
}

class _RationDeliveriesScreenState extends State<RationDeliveriesScreen> {
  late DateTime _date = _today();
  List<RowMap> _rows = const [];
  bool _loading = true;
  String? _error;
  final Set<String> _busy = {};

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await db.rpc(
        'ration_deliveries_for',
        params: {'p_date': rationIsoDate(_date)},
      );
      if (!mounted) return;
      setState(() {
        _rows = res is List
            ? [for (final r in res) Map<String, dynamic>.from(r as Map)]
            : const [];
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

  void _move(int days) {
    setState(() => _date = DateTime(_date.year, _date.month, _date.day + days));
    _load();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2024),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() => _date = picked);
    _load();
  }

  Future<void> _markDelivered(RowMap row) async {
    final id = '${row['ration_id']}';
    if (_busy.contains(id)) return;
    setState(() => _busy.add(id));
    try {
      await db.rpc(
        'mark_ration_delivered',
        params: {'p_ration_id': id, 'p_date': rationIsoDate(_date)},
      );
      await _load();
      if (mounted) toast(context, 'Marked delivered. Stock updated.');
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  bool get _isFuture => _date.isAfter(_today());

  @override
  Widget build(BuildContext context) {
    final active = _rows.where((r) => r['skipped'] != true).toList();
    final delivered = active.where((r) => r['delivered'] == true).length;
    final totals = rationPackingTotals(_rows);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ration deliveries'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Previous day',
                  icon: const Icon(Icons.chevron_left_rounded),
                  onPressed: () => _move(-1),
                ),
                Expanded(
                  child: TextButton(
                    onPressed: _pickDate,
                    child: Text(
                      _date == _today()
                          ? 'Today · ${rationDate(rationIsoDate(_date))}'
                          : rationDate(rationIsoDate(_date)),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Next day',
                  icon: const Icon(Icons.chevron_right_rounded),
                  onPressed: () => _move(1),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? ErrorView(message: _error!, onRetry: _load)
                : RefreshIndicator(
                    onRefresh: _load,
                    child: _rows.isEmpty
                        ? ListView(
                            children: [
                              const SizedBox(height: 80),
                              Center(
                                child: Text(
                                  'No ration deliveries on this day.',
                                  style: AppText.body.copyWith(
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          )
                        : ListView(
                            padding: const EdgeInsets.all(12),
                            children: [
                              _SummaryCard(
                                customers: active.length,
                                delivered: delivered,
                                skipped: _rows.length - active.length,
                                totals: totals,
                              ),
                              const SizedBox(height: 10),
                              for (final row in _rows) ...[
                                _DeliveryCard(
                                  row: row,
                                  busy: _busy.contains('${row['ration_id']}'),
                                  canMark: !_isFuture,
                                  onDelivered: () => _markDelivered(row),
                                ),
                                const SizedBox(height: 10),
                              ],
                            ],
                          ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.customers,
    required this.delivered,
    required this.skipped,
    required this.totals,
  });

  final int customers;
  final int delivered;
  final int skipped;
  final List<(String, String)> totals;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$delivered of $customers delivered'
              '${skipped > 0 ? ' · $skipped skipped' : ''}',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            if (totals.isNotEmpty) ...[
              const SizedBox(height: 10),
              const Text(
                'Packing summary',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final (name, amount) in totals)
                    Chip(
                      label: Text('$name  $amount'),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DeliveryCard extends StatelessWidget {
  const _DeliveryCard({
    required this.row,
    required this.busy,
    required this.canMark,
    required this.onDelivered,
  });

  final RowMap row;
  final bool busy;
  final bool canMark;
  final VoidCallback onDelivered;

  @override
  Widget build(BuildContext context) {
    final skipped = row['skipped'] == true;
    final delivered = row['delivered'] == true;
    final lines = [
      for (final l in (row['lines'] as List? ?? const []))
        Map<String, dynamic>.from(l as Map),
    ];
    return Card(
      margin: EdgeInsets.zero,
      color: skipped ? AppColors.productImageBg : null,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${row['customer_name'] ?? 'Customer'}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                ),
                if (delivered)
                  const Chip(
                    avatar: Icon(Icons.check_circle, color: AppColors.primary),
                    label: Text('Delivered'),
                    visualDensity: VisualDensity.compact,
                  )
                else if (skipped)
                  const Chip(
                    label: Text('Skipped'),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const SizedBox(height: 4),
            if ('${row['customer_phone'] ?? ''}'.isNotEmpty)
              Row(
                children: [
                  const Icon(Icons.phone_outlined, size: 16),
                  const SizedBox(width: 6),
                  SelectableText('${row['customer_phone']}'),
                ],
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.location_on_outlined, size: 16),
                const SizedBox(width: 6),
                Expanded(child: Text('${row['address']}')),
              ],
            ),
            if (skipped)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('The customer skipped this day.'),
              )
            else ...[
              const Divider(height: 20),
              for (final l in lines)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    rationDueLineText(l),
                    style: l['kind'] == 'pick_missing'
                        ? const TextStyle(color: Color(0xFFB26A00))
                        : null,
                  ),
                ),
              if (!delivered) ...[
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: busy || !canMark ? null : onDelivered,
                  icon: busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check_rounded),
                  label: Text(canMark ? 'Mark delivered' : 'Not due yet'),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
