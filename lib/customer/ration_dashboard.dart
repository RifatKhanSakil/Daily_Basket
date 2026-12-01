// lib/customer/ration_dashboard.dart
//
// The approved ration as the customer lives with it: one card per allotment.
//  * Fixed items (milk, oil, eggs, salt, sugar, onion, garlic): the product
//    they get and how much, with its delivery schedule.
//  * Budget items (vegetables per day, meat / fish per week): the products
//    the customer chose within the budget, a budget bar, and a button to
//    choose or change them (ration_pick_screen.dart).

import 'package:flutter/material.dart';

import '../common.dart';
import '../ration.dart';
import '../theme/app_theme.dart';
import '../widgets/widgets.dart';
import 'ration_pick_screen.dart';
import 'store_controller.dart';

class RationDashboard extends StatefulWidget {
  const RationDashboard({super.key, required this.sub});

  final RowMap sub;

  @override
  State<RationDashboard> createState() => _RationDashboardState();
}

class _RationDashboardState extends State<RationDashboard> {
  /// Item key → its ration_menu row (product / category links).
  Map<String, RowMap> _menu = const {};

  /// Item key → picks of the customer.
  Map<String, List<RowMap>> _picks = const {};

  /// Days the customer skipped that are still ahead (sorted).
  List<DateTime> _skips = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(RationDashboard old) {
    super.didUpdateWidget(old);
    if (old.sub['id'] != widget.sub['id']) _load();
  }

  Future<void> _load() async {
    // Each piece loads on its own, so one that fails (e.g. a table from a
    // newer ration.sql that has not been run yet) cannot blank the others.
    Future<List<RowMap>> rows(Future<dynamic> query) async {
      try {
        return List<RowMap>.from(await query as List);
      } catch (_) {
        return const [];
      }
    }

    final results = await Future.wait([
      rows(db.from('ration_menu').select('key, product_id, category_id')),
      rows(db.from('ration_picks').select().eq('ration_id', widget.sub['id'])),
      rows(
        db
            .from('ration_skips')
            .select('skip_date')
            .eq('ration_id', widget.sub['id'])
            .order('skip_date'),
      ),
    ]);
    final picks = <String, List<RowMap>>{};
    for (final r in results[1]) {
      picks.putIfAbsent('${r['item_key']}', () => []).add(r);
    }
    if (!mounted) return;
    setState(() {
      _menu = {for (final r in results[0]) '${r['key']}': r};
      _picks = picks;
      _skips = [for (final r in results[2]) ?asDate(r['skip_date'])];
      _loading = false;
    });
  }

  List<RowMap> get _lines => widget.sub['items'] is List
      ? [
          for (final e in widget.sub['items'] as List)
            Map<String, dynamic>.from(e as Map),
        ]
      : <RowMap>[];

  Future<void> _choose(RowMap line) async {
    final key = '${line['key']}';
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => RationPickScreen(
          rationId: widget.sub['id'],
          line: line,
          categoryId: _menu[key]?['category_id'],
          initial: {
            for (final r in _picks[key] ?? const <RowMap>[])
              '${r['product_id']}': asInt(r['qty']),
          },
        ),
      ),
    );
    if (saved == true) await _load();
  }

  /// Skips one delivery day; the ration is extended by a day.
  Future<void> _skipDay() async {
    if (_skips.length >= kRationMaxSkips) {
      toast(context, 'You can skip at most $kRationMaxSkips days in a month.');
      return;
    }
    final first = rationEarliestSkip();
    final last = asDate(widget.sub['ends_on']);
    if (last == null || last.isBefore(first)) {
      toast(context, 'There is no day left that you can skip.');
      return;
    }
    final picked = await showDatePicker(
      context: context,
      initialDate: first,
      firstDate: first,
      lastDate: last,
      helpText: 'Skip which day?',
      selectableDayPredicate: (d) => !_skips.any(
        (k) => k.year == d.year && k.month == d.month && k.day == d.day,
      ),
    );
    if (picked == null || !mounted) return;
    await _changeSkip(picked, skip: true);
  }

  Future<void> _changeSkip(DateTime day, {required bool skip}) async {
    try {
      final end = await db.rpc(
        skip ? 'skip_ration_day' : 'unskip_ration_day',
        params: {
          'p_ration_id': widget.sub['id'].toString(),
          'p_date': rationIsoDate(day),
        },
      );
      await store.load(silent: true);
      await _load();
      if (!mounted) return;
      toast(
        context,
        skip
            ? 'Skipped ${rationDate(rationIsoDate(day))}. Your ration now ends on ${rationDate(end)}.'
            : 'Delivery on ${rationDate(rationIsoDate(day))} is back on.',
      );
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Your ration', style: AppText.sectionTitle),
        const SizedBox(height: 10),
        for (final line in _lines) ...[
          if (line['unit'] == 'BDT')
            _BudgetCard(
              line: line,
              startsOn: widget.sub['starts_on'],
              picks: _picks['${line['key']}'] ?? const [],
              onChoose: () => _choose(line),
            )
          else
            _FixedCard(
              line: line,
              startsOn: widget.sub['starts_on'],
              product: store.productById(
                '${_menu['${line['key']}']?['product_id']}',
              ),
            ),
          const SizedBox(height: 10),
        ],
        _SkipCard(
          skips: _skips,
          earliest: rationEarliestSkip(),
          onSkip: _skipDay,
          onUndo: (d) => _changeSkip(d, skip: false),
        ),
      ],
    );
  }
}

/// "Skip a delivery": for days away. Skipped days are added to the end of the
/// ration, so the customer still receives a full month.
class _SkipCard extends StatelessWidget {
  const _SkipCard({
    required this.skips,
    required this.earliest,
    required this.onSkip,
    required this.onUndo,
  });

  final List<DateTime> skips;
  final DateTime earliest;
  final VoidCallback onSkip;
  final ValueChanged<DateTime> onUndo;

  @override
  Widget build(BuildContext context) {
    final upcoming = skips
        .where(
          (d) => !d.isBefore(
            DateTime(earliest.year, earliest.month, earliest.day - 1),
          ),
        )
        .toList();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Skip a delivery',
            style: AppText.body.copyWith(
              fontWeight: FontWeight.w800,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Going away? Skip a day until 8 pm the day before. Skipped days '
            'are added to the end of your ration. You can skip up to '
            '$kRationMaxSkips days.',
            style: AppText.meta,
          ),
          if (upcoming.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final d in upcoming)
                  InputChip(
                    label: Text(rationDate(rationIsoDate(d))),
                    onDeleted: d.isBefore(earliest) ? null : () => onUndo(d),
                    deleteIconColor: AppColors.textSecondary,
                  ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          AppOutlineButton(label: 'Skip a day', onPressed: onSkip, height: 44),
        ],
      ),
    );
  }
}

BoxDecoration _cardDecoration() => BoxDecoration(
  color: AppColors.surface,
  borderRadius: BorderRadius.circular(AppRadius.card),
  border: Border.all(color: AppColors.borderCard),
);

/// A fixed allotment: the product and how much arrives.
class _FixedCard extends StatelessWidget {
  const _FixedCard({
    required this.line,
    required this.startsOn,
    required this.product,
  });

  final RowMap line;
  final Object? startsOn;
  final RowMap? product;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 64,
              height: 64,
              child: NetImage(product?['image_url']?.toString()),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${line['name']}',
                  style: AppText.body.copyWith(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                if (product != null)
                  Text(
                    '${product!['name']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.meta,
                  ),
                const SizedBox(height: 2),
                Text(
                  rationChoiceLabel(line, asDouble(line['qty'])),
                  style: AppText.body.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  rationDeliveryText('${line['period']}', startsOn),
                  style: AppText.meta,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A budget: what the customer chose within it.
class _BudgetCard extends StatelessWidget {
  const _BudgetCard({
    required this.line,
    required this.startsOn,
    required this.picks,
    required this.onChoose,
  });

  final RowMap line;
  final Object? startsOn;
  final List<RowMap> picks;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) {
    final budget = asDouble(line['qty']);
    final rows = <(RowMap product, int qty)>[];
    var spent = 0.0;
    for (final r in picks) {
      final product = store.productById('${r['product_id']}');
      if (product == null) continue;
      final qty = asInt(r['qty']);
      rows.add((product, qty));
      spent += rationPickCost(product, qty);
    }
    spent = round2(spent);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${line['name']}',
                  style: AppText.body.copyWith(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
              Text(
                rationChoiceLabel(line, budget),
                style: AppText.body.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          Text(
            rationDeliveryText('${line['period']}', startsOn),
            style: AppText.meta,
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: budget <= 0 ? 0 : (spent / budget).clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: AppColors.mintLight,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            rows.isEmpty
                ? 'You have not chosen products yet.'
                : '${taka(spent)} of ${taka(budget)} planned',
            style: AppText.meta,
          ),
          if (rows.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final (p, qty) in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        width: 32,
                        height: 32,
                        child: NetImage(p['image_url']?.toString()),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '${p['name']} · ${rationPickLabel(p, qty)}',
                        style: AppText.body,
                      ),
                    ),
                    Text(
                      taka(round2(rationPickCost(p, qty))),
                      style: AppText.body.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 10),
          AppOutlineButton(
            label: rows.isEmpty
                ? 'Choose ${'${line['name']}'.toLowerCase()}'
                : 'Change my choice',
            onPressed: onChoose,
            height: 44,
          ),
        ],
      ),
    );
  }
}
