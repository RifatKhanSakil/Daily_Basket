// lib/widgets/appearance.dart
//
// The Light / Dark / System picker: a menu row for customers (Account) and an
// app-bar button for the staff dashboards.

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/theme_controller.dart';

String themeModeLabel(ThemeMode mode) => switch (mode) {
  ThemeMode.system => 'System',
  ThemeMode.light => 'Light',
  ThemeMode.dark => 'Dark',
};

IconData _icon(ThemeMode mode) => switch (mode) {
  ThemeMode.system => Icons.brightness_auto_outlined,
  ThemeMode.light => Icons.light_mode_outlined,
  ThemeMode.dark => Icons.dark_mode_outlined,
};

Future<void> showAppearanceSheet(BuildContext context) => showModalBottomSheet(
  context: context,
  showDragHandle: true,
  useSafeArea: true,
  isScrollControlled: true,
  builder: (_) => const _AppearanceSheet(),
);

class AppearanceButton extends StatelessWidget {
  const AppearanceButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Appearance',
    icon: const Icon(Icons.dark_mode_outlined),
    onPressed: () => showAppearanceSheet(context),
  );
}

class _AppearanceSheet extends StatelessWidget {
  const _AppearanceSheet();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: themeController,
    builder: (context, _) => SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
            child: Text('Appearance', style: AppText.screenTitle),
          ),
          const SizedBox(height: 8),
          for (final mode in ThemeMode.values)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.screen,
              ),
              leading: Icon(_icon(mode)),
              title: Text(themeModeLabel(mode)),
              subtitle: mode == ThemeMode.system
                  ? const Text('Same as your phone')
                  : null,
              selected: themeController.mode == mode,
              trailing: themeController.mode == mode
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () {
                themeController.setMode(mode);
                Navigator.of(context).pop();
              },
            ),
        ],
      ),
    ),
  );
}
