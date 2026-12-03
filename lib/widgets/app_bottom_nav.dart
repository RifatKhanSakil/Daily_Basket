// lib/widgets/app_bottom_nav.dart
//
// White 95% bar with a 1px top border; 4 items: Home, Categories, Cart,
// Account (+ "Monthly" once the customer has an approved ration). Active item: icon inside a mintLight rounded-12 pill, primary
// color. Inactive: iconGrey. Label 9 w700. Cart shows an accent count badge.

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

enum AppTab { home, categories, cart, ration, account }

class AppBottomNav extends StatelessWidget {
  const AppBottomNav({
    super.key,
    required this.current,
    required this.onSelect,
    this.cartCount = 0,
    this.showRation = false,
  });

  final AppTab current;
  final ValueChanged<AppTab> onSelect;
  final int cartCount;

  /// Adds the Daily Basket Monthly tab (approved ration).
  final bool showRation;

  static const _items = [
    (AppTab.home, Icons.home_outlined, Icons.home_rounded, 'Home'),
    (
      AppTab.categories,
      Icons.grid_view_outlined,
      Icons.grid_view_rounded,
      'Categories',
    ),
    (
      AppTab.cart,
      Icons.shopping_bag_outlined,
      Icons.shopping_bag_rounded,
      'Cart',
    ),
    (
      AppTab.ration,
      Icons.calendar_month_outlined,
      Icons.calendar_month_rounded,
      'Monthly',
    ),
    (
      AppTab.account,
      Icons.person_outline_rounded,
      Icons.person_rounded,
      'Account',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.95),
        border: Border(top: BorderSide(color: AppColors.roundButtonBorder)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            children: [
              for (final (tab, icon, activeIcon, label) in _items)
                if (tab != AppTab.ration || showRation)
                  Expanded(
                    child: _NavItem(
                      icon: current == tab ? activeIcon : icon,
                      label: label,
                      active: current == tab,
                      badge: tab == AppTab.cart ? cartCount : 0,
                      onTap: () => onSelect(tab),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.badge,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.primary : AppColors.iconGrey;
    return Semantics(
      selected: active,
      button: true,
      label: badge > 0 ? '$label, $badge items' : label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 48,
                  height: 30,
                  decoration: BoxDecoration(
                    color: active ? AppColors.mintLight : Colors.transparent,
                    borderRadius: BorderRadius.circular(AppRadius.small),
                  ),
                  child: Icon(icon, size: 21, color: color),
                ),
                if (badge > 0)
                  Positioned(
                    top: -4,
                    right: 4,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 16),
                      height: 16,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.accent,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.surface),
                      ),
                      child: Text(
                        badge > 99 ? '99+' : '$badge',
                        style: AppText.body.copyWith(
                          color: AppColors.onAccent,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: AppText.body.copyWith(
                fontSize: 9,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
