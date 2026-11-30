// lib/customer/checkout_screen.dart
//
// Checkout (spec §3.4 step 4): delivery details (phone digits only, max 11),
// payment method (bKash / Card & Bank online via SSLCommerz, or Cash on
// Delivery) and the order summary, then place_order. The server recalculates
// prices, discounts, delivery fee and deducts stock atomically; online orders
// then open the payment page (lib/payments.dart).

import 'package:flutter/material.dart';

import '../common.dart';
import '../customer_storefront.dart' show cart, fetchMyProfile;
import '../order_details_page.dart';
import '../payments.dart';
import '../theme/app_theme.dart';
import '../widgets/widgets.dart';
import 'cart_screen.dart';
import 'store_controller.dart';

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  String _payment = 'cod';
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _prefill(store.profile);
    fetchMyProfile().then((p) {
      if (mounted) _prefill(p);
    });
  }

  void _prefill(RowMap? p) {
    if (p == null) return;
    if (_name.text.isEmpty) _name.text = (p['full_name'] ?? '').toString();
    if (_phone.text.isEmpty) _phone.text = (p['phone'] ?? '').toString();
    if (_address.text.isEmpty) _address.text = (p['address'] ?? '').toString();
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _placeOrder() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (cart.isEmpty) {
      toast(context, 'Your basket is empty.', error: true);
      return;
    }
    setState(() => _submitting = true);
    try {
      final result = Map<String, dynamic>.from(
        await db.rpc(
              'place_order',
              params: {
                'p_items': basketPayload(),
                'p_delivery_address': _address.text.trim(),
                'p_phone': _phone.text.trim(),
                'p_payment_method': _payment,
                'p_customer_name': _name.text.trim(),
              },
            )
            as Map,
      );
      cart.clear();
      store.load(silent: true);
      if (!mounted) return;
      var message = 'Order ${invoiceNumber(result)} placed!';
      if (isOnlinePayment(_payment)) {
        final outcome = await payOnline(context, result['id'] as Object);
        if (!mounted) return;
        message = outcome == PaymentOutcome.paid
            ? 'Payment received — order ${invoiceNumber(result)} is confirmed!'
            : 'Order ${invoiceNumber(result)} saved, but not paid yet. '
                  'Tap “Pay now” to pay.';
      }
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pushReplacement(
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
      store.load(silent: true); // refresh stock if it changed
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([store, cart]),
      builder: (context, _) {
        final b = PriceBreakdown.compute(basketLines(), store.flatPct);
        return Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screen,
                  12,
                  AppSpacing.screen,
                  32,
                ),
                children: [
                  Row(
                    children: [
                      RoundIconButton(
                        icon: Icons.chevron_left_rounded,
                        tooltip: 'Back to basket',
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Checkout', style: AppText.screenTitle),
                            Text(
                              '${cart.count} item${cart.count == 1 ? '' : 's'} • '
                              '${taka(b.total)}',
                              style: AppText.meta,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Text('Delivery details', style: AppText.sectionTitle),
                  const SizedBox(height: 12),
                  AppTextField(
                    label: 'Full name',
                    controller: _name,
                    hint: 'Who should we deliver to?',
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Enter the receiver’s name'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  AppTextField(
                    label: 'Phone',
                    controller: _phone,
                    hint: '01XXXXXXXXX',
                    keyboardType: TextInputType.phone,
                    inputFormatters: kPhoneFormatters,
                    maxLength: 11,
                    textInputAction: TextInputAction.next,
                    validator: validatePhone,
                  ),
                  const SizedBox(height: 16),
                  AppTextField(
                    label: 'Delivery address',
                    controller: _address,
                    hint: 'House, road, area, city',
                    maxLines: 3,
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Delivery address is required'
                        : null,
                  ),
                  const SizedBox(height: AppSpacing.section),
                  Text('Payment method', style: AppText.sectionTitle),
                  const SizedBox(height: 12),
                  for (final pm in kPaymentMethods.keys) ...[
                    _PaymentOption(
                      method: pm,
                      selected: _payment == pm,
                      onTap: () => setState(() => _payment = pm),
                    ),
                    const SizedBox(height: 10),
                  ],
                  const SizedBox(height: AppSpacing.section - 10),
                  Text('Order summary', style: AppText.sectionTitle),
                  const SizedBox(height: 12),
                  BasketSummaryCard(breakdown: b),
                  const SizedBox(height: 20),
                  PrimaryButton(
                    label: isOnlinePayment(_payment)
                        ? 'Place Order & Pay • ${taka(b.total)}'
                        : 'Place Order • ${taka(b.total)}',
                    loading: _submitting,
                    onPressed: _placeOrder,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    isOnlinePayment(_payment)
                        ? 'Pay on the secure SSLCommerz page and your order is '
                              'confirmed right away — or pay later from the '
                              'order page, any time before delivery.'
                        : 'You can cancel while the order is pending, and add '
                              'more products until it is packed.',
                    textAlign: TextAlign.center,
                    style: AppText.meta,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PaymentOption extends StatelessWidget {
  const _PaymentOption({
    required this.method,
    required this.selected,
    required this.onTap,
  });

  final String method;
  final bool selected;
  final VoidCallback onTap;

  String get _subtitle => switch (method) {
    'bkash' => 'Pay now with bKash on the secure SSLCommerz page$_testNote',
    'bank' => 'Pay now by card or internet banking$_testNote',
    _ => 'Pay in cash when your order arrives',
  };

  static const _testNote = kPaymentsTestMode ? ' (test mode)' : '';

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.button);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: selected ? AppColors.primary : AppColors.inputBorder,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: selected
                        ? AppColors.mintLight
                        : AppColors.background,
                    borderRadius: BorderRadius.circular(AppRadius.small),
                  ),
                  child: Icon(
                    paymentIcon(method),
                    size: 20,
                    color: selected ? AppColors.primary : AppColors.iconGrey,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        paymentLabel(method),
                        style: AppText.body.copyWith(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(_subtitle, style: AppText.meta),
                    ],
                  ),
                ),
                Icon(
                  selected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  size: 20,
                  color: selected ? AppColors.primary : AppColors.iconGrey,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
