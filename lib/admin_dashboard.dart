// lib/admin_dashboard.dart
//
// Admin dashboard for Daily Basket.
//  - Overview:  total orders, total sales revenue, sales returns (cancelled
//               orders), net sales, weekly revenue chart and
//               week-over-week increase / decrease.
//  - Orders:    every order with its revenue; full details + PDF invoice.
//  - Discounts: per-product percentage discounts and occasional flat
//               percentage discounts (applied automatically while active).

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'common.dart';
import 'inventory_manager_dashboard.dart';
import 'occasion_art.dart';
import 'staff_orders_view.dart';

/// Statuses that count towards revenue (order accepted by the store).
const _revenueStatuses = {
  'confirmed',
  'packed',
  'out_for_delivery',
  'delivered',
};

/// Sales figures for the Overview tiles.
///
/// Sales returns are the amounts of cancelled orders. Total sales revenue
/// counts accepted and cancelled orders, so
/// net sales = total sales revenue - sales returns.
class SalesSummary {
  const SalesSummary({
    required this.grossSales,
    required this.salesReturns,
    required this.acceptedOrders,
    required this.cancelledOrders,
  });

  factory SalesSummary.fromOrders(Iterable<RowMap> orders) {
    var accepted = 0.0;
    var returns = 0.0;
    var acceptedCount = 0;
    var cancelledCount = 0;
    for (final o in orders) {
      final amount = asDouble(o['total_amount']);
      if (_revenueStatuses.contains(o['status'])) {
        accepted += amount;
        acceptedCount++;
      } else if (o['status'] == 'cancelled') {
        returns += amount;
        cancelledCount++;
      }
    }
    return SalesSummary(
      grossSales: accepted + returns,
      salesReturns: returns,
      acceptedOrders: acceptedCount,
      cancelledOrders: cancelledCount,
    );
  }

  final double grossSales;
  final double salesReturns;
  final int acceptedOrders;
  final int cancelledOrders;

  double get netSales => grossSales - salesReturns;

  /// Average net sales per accepted order.
  double get averageOrder =>
      acceptedOrders == 0 ? 0 : netSales / acceptedOrders;
}

class AdminDashboardScreen extends StatelessWidget {
  const AdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const BrandTitle(subtitle: 'Admin'),
          actions: [
            IconButton(
              tooltip: 'Products & stock',
              icon: const Icon(Icons.inventory_2_outlined),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      const InventoryManagerDashboardScreen(embedded: true),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Sign out',
              icon: const Icon(Icons.logout),
              onPressed: () => db.auth.signOut(),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.insights_outlined), text: 'Overview'),
              Tab(icon: Icon(Icons.receipt_long_outlined), text: 'Orders'),
              Tab(icon: Icon(Icons.local_offer_outlined), text: 'Discounts'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _OverviewTab(),
            StaffOrdersView(role: 'admin'),
            _DiscountsTab(),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Overview
// ─────────────────────────────────────────────────────────────────────────────

class _Week {
  _Week(RowMap r)
    : start = DateTime.parse(r['week_start'].toString()),
      end = DateTime.parse(r['week_end'].toString()),
      orders = asInt(r['order_count']),
      revenue = asDouble(r['revenue']),
      previous = r['previous_revenue'] == null
          ? null
          : asDouble(r['previous_revenue']),
      change = r['change_amount'] == null ? null : asDouble(r['change_amount']),
      changePct = r['change_percent'] == null
          ? null
          : asDouble(r['change_percent']);

  final DateTime start;
  final DateTime end;
  final int orders;
  final double revenue;
  final double? previous;
  final double? change;
  final double? changePct;
}

const _monthAbbr = [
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

String _shortDate(DateTime d) => '${d.day} ${_monthAbbr[d.month - 1]}';

String _compact(double v) {
  if (v >= 100000) return '${(v / 100000).toStringAsFixed(1)}L';
  if (v >= 1000) return '${(v / 1000).toStringAsFixed(v >= 10000 ? 0 : 1)}k';
  return v.toStringAsFixed(0);
}

class _OverviewTab extends StatefulWidget {
  const _OverviewTab();

  @override
  State<_OverviewTab> createState() => _OverviewTabState();
}

class _OverviewTabState extends State<_OverviewTab> {
  List<_Week> _weeks = const [];
  List<RowMap> _orders = const [];
  bool _loading = true;
  String? _error;
  int _weekCount = 8;
  VoidCallback? _unsubscribe;

  @override
  void initState() {
    super.initState();
    _load();
    _unsubscribe = listenToTables('admin-overview', ['orders'], _load);
  }

  @override
  void dispose() {
    _unsubscribe?.call();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait<dynamic>([
        db.rpc(
          'get_weekly_revenue_comparison',
          params: {'p_weeks': _weekCount},
        ),
        db
            .from('orders')
            .select('id, status, total_amount, created_at')
            .order('created_at', ascending: false),
      ]);
      if (!mounted) return;
      setState(() {
        _weeks = (results[0] as List)
            .map((r) => _Week(Map<String, dynamic>.from(r as Map)))
            .toList();
        _orders = List<RowMap>.from(results[1] as List);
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

  Future<void> _openOrders(
    String title,
    String subtitle,
    Set<String> statuses,
  ) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => OrdersByStatusScreen(
          title: title,
          subtitle: subtitle,
          statuses: statuses,
        ),
      ),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorView(message: _error!, onRetry: _load);

    final sales = SalesSummary.fromOrders(_orders);
    int count(String s) => _orders.where((o) => o['status'] == s).length;
    final thisWeek = _weeks.isEmpty ? null : _weeks.last;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          LayoutBuilder(
            builder: (context, c) {
              final cols = c.maxWidth > 700 ? 3 : 2;
              final w = (c.maxWidth - (cols - 1) * 8) / cols;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _StatTile(
                    width: w,
                    icon: Icons.receipt_long,
                    label: 'Total orders placed',
                    value: '${_orders.length}',
                    detail:
                        '${count('pending')} pending • ${count('cancelled')} cancelled',
                  ),
                  _StatTile(
                    width: w,
                    icon: Icons.payments_outlined,
                    label: 'Total sales revenue',
                    value: bdt(sales.grossSales),
                    detail:
                        '${sales.acceptedOrders + sales.cancelledOrders} '
                        'orders incl. cancelled',
                  ),
                  _StatTile(
                    width: w,
                    icon: Icons.assignment_return_outlined,
                    label: 'Sales returns',
                    value: bdt(sales.salesReturns),
                    valueColor: sales.salesReturns > 0
                        ? const Color(0xFFC62828)
                        : null,
                    detail: '${sales.cancelledOrders} cancelled orders',
                    onTap: () => _openOrders(
                      'Sales returns',
                      'Cancelled orders',
                      const {'cancelled'},
                    ),
                  ),
                  _StatTile(
                    width: w,
                    icon: Icons.account_balance_wallet_outlined,
                    label: 'Net sales',
                    value: bdt(sales.netSales),
                    valueColor: const Color(0xFF2E7D32),
                    detail: '${sales.acceptedOrders} accepted orders',
                    onTap: () => _openOrders(
                      'Net sales',
                      'Confirmed, packed, dispatched and delivered orders',
                      _revenueStatuses,
                    ),
                  ),
                  _StatTile(
                    width: w,
                    icon: Icons.shopping_cart_checkout,
                    label: 'Avg. net sales per order',
                    value: bdt(sales.averageOrder),
                    detail: '${count('delivered')} delivered',
                    onTap: () => _openOrders(
                      'Delivered orders',
                      'Orders handed to the customer',
                      const {'delivered'},
                    ),
                  ),
                  _StatTile(
                    width: w,
                    icon: Icons.calendar_view_week,
                    label: 'This week',
                    value: bdt(thisWeek?.revenue ?? 0),
                    detailWidget: thisWeek == null
                        ? null
                        : _DeltaText(week: thisWeek),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Weekly revenue (BDT)',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      SegmentedButton<int>(
                        showSelectedIcon: false,
                        style: const ButtonStyle(
                          visualDensity: VisualDensity.compact,
                        ),
                        segments: const [
                          ButtonSegment(value: 4, label: Text('4w')),
                          ButtonSegment(value: 8, label: Text('8w')),
                          ButtonSegment(value: 12, label: Text('12w')),
                        ],
                        selected: {_weekCount},
                        onSelectionChanged: (s) {
                          setState(() => _weekCount = s.first);
                          _load();
                        },
                      ),
                    ],
                  ),
                  Text(
                    'Confirmed, packed, dispatched and delivered orders, '
                    'by week (Mon–Sun).',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 16),
                  SizedBox(height: 240, child: _RevenueChart(weeks: _weeks)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Week-over-week change',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      columnSpacing: 20,
                      headingRowHeight: 36,
                      dataRowMinHeight: 36,
                      dataRowMaxHeight: 40,
                      columns: const [
                        DataColumn(label: Text('Week')),
                        DataColumn(label: Text('Orders'), numeric: true),
                        DataColumn(label: Text('Revenue'), numeric: true),
                        DataColumn(label: Text('vs. previous'), numeric: true),
                      ],
                      rows: [
                        for (final w in _weeks.reversed)
                          DataRow(
                            cells: [
                              DataCell(
                                Text(
                                  '${_shortDate(w.start)} – ${_shortDate(w.end)}',
                                ),
                              ),
                              DataCell(Text('${w.orders}')),
                              DataCell(Text(bdt(w.revenue))),
                              DataCell(_DeltaText(week: w)),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.width,
    required this.icon,
    required this.label,
    required this.value,
    this.detail,
    this.detailWidget,
    this.valueColor,
    this.onTap,
  });

  final VoidCallback? onTap;
  final double width;
  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;
  final String? detail;
  final Widget? detailWidget;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: width,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 18, color: theme.colorScheme.primary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        label,
                        style: theme.textTheme.labelMedium,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (onTap != null)
                      Icon(
                        Icons.chevron_right,
                        size: 18,
                        color: theme.colorScheme.outline,
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: valueColor,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                detailWidget ??
                    Text(
                      detail ?? '',
                      style: theme.textTheme.bodySmall,
                      overflow: TextOverflow.ellipsis,
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Orders behind an Overview tile (sales returns, net sales, delivered).
class OrdersByStatusScreen extends StatelessWidget {
  const OrdersByStatusScreen({
    super.key,
    required this.title,
    required this.subtitle,
    required this.statuses,
  });

  final String title;
  final String subtitle;
  final Set<String> statuses;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title),
            Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
      body: StaffOrdersView(role: 'admin', onlyStatuses: statuses),
    );
  }
}

/// "▲ 1,200.00 BDT (+12.5%)" — icon + sign + color, never color alone.
class _DeltaText extends StatelessWidget {
  const _DeltaText({required this.week});

  final _Week week;

  @override
  Widget build(BuildContext context) {
    final change = week.change;
    final style = Theme.of(context).textTheme.bodySmall;
    if (change == null) return Text('—', style: style);
    if (change == 0) {
      return Text('No change vs. last week', style: style);
    }
    final up = change > 0;
    final color = up ? const Color(0xFF2E7D32) : const Color(0xFFC62828);
    final pctText = week.changePct == null
        ? 'new'
        : '${up ? '+' : ''}${pct(week.changePct!)}%';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          up ? Icons.arrow_upward : Icons.arrow_downward,
          size: 14,
          color: color,
        ),
        const SizedBox(width: 2),
        Flexible(
          child: Text(
            '${up ? '+' : '-'}${bdt(change.abs())} ($pctText)',
            style: style?.copyWith(color: color, fontWeight: FontWeight.w600),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class _RevenueChart extends StatelessWidget {
  const _RevenueChart({required this.weeks});

  final List<_Week> weeks;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textStyle = Theme.of(
      context,
    ).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant);
    final maxRev = weeks.fold<double>(
      0,
      (a, w) => w.revenue > a ? w.revenue : a,
    );
    final maxY = maxRev <= 0 ? 1000.0 : maxRev * 1.15;
    final interval = maxY / 4;
    final barColor = scheme.primary;

    return BarChart(
      BarChartData(
        maxY: maxY,
        minY: 0,
        alignment: BarChartAlignment.spaceAround,
        borderData: FlBorderData(show: false),
        gridData: FlGridData(
          drawVerticalLine: false,
          horizontalInterval: interval,
          getDrawingHorizontalLine: (_) => FlLine(
            color: scheme.outlineVariant.withValues(alpha: 0.5),
            strokeWidth: 1,
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 40,
              interval: interval,
              getTitlesWidget: (v, meta) => v == meta.max
                  ? const SizedBox.shrink()
                  : Text(_compact(v), style: textStyle),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              getTitlesWidget: (v, meta) {
                final i = v.toInt();
                if (i < 0 || i >= weeks.length) return const SizedBox.shrink();
                // Thin labels when there are many weeks.
                if (weeks.length > 8 && i % 2 == 1 && i != weeks.length - 1) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    i == weeks.length - 1
                        ? 'This wk'
                        : _shortDate(weeks[i].start),
                    style: textStyle,
                  ),
                );
              },
            ),
          ),
        ),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => scheme.inverseSurface,
            tooltipPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 6,
            ),
            getTooltipItem: (group, _, rod, _) {
              final w = weeks[group.x];
              final delta = w.change == null
                  ? ''
                  : '\n${w.change! >= 0 ? '▲ +' : '▼ -'}${bdt(w.change!.abs())} vs prev';
              return BarTooltipItem(
                '${_shortDate(w.start)} – ${_shortDate(w.end)}\n',
                TextStyle(color: scheme.onInverseSurface, fontSize: 11),
                children: [
                  TextSpan(
                    text: bdt(w.revenue),
                    style: TextStyle(
                      color: scheme.onInverseSurface,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  TextSpan(
                    text: '\n${w.orders} orders$delta',
                    style: TextStyle(
                      color: scheme.onInverseSurface,
                      fontSize: 11,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        barGroups: [
          for (var i = 0; i < weeks.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: weeks[i].revenue,
                  width: weeks.length > 8 ? 12 : 18,
                  color: i == weeks.length - 1
                      ? barColor
                      : barColor.withValues(alpha: 0.55),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(4),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Discounts
// ─────────────────────────────────────────────────────────────────────────────

final _pctFormatter = FilteringTextInputFormatter.allow(
  RegExp(r'^\d{0,2}(\.\d{0,2})?'),
);

String? _validatePct(String? v, {bool allowZero = false}) {
  final d = double.tryParse(v?.trim() ?? '');
  if (d == null) return 'Enter a percentage';
  if (d < 0 || d >= 100 || (!allowZero && d == 0)) {
    return allowZero ? 'Between 0 and 99.99' : 'Between 0.01 and 99.99';
  }
  return null;
}

class _DiscountsTab extends StatefulWidget {
  const _DiscountsTab();

  @override
  State<_DiscountsTab> createState() => _DiscountsTabState();
}

class _DiscountsTabState extends State<_DiscountsTab> {
  List<RowMap> _promos = const [];
  List<RowMap> _products = const [];
  double _activeFlat = 0;
  bool _loading = true;
  String? _error;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait<dynamic>([
        db.from('promotions').select().order('created_at', ascending: false),
        db.from('products').select().order('name'),
        fetchActiveFlatDiscount(),
      ]);
      if (!mounted) return;
      setState(() {
        _promos = List<RowMap>.from(results[0] as List);
        _products = List<RowMap>.from(results[1] as List);
        _activeFlat = results[2] as double;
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

  String _promoState(RowMap p) {
    if (p['is_active'] != true) return 'Off';
    final now = DateTime.now();
    final s = asDate(p['starts_at']);
    final e = asDate(p['ends_at']);
    if (s != null && now.isBefore(s)) return 'Scheduled';
    if (e != null && now.isAfter(e)) return 'Expired';
    return 'Live';
  }

  Future<void> _togglePromo(RowMap p, bool v) async {
    try {
      await db.from('promotions').update({'is_active': v}).eq('id', p['id']);
      await _load();
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  Future<void> _deletePromo(RowMap p) async {
    final ok = await confirmDialog(
      context,
      title: 'Delete discount?',
      message:
          '"${p['title']}" will be removed. Existing orders keep their '
          'discount.',
      action: 'Delete',
      destructive: true,
    );
    if (!ok) return;
    try {
      await db.from('promotions').delete().eq('id', p['id']);
      await _load();
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  Future<void> _editPromo([RowMap? p]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _PromoDialog(promo: p),
    );
    if (saved == true) {
      await _load();
      if (mounted) toast(context, p == null ? 'Discount created' : 'Saved');
    }
  }

  Future<void> _editProductDiscount(RowMap prod) async {
    final value = await showDialog<double>(
      context: context,
      builder: (_) => _ProductDiscountDialog(product: prod),
    );
    if (value == null) return;
    try {
      await db
          .from('products')
          .update({'discount_percent': value})
          .eq('id', prod['id']);
      await _load();
      if (mounted) {
        toast(
          context,
          value == 0
              ? 'Discount removed from ${prod['name']}'
              : '${prod['name']}: ${pct(value)}% off',
        );
      }
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorView(message: _error!, onRetry: _load);
    final theme = Theme.of(context);
    final q = _search.text.trim().toLowerCase();
    final prods = _products
        .where((p) => (p['name'] ?? '').toString().toLowerCase().contains(q))
        .toList();

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_promo',
        onPressed: () => _editPromo(),
        icon: const Icon(Icons.celebration_outlined),
        label: const Text('Occasion discount'),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
          children: [
            Text(
              'Occasional flat discount',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              _activeFlat > 0
                  ? 'Now applying ${pct(_activeFlat)}% off every new order '
                        'automatically.'
                  : 'No occasional discount is live. Create one and switch it '
                        'on to apply it to every new order.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            if (_promos.isEmpty)
              const Card(
                child: ListTile(
                  leading: Icon(Icons.celebration_outlined),
                  title: Text('No occasional discounts yet'),
                  subtitle: Text('e.g. "Eid Special – 10% off"'),
                ),
              ),
            for (final p in _promos)
              Card(
                child: ListTile(
                  onTap: () => _editPromo(p),
                  onLongPress: () => _deletePromo(p),
                  leading: CircleAvatar(
                    child: Text(
                      '${pct(asDouble(p['flat_discount_percent']))}%',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  title: Text((p['title'] ?? '').toString()),
                  subtitle: Text(
                    [
                      _promoState(p),
                      if (asDate(p['starts_at']) case final s?)
                        'from ${fmtDate(s)}',
                      if (asDate(p['ends_at']) case final e?)
                        'until ${fmtDate(e)}',
                    ].join(' • '),
                  ),
                  trailing: Switch(
                    value: p['is_active'] == true,
                    onChanged: (v) => _togglePromo(p, v),
                  ),
                ),
              ),
            const SizedBox(height: 20),
            Text('Product discounts', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                isDense: true,
                hintText: 'Search products',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            for (final p in prods)
              Card(
                child: ListTile(
                  onTap: () => _editProductDiscount(p),
                  title: Text((p['name'] ?? '').toString()),
                  subtitle: Text(() {
                    final price = asDouble(p['price']);
                    final d = asDouble(p['discount_percent']);
                    final per = p['unit_type'] == 'weight' ? ' / kg' : '';
                    return d > 0
                        ? '${bdt(price)} → ${bdt(round2(price * (1 - d / 100)))}$per'
                        : '${bdt(price)}$per';
                  }()),
                  trailing: asDouble(p['discount_percent']) > 0
                      ? Chip(
                          label: Text(
                            '-${pct(asDouble(p['discount_percent']))}%',
                          ),
                        )
                      : const Icon(Icons.edit_outlined),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Owns its TextEditingController and disposes it only after the dialog's
/// closing animation has finished (disposing it earlier crashes Flutter with
/// "_dependents.isEmpty is not true").
class _ProductDiscountDialog extends StatefulWidget {
  const _ProductDiscountDialog({required this.product});

  final RowMap product;

  @override
  State<_ProductDiscountDialog> createState() => _ProductDiscountDialogState();
}

class _ProductDiscountDialogState extends State<_ProductDiscountDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _ctrl = TextEditingController(
    text: pct(asDouble(widget.product['discount_percent'])),
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _save() {
    if (_formKey.currentState?.validate() ?? false) {
      Navigator.pop(context, double.parse(_ctrl.text.trim()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final price = asDouble(widget.product['price']);
    final d = double.tryParse(_ctrl.text.trim());
    return AlertDialog(
      title: Text((widget.product['name'] ?? '').toString()),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [_pctFormatter],
          onChanged: (_) => setState(() {}),
          onFieldSubmitted: (_) => _save(),
          decoration: InputDecoration(
            labelText: 'Product discount',
            suffixText: '%',
            helperText: (d != null && d >= 0 && d < 100)
                ? '${bdt(price)} → ${bdt(round2(price * (1 - d / 100)))}'
                : 'Use 0 to remove the discount',
          ),
          validator: (v) => _validatePct(v, allowZero: true),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}

/// The artwork customers will see for an occasion title.
class _OccasionPreview extends StatelessWidget {
  const _OccasionPreview({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final occasion = occasionFor(title);
    final style = OccasionStyle.of(occasion);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: 280,
            height: 110,
            child: OccasionArt(occasion: occasion),
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          width: 280,
          child: Text(
            occasion == Occasion.other
                ? 'Customer pop-up: general offer artwork. Put Eid, Ramadan, '
                      'Pohela Baishakh, Christmas or Black Friday in the name '
                      'for festive artwork.'
                : 'Customer pop-up: ${style.label} artwork',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}

class _PromoDialog extends StatefulWidget {
  const _PromoDialog({this.promo});

  final RowMap? promo;

  @override
  State<_PromoDialog> createState() => _PromoDialogState();
}

class _PromoDialogState extends State<_PromoDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(
    text: (widget.promo?['title'] ?? '').toString(),
  );
  late final _pct = TextEditingController(
    text: widget.promo == null
        ? ''
        : pct(asDouble(widget.promo!['flat_discount_percent'])),
  );
  late bool _active = widget.promo?['is_active'] ?? true;
  late DateTime? _start = asDate(widget.promo?['starts_at']);
  late DateTime? _end = asDate(widget.promo?['ends_at']);
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _pct.dispose();
    super.dispose();
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2, 12, 31),
      initialDateRange: (_start != null && _end != null)
          ? DateTimeRange(start: _start!, end: _end!)
          : null,
    );
    if (r != null) {
      setState(() {
        _start = DateTime(r.start.year, r.start.month, r.start.day);
        _end = DateTime(r.end.year, r.end.month, r.end.day, 23, 59, 59);
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final payload = {
      'title': _title.text.trim(),
      'flat_discount_percent': double.parse(_pct.text.trim()),
      'is_active': _active,
      'starts_at': _start?.toUtc().toIso8601String(),
      'ends_at': _end?.toUtc().toIso8601String(),
    };
    try {
      if (widget.promo == null) {
        await db.from('promotions').insert(payload);
      } else {
        await db
            .from('promotions')
            .update(payload)
            .eq('id', widget.promo!['id']);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.promo == null ? 'New occasional discount' : 'Edit discount',
      ),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _title,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Occasion',
                  hintText: 'e.g. Eid Special',
                ),
                onChanged: (_) => setState(() {}),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final name in const [
                    'Eid Special',
                    'Ramadan Offer',
                    'Pohela Baishakh',
                    'Christmas Sale',
                    'Black Friday',
                  ])
                    ActionChip(
                      label: Text(name),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _title.text = name),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              _OccasionPreview(title: _title.text),
              const SizedBox(height: 12),
              TextFormField(
                controller: _pct,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [_pctFormatter],
                decoration: const InputDecoration(
                  labelText: 'Flat discount on whole order',
                  suffixText: '%',
                ),
                validator: _validatePct,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _pickRange,
                icon: const Icon(Icons.date_range_outlined),
                label: Text(
                  (_start == null || _end == null)
                      ? 'Any date (optional schedule)'
                      : '${fmtDate(_start!)} → ${fmtDate(_end!)}',
                ),
              ),
              if (_start != null)
                TextButton(
                  onPressed: () => setState(() {
                    _start = null;
                    _end = null;
                  }),
                  child: const Text('Clear schedule'),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Active'),
                subtitle: const Text('Applies automatically to new orders'),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
