// lib/customer/ration_pick_screen.dart
//
// Budget items of an approved ration (vegetables per day, meat / fish per
// week): the customer fills the budget with any product of the item's
// category — e.g. ৳250 a day on tomato, potato and green chilli. The choice
// is the standing order for every delivery until it is changed. The server
// re-checks the budget (save_ration_picks in supabase/ration.sql).

import 'package:flutter/material.dart';

import '../common.dart';
import '../customer_storefront.dart' show productAvailable;
import '../ration.dart';
import '../theme/app_theme.dart';
import '../widgets/widgets.dart';
import 'store_controller.dart';

class RationPickScreen extends StatefulWidget {
  const RationPickScreen({
    super.key,
    required this.rationId,
    required this.line,
    required this.categoryId,
    this.initial = const {},
  });

  final Object rationId;

  /// The ration's line for this item: key, name, qty (the budget), period.
  final RowMap line;

  /// Products come from this category and everything below it.
  final Object? categoryId;

  /// Current choice: product id → qty (grams for weight products, else pieces).
  final Map<String, int> initial;

  @override
  State<RationPickScreen> createState() => _RationPickScreenState();
}

class _RationPickScreenState extends State<RationPickScreen> {
  late final List<RowMap> _products = _eligible();
  late final Map<String, int> _qty = {
    for (final e in widget.initial.entries)
      if (_products.any((p) => p['id'] == e.key)) e.key: e.value,
  };
  bool _saving = false;

  double get _budget => asDouble(widget.line['qty']);

  /// Products of the item's category (and sub-categories) only. With no
  /// category set there are none — never the whole shop.
  List<RowMap> _eligible() {
    if (widget.categoryId == null) return [];
    final ids = store.tree.subtreeIds(widget.categoryId);
    return store.products
        .where((p) => ids.contains(p['category_id']) && productAvailable(p))
        .toList()
      ..sort(
        (a, b) => '${a['name']}'.toLowerCase().compareTo(
          '${b['name']}'.toLowerCase(),
        ),
      );
  }

  double get _spent => round2(
    _products.fold<double>(
      0,
      (sum, p) => sum + rationPickCost(p, _qty['${p['id']}'] ?? 0),
    ),
  );

  double get _left => round2(_budget - _spent);

  void _change(RowMap p, int direction) {
    final id = '${p['id']}';
    final step = rationPickStep(p);
    final next = (_qty[id] ?? 0) + direction * step;
    if (next <= 0) {
      setState(() => _qty.remove(id));
    } else if (direction > 0 && rationPickCost(p, step) > _left + 0.0001) {
      toast(context, 'That is over your ${taka(_budget)} budget.');
    } else {
      setState(() => _qty[id] = next);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await db.rpc(
        'save_ration_picks',
        params: {
          'p_ration_id': widget.rationId.toString(),
          'p_item_key': widget.line['key'],
          'p_picks': [
            for (final e in _qty.entries) {'product_id': e.key, 'qty': e.value},
          ],
        },
      );
      if (!mounted) return;
      toast(context, 'Saved. This is what we will deliver.');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final period = '${widget.line['period']}';
    final progress = _budget <= 0 ? 0.0 : (_spent / _budget).clamp(0.0, 1.0);
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text('Choose ${widget.line['name']}'.toLowerCase()),
      ),
      body: _products.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  widget.categoryId == null
                      ? 'Products for this item have not been set up yet. '
                            'Please ask the shop to choose its category.'
                      : 'No products are available in this section right now. '
                            'Please check back soon.',
                  textAlign: TextAlign.center,
                  style: AppText.body.copyWith(color: AppColors.textSecondary),
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(AppSpacing.screen),
              children: [
                Text(
                  'Your budget is ${taka(_budget)} ${rationPeriodLabel(period)}. '
                  'Pick any products and how much of each; we deliver your '
                  'choice every time.',
                  style: AppText.body.copyWith(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 14),
                for (final p in _products) ...[
                  _PickRow(
                    product: p,
                    qty: _qty['${p['id']}'] ?? 0,
                    canAdd:
                        rationPickCost(p, rationPickStep(p)) <= _left + 0.0001,
                    onMinus: () => _change(p, -1),
                    onPlus: () => _change(p, 1),
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text(
                  'Spent ${taka(_spent)} of ${taka(_budget)}',
                  style: AppText.body.copyWith(fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                Text(
                  '${taka(_left)} left',
                  style: AppText.body.copyWith(color: AppColors.primary),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                backgroundColor: AppColors.mintLight,
              ),
            ),
            const SizedBox(height: 10),
            PrimaryButton(
              label: 'Save my choice',
              icon: Icons.check_rounded,
              loading: _saving,
              onPressed: _saving ? null : _save,
            ),
          ],
        ),
      ),
    );
  }
}

class _PickRow extends StatelessWidget {
  const _PickRow({
    required this.product,
    required this.qty,
    required this.canAdd,
    required this.onMinus,
    required this.onPlus,
  });

  final RowMap product;
  final int qty;
  final bool canAdd;
  final VoidCallback onMinus;
  final VoidCallback onPlus;

  @override
  Widget build(BuildContext context) {
    final chosen = qty > 0;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          color: chosen ? AppColors.primary : AppColors.borderCard,
          width: chosen ? 1.5 : 1,
        ),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 56,
              height: 56,
              child: NetImage(product['image_url']?.toString()),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${product['name']}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.productName,
                ),
                Text(rationPriceLabel(product), style: AppText.meta),
                if (chosen)
                  Text(
                    '${rationPickLabel(product, qty)} = '
                    '${taka(round2(rationPickCost(product, qty)))}',
                    style: AppText.meta.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (!chosen)
            AddButton(
              tooltip: 'Add ${product['name']}',
              onPressed: canAdd ? onPlus : null,
            )
          else
            Container(
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.primaryFill,
                borderRadius: BorderRadius.circular(AppRadius.small),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Less',
                    onPressed: onMinus,
                    icon: const Icon(Icons.remove_rounded),
                    iconSize: 16,
                    color: Colors.white,
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 34,
                      height: 40,
                    ),
                  ),
                  IconButton(
                    tooltip: 'More',
                    onPressed: canAdd ? onPlus : null,
                    icon: const Icon(Icons.add_rounded),
                    iconSize: 16,
                    color: Colors.white,
                    disabledColor: Colors.white38,
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 34,
                      height: 40,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
