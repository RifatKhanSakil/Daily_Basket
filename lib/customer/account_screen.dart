// lib/customer/account_screen.dart
//
// Account (spec §3.5): avatar + name/email, menu rows (My orders, Delivery
// addresses, Payment methods, Help & support, About Daily Basket) and
// Sign Out.

import 'package:flutter/material.dart';

import '../common.dart';
import '../customer_storefront.dart' show cart;
import '../profile_fields.dart';
import '../theme/app_theme.dart';
import '../theme/theme_controller.dart';
import '../widgets/appearance.dart';
import '../widgets/widgets.dart';
import 'profile_screen.dart';
import 'store_controller.dart';

class AccountScreen extends StatelessWidget {
  const AccountScreen({
    super.key,
    required this.onBack,
    required this.onOpenOrders,
  });

  final VoidCallback onBack;
  final VoidCallback onOpenOrders;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final user = db.auth.currentUser;
        final name = (store.profile?['full_name'] ?? '').toString().trim();
        final active = store.activeOrders;

        return Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            bottom: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screen,
                12,
                AppSpacing.screen,
                32,
              ),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: RoundIconButton(
                    icon: Icons.chevron_left_rounded,
                    tooltip: 'Back to Home',
                    onPressed: onBack,
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    InkWell(
                      onTap: () => _openProfile(context),
                      customBorder: const CircleBorder(),
                      child: UserAvatar(
                        url: store.profile?['avatar_url']?.toString(),
                        name: name,
                        size: 64,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name.isEmpty ? 'Daily Basket customer' : name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.screenTitle,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            user?.email ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.body.copyWith(
                              fontSize: 12,
                              color: AppColors.iconToggle,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.section),
                _MenuRow(
                  icon: Icons.account_circle_outlined,
                  label: 'My profile',
                  trailing: profileCompleteness(store.profile) < 1
                      ? '${profileCompletenessLabel(store.profile)} complete'
                      : null,
                  onTap: () => _openProfile(context),
                ),
                _MenuRow(
                  icon: Icons.receipt_long_outlined,
                  label: 'My orders',
                  trailing: active > 0 ? '$active active' : null,
                  onTap: onOpenOrders,
                ),
                _MenuRow(
                  icon: Icons.location_on_outlined,
                  label: 'Delivery addresses',
                  onTap: () => showAddressEditor(context),
                ),
                _MenuRow(
                  icon: Icons.account_balance_wallet_outlined,
                  label: 'Payment methods',
                  onTap: () => _showSheet(context, const _PaymentSheet()),
                ),
                ListenableBuilder(
                  listenable: themeController,
                  builder: (context, _) => _MenuRow(
                    icon: Icons.dark_mode_outlined,
                    label: 'Appearance',
                    trailing: themeModeLabel(themeController.mode),
                    onTap: () => showAppearanceSheet(context),
                  ),
                ),
                _MenuRow(
                  icon: Icons.help_outline_rounded,
                  label: 'Help & support',
                  onTap: () => _showSheet(context, const _HelpSheet()),
                ),
                _MenuRow(
                  icon: Icons.info_outline_rounded,
                  label: 'About Daily Basket',
                  onTap: () => _showSheet(context, const _AboutSheet()),
                ),
                const SizedBox(height: 20),
                AppOutlineButton(
                  label: 'Sign Out',
                  height: 48,
                  emphasized: true,
                  onPressed: () async {
                    final ok = await confirmDialog(
                      context,
                      title: 'Sign out?',
                      message:
                          'Items in your basket will stay, so you can '
                          'sign back in and check out later.',
                      action: 'Sign Out',
                    );
                    if (!ok) return;
                    // Keep the basket: picking items doesn't reserve stock.
                    // Only leave "add to order" mode — that order belongs
                    // to the account signing out.
                    cart.setAppendTarget(null);
                    await db.auth.signOut();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Opens "My profile" (details and profile picture).
Future<void> _openProfile(BuildContext context) => Navigator.of(
  context,
).push(MaterialPageRoute(builder: (_) => const ProfileScreen()));

Future<void> _showSheet(BuildContext context, Widget child) =>
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      backgroundColor: AppColors.background,
      builder: (_) => child,
    );

/// Menu row: h56, radius 16, white, 1px cardBorder, 14 w600, chevron.
class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.button);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: AppColors.cardBorder),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: SizedBox(
            height: 56,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Icon(icon, size: 20, color: AppColors.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      label,
                      style: AppText.body.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (trailing != null)
                    Container(
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.mintLight,
                        borderRadius: BorderRadius.circular(AppRadius.small),
                      ),
                      child: Text(
                        trailing!,
                        style: AppText.link.copyWith(fontSize: 10),
                      ),
                    ),
                  Icon(Icons.chevron_right_rounded, color: AppColors.iconGrey),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SheetTitle extends StatelessWidget {
  const _SheetTitle(this.title, [this.subtitle]);

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: AppText.screenTitle),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(
            subtitle!,
            style: AppText.body.copyWith(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ],
    ),
  );
}

// ── Delivery address (edits the customer's profile) ──────────────────────────

/// Opens the delivery-address editor. [addressOnly] shows just the address
/// field (Home's "Delivering to"); otherwise name and phone are editable too.
Future<void> showAddressEditor(
  BuildContext context, {
  bool addressOnly = false,
}) => _showSheet(context, _AddressSheet(addressOnly: addressOnly));

class _AddressSheet extends StatefulWidget {
  const _AddressSheet({this.addressOnly = false});

  final bool addressOnly;

  @override
  State<_AddressSheet> createState() => _AddressSheetState();
}

class _AddressSheetState extends State<_AddressSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: (store.profile?['full_name'] ?? '').toString(),
  );
  late final _phone = TextEditingController(
    text: (store.profile?['phone'] ?? '').toString(),
  );
  late final _address = TextEditingController(
    text: (store.profile?['address'] ?? '').toString(),
  );
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final uid = db.auth.currentUser?.id;
    if (uid == null) return;
    setState(() => _saving = true);
    try {
      await db
          .from('profiles')
          .update({
            if (!widget.addressOnly) 'full_name': _name.text.trim(),
            if (!widget.addressOnly) 'phone': _phone.text.trim(),
            'address': _address.text.trim(),
          })
          .eq('id', uid);
      await store.load(silent: true);
      if (!mounted) return;
      Navigator.of(context).pop();
      toast(
        context,
        widget.addressOnly
            ? 'Delivery address saved'
            : 'Delivery details saved',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.screen,
        0,
        AppSpacing.screen,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _SheetTitle(
                'Delivery address',
                'Used to pre-fill checkout. You can still change it per order.',
              ),
              if (!widget.addressOnly) ...[
                AppTextField(
                  label: 'Full name',
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Enter your full name'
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
                  validator: validatePhone,
                ),
                const SizedBox(height: 16),
              ],
              AppTextField(
                label: 'Delivery address',
                controller: _address,
                hint: 'House, road, area, city',
                maxLines: 3,
                textCapitalization: TextCapitalization.words,
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Enter your delivery address'
                    : null,
              ),
              const SizedBox(height: 20),
              PrimaryButton(label: 'Save', loading: _saving, onPressed: _save),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Info sheets ──────────────────────────────────────────────────────────────

class _InfoSheet extends StatelessWidget {
  const _InfoSheet({required this.title, this.subtitle, required this.items});

  final String title;
  final String? subtitle;
  final List<(IconData, String, String)> items;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        0,
        AppSpacing.screen,
        28,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SheetTitle(title, subtitle),
          for (final (icon, heading, body) in items)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.button),
                border: Border.all(color: AppColors.cardBorder),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.mintLight,
                      borderRadius: BorderRadius.circular(AppRadius.small),
                    ),
                    child: Icon(icon, size: 18, color: AppColors.primary),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          heading,
                          style: AppText.body.copyWith(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          body,
                          style: AppText.body.copyWith(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                            height: 1.4,
                          ),
                        ),
                      ],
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

class _PaymentSheet extends StatelessWidget {
  const _PaymentSheet();

  @override
  Widget build(BuildContext context) => _InfoSheet(
    title: 'Payment methods',
    subtitle: 'Choose how to pay each time you place an order.',
    items: [
      (
        paymentIcon('bkash'),
        paymentLabel('bkash'),
        'Pay with bKash on the secure SSLCommerz page when you order.',
      ),
      (
        paymentIcon('bank'),
        paymentLabel('bank'),
        'Pay by Visa, Mastercard, Amex or internet banking when you order.',
      ),
      (
        paymentIcon('cod'),
        paymentLabel('cod'),
        'Pay in cash to the delivery person when your order arrives.',
      ),
    ],
  );
}

class _HelpSheet extends StatelessWidget {
  const _HelpSheet();

  @override
  Widget build(BuildContext context) => _InfoSheet(
    title: 'Help & support',
    items: [
      (
        Icons.local_shipping_outlined,
        'Delivery charge',
        'Delivery is ${taka(kDeliveryFee)}, and FREE for orders over '
            '${taka(kFreeDeliveryAbove)} (after discounts).',
      ),
      (
        Icons.cancel_outlined,
        'Cancelling an order',
        'You can cancel while an order is pending. Once the store confirms '
            'it, it can no longer be cancelled.',
      ),
      (
        Icons.add_shopping_cart_rounded,
        'Forgot something?',
        'Open the order in My orders and tap “Add products”. You can add '
            'items until the order is packed — the bill updates automatically.',
      ),
      (
        Icons.picture_as_pdf_outlined,
        'Invoices',
        'Your PDF invoice is available in My orders as soon as the store '
            'confirms the order.',
      ),
    ],
  );
}

class _AboutSheet extends StatelessWidget {
  const _AboutSheet();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        0,
        AppSpacing.screen,
        32,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AppLogo(full: true),
          const SizedBox(height: 16),
          Text(
            'Fresh groceries and everyday essentials, delivered across Dhaka. '
            'Track your orders live and download invoices any time.',
            textAlign: TextAlign.center,
            style: AppText.body.copyWith(
              fontSize: 13,
              color: AppColors.textSecondary,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 12),
          Text('Version 1.0.0', style: AppText.meta),
        ],
      ),
    );
  }
}
