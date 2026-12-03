// lib/widgets/round_icon_button.dart
//
// 40×40 rounded-square icon button (radius 14), white with a 1px border.
// Tap target is padded to 44×44 on touch devices. Optional accent dot (bell)
// or count badge (cart).

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class RoundIconButton extends StatelessWidget {
  const RoundIconButton({
    super.key,
    required this.icon,
    this.onPressed,
    this.tooltip,
    this.showDot = false,
    this.badgeCount = 0,
    this.iconSize = 20,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;

  /// 8px accent dot at the top-right (e.g. notifications bell).
  final bool showDot;

  /// Small accent count bubble (e.g. cart). Hidden when 0.
  final int badgeCount;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final touch = switch (Theme.of(context).platform) {
      TargetPlatform.android || TargetPlatform.iOS => true,
      _ => false,
    };
    final radius = BorderRadius.circular(AppRadius.roundButton);

    Widget button = Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: AppColors.roundButtonBorder),
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: onPressed,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(icon, size: iconSize, color: AppColors.textPrimary),
        ),
      ),
    );

    if (showDot || badgeCount > 0) {
      button = Stack(
        clipBehavior: Clip.none,
        children: [
          button,
          if (badgeCount > 0)
            Positioned(
              top: -5,
              right: -5,
              child: Container(
                constraints: const BoxConstraints(minWidth: 18),
                height: 18,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: AppColors.surface),
                ),
                child: Text(
                  badgeCount > 99 ? '99+' : '$badgeCount',
                  style: AppText.body.copyWith(
                    color: AppColors.onAccent,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            )
          else
            Positioned(
              top: 9,
              right: 10,
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.surface),
                ),
              ),
            ),
        ],
      );
    }

    button = SizedBox(
      width: touch ? 44 : 40,
      height: touch ? 44 : 40,
      child: Center(child: button),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}
