// lib/customer/occasion_offer.dart
//
// The live occasional discount, shown to customers with festive artwork
// (lib/occasion_art.dart):
//  - OccasionBanner: on Home for everyone, signed in or not.
//  - showOccasionPopup: the pop-up a customer sees after signing in (and
//    when a signed-in customer opens the app), once per offer.

import 'package:flutter/material.dart';

import '../common.dart';
import '../occasion_art.dart';
import '../theme/app_theme.dart';

String _offerTitle(RowMap promo) =>
    (promo['title'] ?? 'Special offer').toString().trim();

/// Start date of an offer that has not started yet (shown as "Coming
/// soon" during its preview week), else null.
DateTime? _startsLater(RowMap promo) {
  final s = asDate(promo['starts_at']);
  return (s != null && DateTime.now().isBefore(s)) ? s.toLocal() : null;
}

String? _untilText(RowMap promo) {
  if (_startsLater(promo) case final s?) return 'Starts ${fmtDate(s)}';
  final end = asDate(promo['ends_at']);
  return end == null ? null : 'Offer ends ${fmtDate(end.toLocal())}';
}

/// Percent of [promo] itself (also right for an upcoming offer).
double offerPercent(RowMap promo) => asDouble(promo['flat_discount_percent']);

/// Home-page banner for the live occasional discount.
class OccasionBanner extends StatelessWidget {
  const OccasionBanner({
    super.key,
    required this.promo,
    required this.percent,
    this.onTap,
  });

  final RowMap promo;
  final double percent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final occasion = occasionFor(_offerTitle(promo));
    final style = OccasionStyle.of(occasion);
    final until = _untilText(promo);
    final soon = _startsLater(promo) != null;
    return Semantics(
      button: onTap != null,
      label:
          '${soon ? 'Coming soon: ' : ''}${_offerTitle(promo)}: '
          '${pct(percent)}% off your whole order. ${until ?? ''}. '
          'Tap for details.',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.banner),
        child: SizedBox(
          height: 178,
          child: Stack(
            fit: StackFit.expand,
            children: [
              OccasionArt(occasion: occasion),
              // Keeps the words readable over the artwork.
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      style.colors.first.withValues(alpha: 0.85),
                      style.colors.first.withValues(alpha: 0),
                    ],
                    stops: const [0.35, 0.7],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 12, 16),
                child: LayoutBuilder(
                  builder: (context, c) => ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: c.maxWidth * 0.62),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          soon ? 'COMING SOON' : style.greeting,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.body.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                            color: style.accent,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _offerTitle(promo),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.body.copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: style.onColor,
                          ),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '${pct(percent)}% OFF',
                            style: AppText.body.copyWith(
                              fontSize: 40,
                              height: 1.15,
                              fontWeight: FontWeight.w900,
                              color: style.accent,
                            ),
                          ),
                        ),
                        Text(
                          until ?? 'On your whole order',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.body.copyWith(
                            fontSize: 11,
                            color: style.onColor.withValues(alpha: 0.85),
                          ),
                        ),
                        const Spacer(),
                        Material(
                          color: style.accent,
                          borderRadius: BorderRadius.circular(99),
                          child: InkWell(
                            onTap: onTap,
                            borderRadius: BorderRadius.circular(99),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 7,
                              ),
                              child: Text(
                                'View offer',
                                style: AppText.body.copyWith(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color:
                                      ThemeData.estimateBrightnessForColor(
                                            style.accent,
                                          ) ==
                                          Brightness.dark
                                      ? Colors.white
                                      : const Color(0xFF1B1B1B),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(onTap: onTap),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Festive pop-up for the live occasional discount.
/// [onShop] runs when the customer taps "Shop now".
Future<void> showOccasionPopup(
  BuildContext context, {
  required RowMap promo,
  required double percent,
  VoidCallback? onShop,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close offer',
    barrierColor: Colors.black.withValues(alpha: 0.6),
    transitionDuration: const Duration(milliseconds: 450),
    pageBuilder: (context, _, _) =>
        _OccasionPopup(promo: promo, percent: percent, onShop: onShop),
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeIn,
      );
      return FadeTransition(
        opacity: animation,
        child: ScaleTransition(scale: curved, child: child),
      );
    },
  );
}

class _OccasionPopup extends StatelessWidget {
  const _OccasionPopup({
    required this.promo,
    required this.percent,
    this.onShop,
  });

  final RowMap promo;
  final double percent;
  final VoidCallback? onShop;

  @override
  Widget build(BuildContext context) {
    final occasion = occasionFor(_offerTitle(promo));
    final style = OccasionStyle.of(occasion);
    final until = _untilText(promo);
    final soon = _startsLater(promo);
    final dark = style.colors.first;

    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Material(
              color: AppColors.surface,
              elevation: 24,
              borderRadius: BorderRadius.circular(28),
              clipBehavior: Clip.antiAlias,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: 220,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          OccasionArt(occasion: occasion),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  dark.withValues(alpha: 0.8),
                                  dark.withValues(alpha: 0),
                                ],
                                stops: const [0.3, 0.65],
                              ),
                            ),
                          ),
                          Positioned(
                            left: 22,
                            bottom: 22,
                            right: 130,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (style.localGreeting != null)
                                  Text(
                                    style.localGreeting!,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: style.accent,
                                    ),
                                  ),
                                Text(
                                  style.greeting,
                                  style: AppText.body.copyWith(
                                    fontSize: 24,
                                    height: 1.15,
                                    fontWeight: FontWeight.w900,
                                    color: style.onColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Positioned(
                            top: 10,
                            right: 10,
                            child: Material(
                              color: Colors.black.withValues(alpha: 0.35),
                              shape: const CircleBorder(),
                              child: IconButton(
                                tooltip: 'Close',
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(
                                  Icons.close_rounded,
                                  color: Colors.white,
                                ),
                                onPressed: () => Navigator.of(context).pop(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                      child: Column(
                        children: [
                          Text(
                            _offerTitle(promo).toUpperCase(),
                            textAlign: TextAlign.center,
                            style: AppText.body.copyWith(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.4,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          if (soon != null) ...[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: style.accent.withValues(alpha: 0.25),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                'COMING SOON',
                                style: AppText.body.copyWith(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.2,
                                  color: AppColors.isDark
                                      ? style.accent
                                      : style.deep,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 4),
                          ShaderMask(
                            blendMode: BlendMode.srcIn,
                            shaderCallback: (r) => LinearGradient(
                              colors: AppColors.isDark
                                  ? [style.accent, style.accent]
                                  : style.strong == null
                                  ? style.colors
                                  : [style.deep, style.accent],
                            ).createShader(r),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '${pct(percent)}% OFF',
                                style: AppText.body.copyWith(
                                  fontSize: 56,
                                  height: 1.1,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                          Text(
                            'on your whole order',
                            style: AppText.body.copyWith(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            soon != null
                                ? 'Starts ${fmtDate(soon)}. From then it is '
                                      'applied automatically at checkout — no '
                                      'code needed.'
                                : 'Applied automatically at checkout — no '
                                      'code needed.'
                                      '${until == null ? '' : '\n$until.'}',
                            textAlign: TextAlign.center,
                            style: AppText.body.copyWith(
                              fontSize: 12,
                              height: 1.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 18),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: style.deep,
                              foregroundColor: Colors.white,
                              minimumSize: const Size.fromHeight(50),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed: () {
                              Navigator.of(context).pop();
                              onShop?.call();
                            },
                            icon: const Icon(Icons.shopping_basket_outlined),
                            label: const Text('Shop now'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: const Text('Maybe later'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
