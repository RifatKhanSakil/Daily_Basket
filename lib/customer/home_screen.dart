// lib/customer/home_screen.dart
//
// Customer Home (spec §3.1): greeting + logo header, delivery location,
// search, festive occasion banner (only while an admin promotion is live,
// also for guests), promo banner, Shop by category, Best Sellers, Fresh
// Arrivals, Special Offers.

import 'package:flutter/material.dart';

import '../common.dart';
import '../customer_storefront.dart'
    show cart, ensureSignedIn, lineFor, productAvailable;
import '../theme/app_theme.dart';
import '../widgets/widgets.dart';
import 'account_screen.dart' show showAddressEditor;
import 'occasion_offer.dart';
import '../ration.dart';
import 'product_grid.dart';
import 'ration_screen.dart' show RationBadge;
import 'store_controller.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onOpenCategory,
    required this.onOpenAccount,
    required this.onOpenOrders,
    required this.onSignIn,
    required this.onOpenRation,
  });

  /// Opens the category listing; null = all categories.
  final void Function(String? categoryId) onOpenCategory;
  final VoidCallback onOpenAccount;
  final VoidCallback onOpenOrders;
  final VoidCallback onSignIn;

  /// Daily Basket Monthly: the Monthly tab, or the application page.
  final VoidCallback onOpenRation;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    store.start();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String get _greeting => greetingFor(DateTime.now());

  /// "Delivering to": guests sign in first, then everyone can set or change
  /// their delivery address.
  Future<void> _editAddress() async {
    // The Navigator survives the guest → signed-in rebuild of this screen,
    // so open the editor from its context.
    final nav = Navigator.of(context);
    if (db.auth.currentUser == null) {
      if (!await ensureSignedIn(context)) return;
      await store.load(silent: true); // make sure the profile is loaded
    }
    if (!nav.mounted) return;
    await showAddressEditor(nav.context, addressOnly: true);
  }

  List<RowMap> get _searchResults {
    final q = _search.text.trim().toLowerCase();
    return store.products.where((p) {
      // Matches any level: "chilli", "Fresh Vegetables", "Food"…
      final cat = store.tree
          .pathLabel(p['category_id'])
          .toString()
          .toLowerCase();
      return (p['name'] ?? '').toString().toLowerCase().contains(q) ||
          (p['description'] ?? '').toString().toLowerCase().contains(q) ||
          cat.contains(q);
    }).toList();
  }

  /// Available products first, so sections lead with what can be bought.
  List<RowMap> get _sellable => [
    ...store.products.where(productAvailable),
    ...store.products.where((p) => !productAvailable(p)),
  ];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([store, cart, _search]),
      builder: (context, _) {
        final Widget body;
        if (store.loading && store.products.isEmpty) {
          body = const Center(child: CircularProgressIndicator());
        } else if (store.error != null && store.products.isEmpty) {
          body = ErrorView(message: store.error!, onRetry: store.load);
        } else {
          body = RefreshIndicator(
            color: AppColors.primary,
            onRefresh: () => store.load(silent: true),
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: _slivers(context),
            ),
          );
        }
        return Scaffold(body: SafeArea(bottom: false, child: body));
      },
    );
  }

  List<Widget> _slivers(BuildContext context) {
    final searching = _search.text.trim().isNotEmpty;
    final sellable = _sellable;
    final newest = [...store.products]
      ..sort(
        (a, b) => (b['created_at'] ?? '').toString().compareTo(
          (a['created_at'] ?? '').toString(),
        ),
      );
    final offers = sellable
        .where((p) => lineFor(p, 1).discountPercent > 0)
        .toList();

    const gap = SliverToBoxAdapter(child: SizedBox(height: AppSpacing.section));

    return [
      SliverToBoxAdapter(child: _header()),
      if (cart.appendTarget != null)
        SliverToBoxAdapter(child: _appendBanner(cart.appendTarget!)),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screen,
            4,
            AppSpacing.screen,
            0,
          ),
          child: AppSearchBar(controller: _search),
        ),
      ),
      if (searching) ...[
        const SliverToBoxAdapter(child: SizedBox(height: 20)),
        SliverToBoxAdapter(
          child: SectionHeader(
            title: 'Search results (${_searchResults.length})',
          ),
        ),
        if (_searchResults.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                'No products match “${_search.text.trim()}”.',
                textAlign: TextAlign.center,
                style: AppText.body.copyWith(color: AppColors.textSecondary),
              ),
            ),
          )
        else
          SliverProductGrid(products: _searchResults),
      ] else ...[
        if (store.shownPromo case final offer?)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screen,
                20,
                AppSpacing.screen,
                0,
              ),
              child: OccasionBanner(
                promo: offer,
                percent: offerPercent(offer),
                onTap: () => showOccasionPopup(
                  context,
                  promo: offer,
                  percent: offerPercent(offer),
                  onShop: () => widget.onOpenCategory(null),
                ),
              ),
            ),
          ),
        SliverToBoxAdapter(child: _promoBanner()),
        SliverToBoxAdapter(child: _rationBanner()),
        if (store.categories.isNotEmpty) ...[
          gap,
          SliverToBoxAdapter(
            child: SectionHeader(
              title: 'Shop by category',
              onSeeAll: () => widget.onOpenCategory(null),
            ),
          ),
          _categoryGrid(),
        ],
        if (store.products.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                'Products are on their way — please check back soon.',
                textAlign: TextAlign.center,
                style: AppText.body.copyWith(color: AppColors.textSecondary),
              ),
            ),
          )
        else ...[
          gap,
          SliverToBoxAdapter(
            child: SectionHeader(
              title: 'Best Sellers',
              onSeeAll: () => widget.onOpenCategory(null),
            ),
          ),
          SliverProductGrid(products: sellable.take(4).toList()),
          gap,
          const SliverToBoxAdapter(
            child: SectionHeader(title: 'Fresh Arrivals'),
          ),
          SliverToBoxAdapter(child: _freshArrivals(newest.take(8).toList())),
          if (offers.isNotEmpty) ...[
            gap,
            const SliverToBoxAdapter(
              child: SectionHeader(title: 'Special Offers'),
            ),
            SliverProductGrid(products: offers),
          ],
        ],
      ],
      // Breathing room above the bottom navigation.
      const SliverToBoxAdapter(child: SizedBox(height: 32)),
    ];
  }

  // ── 1. Header ──────────────────────────────────────────────────────────────

  Widget _header() {
    final signedIn = db.auth.currentUser != null;
    final name = store.firstName;
    final address = (store.profile?['address'] ?? '').toString().trim();

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        20,
        AppSpacing.screen,
        12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name == null ? '$_greeting!' : '$_greeting, $name!',
                      overflow: TextOverflow.ellipsis,
                      style: AppText.body.copyWith(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textGreeting,
                      ),
                    ),
                    const SizedBox(height: 6),
                    // "Ration" pill beside the logo while a monthly ration is active.
                    Row(
                      children: [
                        const Flexible(child: AppLogo()),
                        if (store.hasActiveRation) ...[
                          const SizedBox(width: 8),
                          const RationBadge(),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              RoundIconButton(
                icon: Icons.notifications_none_rounded,
                tooltip: signedIn ? 'Order updates' : 'Sign in for updates',
                showDot: store.activeOrders > 0,
                onPressed: signedIn ? widget.onOpenOrders : widget.onSignIn,
              ),
              const SizedBox(width: 8),
              if (signedIn)
                Semantics(
                  button: true,
                  label: 'Account',
                  child: InkWell(
                    onTap: widget.onOpenAccount,
                    customBorder: const CircleBorder(),
                    child: CircleAvatar(
                      radius: 20,
                      backgroundColor: AppColors.mint,
                      child: Icon(
                        Icons.person_outline_rounded,
                        color: AppColors.primary,
                        size: 21,
                      ),
                    ),
                  ),
                )
              else
                _SignInButton(onPressed: widget.onSignIn),
            ],
          ),
          const SizedBox(height: 12),
          InkWell(
            onTap: _editAddress,
            borderRadius: BorderRadius.circular(AppRadius.small),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: AppColors.butterLight,
                      borderRadius: BorderRadius.circular(AppRadius.small),
                    ),
                    child: Icon(
                      Icons.location_on_outlined,
                      size: 17,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Delivering to', style: AppText.meta),
                        Text(
                          address.isEmpty ? 'Set Address' : address,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.body.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: address.isEmpty ? AppColors.primary : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 14,
                    color: AppColors.textPrimary,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _appendBanner(RowMap target) => Container(
    margin: const EdgeInsets.fromLTRB(
      AppSpacing.screen,
      0,
      AppSpacing.screen,
      12,
    ),
    padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
    decoration: BoxDecoration(
      color: AppColors.mintLight,
      borderRadius: BorderRadius.circular(AppRadius.button),
    ),
    child: Row(
      children: [
        Icon(Icons.add_shopping_cart_rounded, color: AppColors.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'Adding products to ${invoiceNumber(target)}',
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

  // ── 3. Promo banner ───────────────────────────────────────────────────────

  /// "Daily Basket Monthly" card: apply, or see the current ration.
  Widget _rationBanner() {
    final sub = store.ration;
    final status = sub == null ? null : rationStatusOf(sub);
    final String title;
    final String subtitle;
    if (status == 'active') {
      title = 'Your monthly ration';
      subtitle = '${rationDaysLeft(sub!)} days left · tap to view';
    } else if (status == 'pending_approval') {
      title = 'Ration waiting for approval';
      subtitle = 'Payment received · tap to view';
    } else if (status == 'awaiting_payment') {
      title = 'Ration confirmed: pay now';
      subtitle = 'Pay the month with bKash · tap to continue';
    } else if (status == 'pending_review') {
      title = 'Ration application sent';
      subtitle = 'The Admin is reviewing it · tap to view';
    } else {
      title = 'Daily Basket Monthly';
      subtitle =
          'Milk, oil, salt, sugar, vegetables, meat & fish — every month';
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        16,
        AppSpacing.screen,
        0,
      ),
      child: Material(
        color: AppColors.mintLight,
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.card),
          onTap: widget.onOpenRation,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.primaryFill,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.calendar_month_rounded,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: AppText.body.copyWith(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(subtitle, style: AppText.meta),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: AppColors.primary),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _promoBanner() {
    void shopNow() => widget.onOpenCategory(
      (store.tree.findByName('Fresh Vegetables') ??
              store.categoryMatching('veg'))?['id']
          as String?,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        20,
        AppSpacing.screen,
        0,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.banner),
        child: Container(
          color: AppColors.primaryFill,
          constraints: const BoxConstraints(minHeight: 190),
          child: Stack(
            children: [
              Positioned.fill(
                child: FractionallySizedBox(
                  alignment: Alignment.centerRight,
                  widthFactor: 0.42,
                  child: ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (rect) => const LinearGradient(
                      colors: [Colors.transparent, Colors.black],
                      stops: [0, 0.35],
                    ).createShader(rect),
                    child: NetImage(
                      AppImages.homeBanner,
                      background: AppColors.primaryFill,
                      fallbackIcon: Icons.eco_outlined,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.accent,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        'FREE DELIVERY',
                        style: AppText.body.copyWith(
                          color: AppColors.onAccent,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 205),
                      child: Text(
                        'Freshness at Your Doorstep',
                        style: AppText.bannerTitle,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 205),
                      child: Text(
                        'Shop fresh groceries and everyday essentials.\n'
                        'Free delivery over ${taka(kFreeDeliveryAbove)}.',
                        style: AppText.body.copyWith(
                          fontSize: 11,
                          height: 1.8,
                          color: Colors.white.withValues(alpha: 0.75),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Material(
                      color: AppColors.accent,
                      borderRadius: BorderRadius.circular(AppRadius.small),
                      child: InkWell(
                        onTap: shopNow,
                        borderRadius: BorderRadius.circular(AppRadius.small),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          child: Text(
                            'Shop Now',
                            style: AppText.body.copyWith(
                              color: AppColors.onAccent,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── 4. Shop by category ───────────────────────────────────────────────────

  Widget _categoryGrid() {
    // Main groups (Food, Baby Food & Care, …); flat lists show all of them.
    final cats = store.tree.topLevel.take(8).toList();
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
      sliver: SliverLayoutBuilder(
        builder: (context, c) {
          final w = (c.crossAxisExtent - 3 * AppSpacing.grid) / 4;
          final ts = MediaQuery.textScalerOf(context).scale(1);
          return SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              crossAxisSpacing: AppSpacing.grid,
              mainAxisSpacing: 20,
              mainAxisExtent: w + 8 + 28 * ts,
            ),
            itemCount: cats.length,
            itemBuilder: (context, i) => CategoryTile.named(
              (cats[i]['name'] ?? '').toString(),
              onTap: () => widget.onOpenCategory(cats[i]['id'] as String),
            ),
          );
        },
      ),
    );
  }

  // ── 7. Fresh Arrivals ─────────────────────────────────────────────────────

  Widget _freshArrivals(List<RowMap> items) {
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth * 0.44;
        return SizedBox(
          height: productCardHeight(context, w) + 12,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screen,
              0,
              AppSpacing.screen,
              12,
            ),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.grid),
            itemBuilder: (context, i) =>
                SizedBox(width: w, child: productCardFor(context, items[i])),
          ),
        );
      },
    );
  }
}

class _SignInButton extends StatelessWidget {
  const _SignInButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.small);
    return Material(
      color: AppColors.primaryFill,
      borderRadius: radius,
      child: InkWell(
        onTap: onPressed,
        borderRadius: radius,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          child: Text(
            'Sign In',
            style: AppText.body.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}
