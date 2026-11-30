// lib/customer/cart_screen.dart
//
// Cart — "My Basket" (spec §3.4).
// Item cards with a stock-aware stepper, a summary card (subtotal,
// occasion discount, delivery 80 BDT or FREE over 1,999 BDT, total) and
// "Proceed to Order" (guests → Sign In; signed in → CheckoutScreen).
//
// When the basket is being added to an existing order (pending/confirmed),
// the summary shows the bill update and the button calls
// add_items_to_order directly.

import 'package:flutter/material.dart';

import '../common.dart';
import '../customer_storefront.dart'
    show cart, changeCartQty, ensureSignedIn, lineFor, productAvailable;
import '../order_details_page.dart';
import '../payments.dart';
import '../theme/app_theme.dart';
import '../units.dart';
import '../widgets/widgets.dart';
import 'checkout_screen.dart';
import 'store_controller.dart';

/// RPC payload for the current basket: one entry per product + pack size
/// ({product_id, quantity[, pack_grams]}).
List<Map<String, Object>> basketPayload() => [
  for (final e in cart.items.entries)
    if (parseCartKey(e.key) case (final pid, final grams))
      {'product_id': pid, 'quantity': e.value, 'pack_grams': ?grams},
];

/// Price lines for basket items that still exist in the catalogue.
List<PriceLine> basketLines() => [
  for (final e in cart.items.entries)
    if (parseCartKey(e.key) case (final pid, final grams))
      if (store.productById(pid) case final p?)
        lineFor(p, e.value, packGrams: grams),
];

/// Problem with a basket line (key = product or product@grams) given live
/// stock, or null when it's fine. All pack sizes of a product share its
/// stock.
String? basketIssue(String key, int qty) {
  final (pid, grams) = parseCartKey(key);
  final p = store.productById(pid);
  if (p == null) return 'No longer available — please remove it';
  if (!productAvailable(p)) return 'Out of stock — please remove it';
  if (isWeightProduct(p)) {
    if (grams == null || !packSizesOf(p).contains(grams)) {
      return 'Pack size changed — please remove it and add again';
    }
  } else if (grams != null) {
    return 'Now sold per piece — please remove it and add again';
  }
  if (basketUsage(cart.items, pid) > stockOf(p)) {
    return 'Only ${stockLabel(p)} left — reduce the quantity';
  }
  return null;
}

class CartScreen extends StatefulWidget {
  const CartScreen({
    super.key,
    required this.onBack,
    required this.onStartShopping,
  });

  final VoidCallback onBack;
  final VoidCallback onStartShopping;

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  /// Fresh copy (with items) of the order being added to, for the preview.
  RowMap? _target;
  Object? _loadedTargetId;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    store.start();
    cart.addListener(_syncTarget);
    _syncTarget();
  }

  @override
  void dispose() {
    cart.removeListener(_syncTarget);
    super.dispose();
  }

  Future<void> _syncTarget() async {
    final t = cart.appendTarget;
    if (t == null) {
      if (_target != null && mounted) setState(() => _target = null);
      _loadedTargetId = null;
      return;
    }
    if (_loadedTargetId == t['id']) return;
    _loadedTargetId = t['id'];
    try {
      final o = await db
          .from('orders')
          .select('*, order_items(*)')
          .eq('id', t['id'])
          .single();
      if (mounted && cart.appendTarget?['id'] == o['id']) {
        setState(() => _target = o);
      }
    } catch (_) {
      _loadedTargetId = null;
    }
  }

  bool get _hasIssues =>
      cart.items.entries.any((e) => basketIssue(e.key, e.value) != null);

  Future<void> _proceed() async {
    if (_hasIssues) {
      toast(context, 'Please fix the items marked in red first.', error: true);
      return;
    }
    if (!await ensureSignedIn(context) || !mounted) return;
    if (cart.appendTarget != null) {
      await _addToOrder();
    } else {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const CheckoutScreen()));
    }
  }

  Future<void> _addToOrder() async {
    final target = cart.appendTarget!;
    setState(() => _submitting = true);
    try {
      final result = Map<String, dynamic>.from(
        await db.rpc(
              'add_items_to_order',
              params: {'p_order_id': target['id'], 'p_items': basketPayload()},
            )
            as Map,
      );
      cart.clear();
      store.load(silent: true);
      if (!mounted) return;
      var message =
          'Products added — new total ${taka(asDouble(result['total_amount']))}';
      // Paid online already: pay for the added products straight away, the
      // same way as at checkout (or later with "Pay rest").
      final due = amountDue(result);
      if (due > 0) {
        final outcome = await payOnline(context, result['id'] as Object);
        if (!mounted) return;
        message = outcome == PaymentOutcome.paid
            ? 'Products added and ${taka(due)} paid.'
            : 'Products added. ${taka(due)} is still to be paid — tap '
                  '“Pay rest” any time before delivery.';
      }
      setState(() => _submitting = false);
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => OrderDetailsPage(
            orderId: result['id'] as Object,
            viewerRole: 'customer',
          ),
        ),
      );
      messenger.showSnackBar(
        SnackBar(behavior: SnackBarBehavior.floating, content: Text(message)),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([store, cart]),
      builder: (context, _) {
        final entries = cart.items.entries.toList();
        return Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                _header(entries.length),
                Expanded(
                  child: entries.isEmpty
                      ? _EmptyBasket(onStartShopping: widget.onStartShopping)
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.screen,
                            4,
                            AppSpacing.screen,
                            32,
                          ),
                          children: [
                            if (cart.appendTarget != null)
                              _appendBanner(cart.appendTarget!),
                            for (final e in entries) ...[
                              _BasketItem(itemKey: e.key, quantity: e.value),
                              const SizedBox(height: AppSpacing.grid),
                            ],
                            const SizedBox(height: 8),
                            _summary(),
                            const SizedBox(height: 20),
                            PrimaryButton(
                              label: cart.appendTarget != null
                                  ? 'Add to ${invoiceNumber(cart.appendTarget!)}'
                                  : 'Proceed to Order',
                              loading: _submitting,
                              onPressed: _proceed,
                            ),
                            if (_hasIssues)
                              Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: Text(
                                  'Some items changed in stock — please update '
                                  'the items marked in red.',
                                  textAlign: TextAlign.center,
                                  style: AppText.body.copyWith(
                                    fontSize: 12,
                                    color: Theme.of(context).colorScheme.error,
                                  ),
                                ),
                              ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // 1. Header
  Widget _header(int n) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, AppSpacing.screen, 12),
    child: Row(
      children: [
        RoundIconButton(
          icon: Icons.chevron_left_rounded,
          tooltip: 'Back to Home',
          onPressed: widget.onBack,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('My Basket', style: AppText.screenTitle),
              Text(
                '$n product${n == 1 ? '' : 's'} selected',
                style: AppText.meta,
              ),
            ],
          ),
        ),
        if (n > 0)
          TextButton(
            onPressed: () async {
              final ok = await confirmDialog(
                context,
                title: 'Empty your basket?',
                message: 'All products will be removed from your basket.',
                action: 'Empty basket',
                destructive: true,
              );
              if (ok) cart.clear();
            },
            child: Text('Clear', style: AppText.link.copyWith(fontSize: 12)),
          ),
      ],
    ),
  );

  Widget _appendBanner(RowMap target) => Container(
    margin: const EdgeInsets.only(bottom: AppSpacing.grid),
    padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
    decoration: BoxDecoration(
      color: AppColors.mintLight,
      borderRadius: BorderRadius.circular(AppRadius.button),
    ),
    child: Row(
      children: [
        const Icon(Icons.add_shopping_cart_rounded, color: AppColors.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'Adding to ${invoiceNumber(target)} — products can be added until '
            'the order is packed.',
            style: AppText.body.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        TextButton(
          onPressed: () => cart.setAppendTarget(null),
          child: const Text('Stop'),
        ),
      ],
    ),
  );

  // 3. Summary card
  Widget _summary() {
    final target = cart.appendTarget;
    if (target == null) {
      return BasketSummaryCard(
        breakdown: PriceBreakdown.compute(basketLines(), store.flatPct),
      );
    }
    // Adding to an existing order: same locked-in occasion discount.
    final t = _target ?? target;
    final flat = asDouble(t['flat_discount_percent']);
    final items = List<RowMap>.from(t['order_items'] as List? ?? const []);
    final before = PriceBreakdown.fromOrder(t);
    final added = PriceBreakdown.compute(basketLines(), flat);
    final after = PriceBreakdown.compute([
      ...items.map(priceLineFromItem),
      ...basketLines(),
    ], flat);
    return _SummaryShell(
      children: [
        _SummaryLine('Current order total', taka(before.total)),
        _SummaryLine('New products', '+ ${taka(added.subtotal)}'),
        if (flat > 0)
          _SummaryLine(
            'Occasion discount (${pct(flat)}%)',
            '- ${taka(after.flatAmount - before.flatAmount)}',
            valueColor: AppColors.brandGreen,
          ),
        _DeliveryLine(after.deliveryFee),
        const Divider(height: 24),
        _SummaryLine('New total', taka(after.total), total: true),
      ],
    );
  }
}

// ── Item card ───────────────────────────────────────────────────────────────

class _BasketItem extends StatelessWidget {
  const _BasketItem({required this.itemKey, required this.quantity});

  /// Basket key: product id, or "id@grams" for a weight pack.
  final String itemKey;
  final int quantity;

  @override
  Widget build(BuildContext context) {
    final (productId, grams) = parseCartKey(itemKey);
    final p = store.productById(productId);
    final issue = basketIssue(itemKey, quantity);
    final line = p == null ? null : lineFor(p, quantity, packGrams: grams);
    final canAddMore =
        p != null &&
        stockOf(p) - basketUsage(cart.items, productId) >=
            stockNeeded(1, grams);
    final errorColor = Theme.of(context).colorScheme.error;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          color: issue == null ? AppColors.cardBorder : errorColor,
        ),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.image),
            child: SizedBox(
              width: 80,
              height: 80,
              child: NetImage(p?['image_url']?.toString()),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [
                    (p?['name'] ?? 'Unavailable product').toString(),
                    if (grams != null) '· ${packLabel(grams)}',
                  ].join(' '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.body.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  issue ??
                      [
                        if (grams != null)
                          '${packLabel(stockNeeded(quantity, grams))} in total'
                        else if ((p?['description'] ?? '')
                            .toString()
                            .isNotEmpty)
                          p!['description'].toString(),
                        if (line != null)
                          '${taka(line.discountedUnit)} '
                              '${grams != null ? 'per ${packLabel(grams)}' : 'each'}',
                      ].join(' • '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.meta.copyWith(
                    color: issue == null ? null : errorColor,
                    fontWeight: issue == null ? null : FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        line == null ? '—' : taka(line.lineTotal),
                        style: AppText.body.copyWith(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    _CartStepper(
                      quantity: quantity,
                      onDecrement: () => p == null
                          ? cart.set(itemKey, 0)
                          : changeCartQty(context, p, -1, packGrams: grams),
                      onIncrement: canAddMore
                          ? () => changeCartQty(context, p, 1, packGrams: grams)
                          : null,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// h32, radius 12, mintLight bg, primary icons. At quantity 1 the minus
/// becomes a trash icon.
class _CartStepper extends StatelessWidget {
  const _CartStepper({
    required this.quantity,
    required this.onDecrement,
    this.onIncrement,
  });

  final int quantity;
  final VoidCallback onDecrement;
  final VoidCallback? onIncrement;

  @override
  Widget build(BuildContext context) {
    Widget tap(IconData icon, VoidCallback? cb, String label) => Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: cb,
        borderRadius: BorderRadius.circular(AppRadius.small),
        child: SizedBox(
          width: 32,
          height: 32,
          child: Icon(
            icon,
            size: 16,
            color: cb == null
                ? AppColors.primary.withValues(alpha: 0.3)
                : AppColors.primary,
          ),
        ),
      ),
    );

    return Container(
      height: 32,
      decoration: BoxDecoration(
        color: AppColors.mintLight,
        borderRadius: BorderRadius.circular(AppRadius.small),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          tap(
            quantity <= 1 ? Icons.delete_outline_rounded : Icons.remove_rounded,
            onDecrement,
            quantity <= 1 ? 'Remove from basket' : 'Remove one',
          ),
          SizedBox(
            width: 22,
            child: Text(
              '$quantity',
              textAlign: TextAlign.center,
              style: AppText.body.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ),
          tap(Icons.add_rounded, onIncrement, 'Add one'),
        ],
      ),
    );
  }
}

// ── Summary card (also used by CheckoutScreen) ───────────────────────────────

class BasketSummaryCard extends StatelessWidget {
  const BasketSummaryCard({super.key, required this.breakdown});

  final PriceBreakdown breakdown;

  @override
  Widget build(BuildContext context) {
    final b = breakdown;
    return _SummaryShell(
      children: [
        _SummaryLine('Subtotal', taka(b.subtotal)),
        if (b.productDiscount > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              'Includes ${taka(b.productDiscount)} product savings',
              style: AppText.meta.copyWith(color: AppColors.brandGreen),
            ),
          ),
        if (b.flatPercent > 0)
          _SummaryLine(
            'Occasion discount (${pct(b.flatPercent)}%)',
            '- ${taka(b.flatAmount)}',
            valueColor: AppColors.brandGreen,
          ),
        _DeliveryLine(b.deliveryFee),
        if (b.toFreeDelivery > 0)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              'Add ${taka(b.toFreeDelivery)} more for FREE delivery '
              '(orders over ${taka(kFreeDeliveryAbove)}).',
              style: AppText.meta,
            ),
          ),
        const Divider(height: 24),
        _SummaryLine('Total', taka(b.total), total: true),
      ],
    );
  }
}

class _SummaryShell extends StatelessWidget {
  const _SummaryShell({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.category),
      boxShadow: AppShadows.summary,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    ),
  );
}

class _SummaryLine extends StatelessWidget {
  const _SummaryLine(
    this.label,
    this.value, {
    this.valueColor,
    this.total = false,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final bool total;

  @override
  Widget build(BuildContext context) {
    final style = total
        ? AppText.body.copyWith(fontSize: 16, fontWeight: FontWeight.w800)
        : AppText.body.copyWith(fontSize: 13, color: AppColors.textSecondary);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(
            value,
            style: style.copyWith(
              color:
                  valueColor ??
                  (total ? AppColors.primary : AppColors.textPrimary),
              fontWeight: total ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Delivery fee: 80 BDT, or "FREE" (brandGreen w700) above 1,999 BDT.
class _DeliveryLine extends StatelessWidget {
  const _DeliveryLine(this.fee);

  final double fee;

  @override
  Widget build(BuildContext context) => fee == 0
      ? _SummaryLine('Delivery fee', 'FREE', valueColor: AppColors.brandGreen)
      : _SummaryLine('Delivery fee', taka(fee));
}

// ── 5. Empty state ──────────────────────────────────────────────────────────

class _EmptyBasket extends StatelessWidget {
  const _EmptyBasket({required this.onStartShopping});

  final VoidCallback onStartShopping;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: AppColors.mintLight,
                borderRadius: BorderRadius.circular(28),
              ),
              child: const Icon(
                Icons.shopping_bag_outlined,
                size: 34,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 18),
            Text('Your basket is empty', style: AppText.screenTitle),
            const SizedBox(height: 8),
            Text(
              'Add your daily essentials and they will appear here.',
              textAlign: TextAlign.center,
              style: AppText.body.copyWith(
                fontSize: 14,
                color: AppColors.iconToggle,
              ),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: 200,
              child: PrimaryButton(
                label: 'Start shopping',
                onPressed: onStartShopping,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
