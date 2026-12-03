// lib/theme/theme_controller.dart
//
// The Light / Dark / System choice, saved on this device.

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeController extends ChangeNotifier {
  static const _key = 'theme_mode';

  ThemeMode _mode = ThemeMode.system;
  ThemeMode get mode => _mode;

  /// Whether to show the dark palette on a phone set to [platform].
  bool isDark(Brightness platform) => switch (_mode) {
    ThemeMode.light => false,
    ThemeMode.dark => true,
    ThemeMode.system => platform == Brightness.dark,
  };

  Future<void> restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_key);
      _mode = ThemeMode.values.asNameMap()[saved] ?? ThemeMode.system;
      notifyListeners();
    } catch (e) {
      debugPrint('[theme] restore failed: $e');
    }
  }

  Future<void> setMode(ThemeMode mode) async {
    if (mode == _mode) return;
    _mode = mode;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, mode.name);
    } catch (e) {
      debugPrint('[theme] save failed: $e');
    }
  }
}

final themeController = ThemeController();
