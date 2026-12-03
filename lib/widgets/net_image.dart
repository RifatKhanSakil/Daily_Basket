// lib/widgets/net_image.dart
//
// Network image with a tinted placeholder while loading and an icon fallback
// when the URL is empty or fails (spec §4).

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class NetImage extends StatelessWidget {
  const NetImage(
    this.url, {
    super.key,
    this.fit = BoxFit.cover,
    this.background,
    this.fallbackIcon = Icons.shopping_basket_outlined,
    this.iconSize = 28,
  });

  final String? url;
  final BoxFit fit;

  /// Defaults to [AppColors.productImageBg].
  final Color? background;
  final IconData fallbackIcon;
  final double iconSize;

  Color get _background => background ?? AppColors.productImageBg;

  Widget _fallback() => ColoredBox(
    color: _background,
    child: Center(
      child: Icon(fallbackIcon, size: iconSize, color: AppColors.iconGrey),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final u = url;
    if (u == null || u.isEmpty) return _fallback();
    return Image.network(
      u,
      fit: fit,
      width: double.infinity,
      height: double.infinity,
      loadingBuilder: (context, child, progress) => progress == null
          ? child
          : ColoredBox(color: _background, child: const SizedBox.expand()),
      errorBuilder: (_, _, _) => _fallback(),
    );
  }
}
