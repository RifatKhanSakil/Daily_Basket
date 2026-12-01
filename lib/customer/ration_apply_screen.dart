// lib/customer/ration_apply_screen.dart
//
// "Apply for monthly ration": the customer picks an amount for each item
// (milk 0.5–1.5 L a day, salt 2–5 kg a month, meat ৳500–5000 a week …), sees
// the month's total and sends the application. The Admin reviews and confirms
// it; only then does the customer pay (bKash), and the Admin finally approves.
// (Payment and approval happen on the ration screen.) Prices come from the product list and the flat
// subscriber discount from the Admin's setting (supabase/ration.sql); the
// server prices the application itself, so the total below is what is charged.

import 'package:flutter/material.dart';

import '../common.dart';
import '../ration.dart';
import '../theme/app_theme.dart';
import '../widgets/widgets.dart';
import 'store_controller.dart';

class RationApplyScreen extends StatefulWidget {
  const RationApplyScreen({super.key});

  @override
  State<RationApplyScreen> createState() => _RationApplyScreenState();
}

class _RationApplyScreenState extends State<RationApplyScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _address = TextEditingController(
    text: (store.profile?['address'] ?? '').toString(),
  );

  List<RowMap> _items = const [];

  /// Flat subscriber discount (Admin's setting); copied into the application.
  double _discount = 0;
  final Map<String, num> _chosen = {};
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadItems();
  }

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _loadItems() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await db.from('ration_menu').select().order('sort_order');
      final settings = await db
          .from('ration_settings')
          .select('discount_percent')
          .maybeSingle();
      if (!mounted) return;
      setState(() {
        _items = List<RowMap>.from(rows);
        _discount = asDouble(settings?['discount_percent']);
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

  /// Before the subscriber discount.
  double get _subtotal => rationTotal(_items, _chosen);

  /// What the customer pays.
  double get _total => rationNetTotal(_subtotal, _discount);

  Future<void> _submit() async {
    if (_busy) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_total <= 0) {
      toast(context, 'Choose at least one item.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final res = await db.rpc(
        'apply_ration',
        params: {
          'p_items': [
            for (final e in _chosen.entries)
              if (e.value > 0) {'key': e.key, 'qty': e.value},
          ],
          'p_address': _address.text.trim(),
        },
      );
      final id = res is Map ? res['id'] : null;
      if (id == null) throw StateError('The application was not created.');
      await store.load(silent: true);
      if (!mounted) return;
      toast(
        context,
        'Application sent. Once the Admin confirms it, you can pay with bKash.',
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Apply for a ration card')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? ErrorView(message: _error!, onRetry: _loadItems)
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.screen),
                children: [
                  Text(
                    'Tell us what your family needs each month. Pick an amount '
                    'for the items you want and leave the rest on “None”.',
                    style: AppText.body.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_discount > 0) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.butterLight,
                        borderRadius: BorderRadius.circular(AppRadius.small),
                      ),
                      child: Text(
                        'Subscribers get ${rationPercentLabel(_discount)} off the '
                        'whole ration.',
                        style: AppText.body.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.promoBrown,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  for (final item in _items) ...[
                    _ItemCard(
                      item: item,
                      selected: _chosen['${item['key']}'],
                      onSelected: (qty) => setState(() {
                        if (qty == null) {
                          _chosen.remove('${item['key']}');
                        } else {
                          _chosen['${item['key']}'] = qty;
                        }
                      }),
                    ),
                    const SizedBox(height: 12),
                  ],
                  const SizedBox(height: 4),
                  AppTextField(
                    label: 'Delivery address',
                    controller: _address,
                    maxLines: 2,
                    enabled: !_busy,
                    textCapitalization: TextCapitalization.sentences,
                    validator: (v) => (v == null || v.trim().length < 5)
                        ? 'Enter your delivery address'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.mintLight,
                      borderRadius: BorderRadius.circular(AppRadius.small),
                    ),
                    child: Text(
                      'You do not pay yet. The Admin reviews your application '
                      'and confirms it. Then you pay the month up front with '
                      'bKash, and after the Admin\'s final approval your month '
                      'starts. Vegetables, meat and fish are budgets: after '
                      'approval you choose the products yourself.',
                      style: AppText.meta.copyWith(color: AppColors.primary),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
      bottomNavigationBar: _loading || _error != null
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_discount > 0 && _subtotal > 0) ...[
                    Row(
                      children: [
                        Text('Subtotal', style: AppText.meta),
                        const Spacer(),
                        Text(taka(_subtotal), style: AppText.meta),
                      ],
                    ),
                    Row(
                      children: [
                        Text(
                          'Subscriber discount (${rationPercentLabel(_discount)})',
                          style: AppText.meta.copyWith(
                            color: AppColors.primary,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '-${taka(rationDiscountAmount(_subtotal, _discount))}',
                          style: AppText.meta.copyWith(
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                  ],
                  Row(
                    children: [
                      Text('Monthly total (estimate)', style: AppText.body),
                      const Spacer(),
                      Text(
                        taka(_total),
                        style: AppText.price.copyWith(fontSize: 20),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  PrimaryButton(
                    label: _total > 0
                        ? 'Send application'
                        : 'Choose your items',
                    icon: Icons.send_rounded,
                    loading: _busy,
                    onPressed: _total > 0 && !_busy ? _submit : null,
                  ),
                ],
              ),
            ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({
    required this.item,
    required this.selected,
    required this.onSelected,
  });

  final RowMap item;
  final num? selected;
  final ValueChanged<num?> onSelected;

  @override
  Widget build(BuildContext context) {
    final unit = '${item['unit']}';
    final options = rationOptionsOf(item);
    final qty = selected;
    if (item['orderable'] == false) {
      // No product in the product list for it yet (the Admin links one).
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.productImageBg,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '${item['name']}',
                style: AppText.productName.copyWith(
                  fontSize: 15,
                  color: AppColors.textHint,
                ),
              ),
            ),
            Text('Not available right now', style: AppText.meta),
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          color: qty != null ? AppColors.primary : AppColors.borderCard,
          width: qty != null ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${item['name']}',
                  style: AppText.productName.copyWith(fontSize: 15),
                ),
              ),
              Text(rationPeriodLabel('${item['period']}'), style: AppText.meta),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('None'),
                selected: qty == null,
                showCheckmark: false,
                onSelected: (_) => onSelected(null),
              ),
              for (final o in options)
                ChoiceChip(
                  label: Text(rationQtyLabel(unit, o)),
                  selected: qty == o,
                  showCheckmark: false,
                  onSelected: (_) => onSelected(o),
                ),
            ],
          ),
          if (qty != null) ...[
            const SizedBox(height: 10),
            Text(
              '${rationChoiceLabel(item, qty)} = '
              '${taka(rationLineTotal(item, qty))} a month',
              style: AppText.meta.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
