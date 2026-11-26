// lib/widgets/app_logo.dart
//
// Logo asset (rounded 15px) + "Daily Basket" (display, primary).
// Compact: 36px / 17pt. Full: 48px / 21pt + tagline
// "FRESH CHOICES. HAPPY LIVING." (9 w600, +0.7, brandGreen).

import 'package:flutter/material.dart';

import '../common.dart' show kLogoAsset;
import '../theme/app_theme.dart';

class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.full = false});

  final bool full;

  @override
  Widget build(BuildContext context) {
    final size = full ? 48.0 : 36.0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(15 * size / 48),
          child: Image.asset(
            kLogoAsset,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Container(
              width: size,
              height: size,
              color: AppColors.mint,
              child: const Icon(
                Icons.shopping_basket_outlined,
                color: AppColors.primary,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Daily Basket',
              style: AppText.logo.copyWith(fontSize: full ? 21 : 17),
            ),
            if (full)
              Text(
                'FRESH CHOICES. HAPPY LIVING.',
                style: AppText.body.copyWith(
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.7,
                  color: AppColors.brandGreen,
                ),
              ),
          ],
        ),
      ],
    );
  }
}
