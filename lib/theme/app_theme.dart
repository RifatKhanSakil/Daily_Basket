// lib/theme/app_theme.dart
//
// Daily Basket design tokens, taken from the Figma Make prototype.
// See design/DESIGN_SPEC.md for how each token is used.

// Requires: flutter pub add google_fonts

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

abstract final class AppColors {
  /// Which palette the getters below return. Set only by [DailyBasketApp],
  /// which then rebuilds every widget.
  static bool isDark = false;

  static Color _pick(Color light, Color dark) => isDark ? dark : light;

  /// Green *behind* white text (buttons, banners, selected chips). [primary]
  /// is the green for text and icons, lighter in dark mode.
  static Color get primaryFill =>
      _pick(const Color(0xFF00695C), const Color(0xFF00796B));

  /// Text on the yellow [accent], which is the same in both modes.
  static const onAccent = Color(0xFF222222);

  // Status colors for text and icons, and the tinted boxes behind them.
  static Color get success =>
      _pick(const Color(0xFF2E7D32), const Color(0xFF81C784));
  static Color get successBg =>
      _pick(const Color(0xFFE3F4EA), const Color(0xFF1C3626));
  static Color get warning =>
      _pick(const Color(0xFFB26A00), const Color(0xFFFFB74D));
  static Color get warningStrong =>
      _pick(const Color(0xFFE65100), const Color(0xFFFF9E66));
  static Color get warningBg =>
      _pick(const Color(0xFFFFF3E0), const Color(0xFF3B2C15));
  static Color get danger =>
      _pick(const Color(0xFFC62828), const Color(0xFFFF8A80));
  static Color get dangerBg =>
      _pick(const Color(0xFFFFE9E7), const Color(0xFF40201F));
  static Color get info =>
      _pick(const Color(0xFF1565C0), const Color(0xFF90CAF9));
  static Color get infoBg =>
      _pick(const Color(0xFFE3EEFF), const Color(0xFF1B2C45));
  static Color get neutralBg =>
      _pick(const Color(0xFFEFEFEF), const Color(0xFF2C322E));

  static Color get primary =>
      _pick(const Color(0xFF00695C), const Color(0xFF5CC8B4));
  static Color get primaryDark =>
      _pick(const Color(0xFF00574C), const Color(0xFF00695C));
  static const accent = Color(0xFFFFC928);
  static Color get brandGreen =>
      _pick(const Color(0xFF168A50), const Color(0xFF5CCB8C));

  static Color get background =>
      _pick(const Color(0xFFFFFDF5), const Color(0xFF121613));

  /// Page color outside the centered app column (wide windows / Chrome).
  static Color get pageBackdrop =>
      _pick(const Color(0xFFEDF2EE), const Color(0xFF0A0D0B));
  static Color get surface =>
      _pick(const Color(0xFFFFFFFF), const Color(0xFF1C221E));

  static Color get textPrimary =>
      _pick(const Color(0xFF222222), const Color(0xFFECEFEA));
  static Color get textSecondary =>
      _pick(const Color(0xFF707070), const Color(0xFFB3BAB4));
  static Color get textMuted =>
      _pick(const Color(0xFF888888), const Color(0xFF9AA29C));
  static Color get textHint =>
      _pick(const Color(0xFF999999), const Color(0xFF858D87));
  static Color get iconGrey =>
      _pick(const Color(0xFF8B8B8B), const Color(0xFF959D97));

  static Color get border =>
      _pick(const Color(0xFFE6E2D7), const Color(0xFF333B35));
  static Color get roundButtonBorder =>
      _pick(const Color(0xFFE8E4D9), const Color(0xFF333B35));
  static Color get inputBorder =>
      _pick(const Color(0xFFDEDACF), const Color(0xFF3C453F));
  static Color get inputHint =>
      _pick(const Color(0xFFAAAAAA), const Color(0xFF7C857F));
  static Color get borderCard =>
      _pick(const Color(0xFFEEEADF), const Color(0xFF2E352F));
  static Color get divider =>
      _pick(const Color(0xFFE5E1D4), const Color(0xFF2E352F));

  static Color get mintLight =>
      _pick(const Color(0xFFE2F1E7), const Color(0xFF1E3A2E));
  static Color get mint =>
      _pick(const Color(0xFFDDEEE6), const Color(0xFF213F32));
  static Color get categoryTile =>
      _pick(const Color(0xFFE7F2EA), const Color(0xFF1F342A));
  static Color get productImageBg =>
      _pick(const Color(0xFFF4F2EB), const Color(0xFF262C28));
  static Color get butterLight =>
      _pick(const Color(0xFFFFF4C9), const Color(0xFF3A3318));
  static Color get promoYellow =>
      _pick(const Color(0xFFFFF0B8), const Color(0xFF3F3715));
  static Color get promoBrown =>
      _pick(const Color(0xFF8A6900), const Color(0xFFF2CF63));
  static Color get promoBrownText =>
      _pick(const Color(0xFF6E5B20), const Color(0xFFDCC98A));

  // Neutral text shades used by specific components (spec §1/§3).
  static Color get textLabel => _pick(
    const Color(0xFF444444),
    const Color(0xFFD0D5D0),
  ); // field labels, category labels
  static Color get textGreeting => _pick(
    const Color(0xFF555555),
    const Color(0xFFC0C6C1),
  ); // "Good morning, …"
  static Color get textBody => _pick(
    const Color(0xFF666666),
    const Color(0xFFB0B7B1),
  ); // auth footer copy
  static Color get iconToggle => _pick(
    const Color(0xFF777777),
    const Color(0xFF9FA7A1),
  ); // password eye, empty-state copy

  static Color get authHero => _pick(
    const Color(0xFFDCEFE4),
    const Color(0xFF213A2F),
  ); // auth hero image frame
  static Color get heroText => _pick(
    const Color(0xFF39645A),
    const Color(0xFFA8D5C8),
  ); // listing hero subtitle
  static Color get cardBorder => _pick(
    const Color(0xFFEBE7DC),
    const Color(0xFF2F3630),
  ); // cart items, account rows
  static Color get quickChip => _pick(
    const Color(0xFFEDF6F0),
    const Color(0xFF1F332B),
  ); // listing quick-filter chips
  static const google = Color(0xFF4285F4); // Google "G"
  static const imageScrim = Color(0x8C222222); // "Out of stock" overlay
}

abstract final class AppRadius {
  static const roundButton = 14.0; // 40x40 icon buttons (rounded square)
  static const button = 16.0;
  static const small = 12.0;
  static const card = 20.0;
  static const image = 16.0;
  static const category = 22.0;
  static const banner = 26.0;
}

abstract final class AppSpacing {
  static const maxContentWidth = 520.0; // .app-shell max-width
  static const screen = 20.0;
  static const section = 28.0;
  static const grid = 12.0;
}

abstract final class AppShadows {
  static const search = [
    BoxShadow(color: Color(0x09222222), blurRadius: 18, offset: Offset(0, 4)),
  ];
  static const card = [
    BoxShadow(color: Color(0x0D204A3A), blurRadius: 20, offset: Offset(0, 6)),
  ];
  static const summary = [
    BoxShadow(color: Color(0x0F003C2D), blurRadius: 30, offset: Offset(0, 8)),
  ];
}

/// Fonts from Figma Make's index.css:
///   display (headings, logo, titles) = Manrope 600/700/800
///   body (everything else)           = DM Sans 400/500/600/700
abstract final class AppText {
  static TextStyle get display => GoogleFonts.manrope(
    fontWeight: FontWeight.w800,
    color: AppColors.textPrimary,
  );

  static TextStyle get body => GoogleFonts.dmSans(color: AppColors.textPrimary);

  static TextStyle get authTitle =>
      display.copyWith(fontSize: 28, letterSpacing: -1.1);
  static TextStyle get bannerTitle => display.copyWith(
    fontSize: 25,
    height: 1.08,
    letterSpacing: -1.0,
    color: Colors.white,
  );
  static TextStyle get screenTitle =>
      display.copyWith(fontSize: 20, letterSpacing: -0.6);
  static TextStyle get sectionTitle =>
      display.copyWith(fontSize: 18, letterSpacing: -0.45);
  static TextStyle get logo =>
      display.copyWith(color: AppColors.primary, letterSpacing: -0.8);

  static TextStyle get eyebrow => body.copyWith(
    fontSize: 12,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.8,
    color: AppColors.brandGreen,
  );
  static TextStyle get fieldLabel => body.copyWith(
    fontSize: 12,
    fontWeight: FontWeight.w700,
    color: AppColors.textLabel,
  );
  static TextStyle get link => body.copyWith(
    fontSize: 11,
    fontWeight: FontWeight.w700,
    color: AppColors.primary,
  );
  static TextStyle get productName =>
      body.copyWith(fontSize: 13, fontWeight: FontWeight.w700);
  static TextStyle get price => body.copyWith(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    color: AppColors.primary,
  );
  static TextStyle get meta =>
      body.copyWith(fontSize: 10, color: AppColors.textMuted);
}

/// Type scale for every screen: Manrope headings with tight tracking, DM Sans
/// for reading text, muted grey for secondary lines.
TextTheme buildAppTextTheme(TextTheme base) {
  TextStyle head(double size, FontWeight w, double tracking) =>
      GoogleFonts.manrope(
        fontSize: size,
        fontWeight: w,
        letterSpacing: tracking,
        height: 1.2,
        color: AppColors.textPrimary,
      );
  TextStyle body(double size, FontWeight w, {Color? color, double h = 1.45}) =>
      GoogleFonts.dmSans(
        fontSize: size,
        fontWeight: w,
        height: h,
        color: color ?? AppColors.textPrimary,
      );

  return base.copyWith(
    displayLarge: head(48, FontWeight.w800, -1.6),
    displayMedium: head(40, FontWeight.w800, -1.3),
    displaySmall: head(32, FontWeight.w800, -1.0),
    headlineLarge: head(28, FontWeight.w800, -0.9),
    headlineMedium: head(25, FontWeight.w800, -0.7),
    headlineSmall: head(22, FontWeight.w800, -0.6),
    titleLarge: head(19, FontWeight.w800, -0.45),
    titleMedium: head(16, FontWeight.w700, -0.25),
    titleSmall: body(14, FontWeight.w700),
    bodyLarge: body(15, FontWeight.w500),
    bodyMedium: body(14, FontWeight.w400),
    bodySmall: body(12.5, FontWeight.w400, color: AppColors.textSecondary),
    labelLarge: body(14, FontWeight.w700, h: 1.2),
    labelMedium: body(12, FontWeight.w600, color: AppColors.textSecondary),
    labelSmall: body(11, FontWeight.w600, color: AppColors.textSecondary),
  );
}

ThemeData buildAppTheme() {
  final brightness = AppColors.isDark ? Brightness.dark : Brightness.light;
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF00695C),
    brightness: brightness,
    primary: AppColors.primary,
    secondary: AppColors.accent,
    surface: AppColors.surface,
  );

  OutlineInputBorder border(Color c) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(AppRadius.button),
    borderSide: BorderSide(color: c),
  );

  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  final text = buildAppTextTheme(base.textTheme);

  return base.copyWith(
    scaffoldBackgroundColor: AppColors.background,
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.background,
      foregroundColor: AppColors.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: text.titleLarge,
    ),
    listTileTheme: ListTileThemeData(
      titleTextStyle: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
      subtitleTextStyle: text.bodySmall,
    ),
    tabBarTheme: TabBarThemeData(
      labelStyle: GoogleFonts.dmSans(fontSize: 13, fontWeight: FontWeight.w700),
      unselectedLabelStyle: GoogleFonts.dmSans(
        fontSize: 13,
        fontWeight: FontWeight.w500,
      ),
      unselectedLabelColor: AppColors.textSecondary,
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      extendedTextStyle: GoogleFonts.dmSans(
        fontSize: 14,
        fontWeight: FontWeight.w700,
      ),
    ),
    dialogTheme: DialogThemeData(
      titleTextStyle: text.titleLarge,
      contentTextStyle: text.bodyMedium,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      hintStyle: TextStyle(color: AppColors.inputHint, fontSize: 14),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: border(AppColors.inputBorder),
      enabledBorder: border(AppColors.inputBorder),
      focusedBorder: border(AppColors.primary),
      errorBorder: border(Colors.red.shade400),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primaryFill,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.button),
        ),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.primary,
        backgroundColor: AppColors.surface,
        minimumSize: const Size.fromHeight(52),
        side: BorderSide(color: AppColors.inputBorder),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.button),
        ),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: AppColors.borderCard),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.surface,
      selectedColor: AppColors.primaryFill,
      side: BorderSide(color: AppColors.border),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.small),
      ),
      checkmarkColor: Colors.white,
      // White on the green selected chip, dark on the white unselected one.
      labelStyle: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.white
              : AppColors.textPrimary,
        ),
      ),
    ),
    dividerTheme: DividerThemeData(color: AppColors.divider, thickness: 1),
  );
}
