// lib/widgets/user_avatar.dart
//
// Round profile picture; the person's initials (or a person icon) while there
// is no photo or it can't load.

import 'package:flutter/material.dart';

import '../profile_fields.dart';
import '../theme/app_theme.dart';

class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, this.url, this.name, this.size = 64});

  final String? url;
  final String? name;
  final double size;

  Widget _fallback() {
    final initials = profileInitials(name);
    return Container(
      color: AppColors.mint,
      alignment: Alignment.center,
      child: initials.isEmpty
          ? Icon(
              Icons.person_outline_rounded,
              size: size * 0.5,
              color: AppColors.primary,
            )
          : Text(
              initials,
              style: AppText.display.copyWith(
                fontSize: size * 0.36,
                color: AppColors.primary,
              ),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final u = url;
    return SizedBox(
      width: size,
      height: size,
      child: ClipOval(
        child: u == null || u.isEmpty
            ? _fallback()
            : Image.network(
                u,
                fit: BoxFit.cover,
                loadingBuilder: (context, child, progress) =>
                    progress == null ? child : _fallback(),
                errorBuilder: (_, _, _) => _fallback(),
              ),
      ),
    );
  }
}
