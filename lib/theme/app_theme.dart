// lib/theme/app_theme.dart
//
// Daily Basket design tokens, taken from the Figma Make prototype.
// See design/DESIGN_SPEC.md for how each token is used.

// Requires: flutter pub add google_fonts

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

abstract final class AppColors {
  static const primary = Color(0xFF00695C);
  static const primaryDark = Color(0xFF00574C);
  static const accent = Color(0xFFFFC928);
  static const brandGreen = Color(0xFF168A50);

  static const background = Color(0xFFFFFDF5);

  /// Page color outside the centered app column (wide windows / Chrome).
  static const pageBackdrop = Color(0xFFEDF2EE);
  static const surface = Color(0xFFFFFFFF);

  static const textPrimary = Color(0xFF222222);
  static const textSecondary = Color(0xFF707070);
  static const textMuted = Color(0xFF888888);
  static const textHint = Color(0xFF999999);
  static const iconGrey = Color(0xFF8B8B8B);

  static const border = Color(0xFFE6E2D7);
  static const roundButtonBorder = Color(0xFFE8E4D9);
  static const inputBorder = Color(0xFFDEDACF);
  static const inputHint = Color(0xFFAAAAAA);
  static const borderCard = Color(0xFFEEEADF);
  static const divider = Color(0xFFE5E1D4);

  static const mintLight = Color(0xFFE2F1E7);
  static const mint = Color(0xFFDDEEE6);
  static const categoryTile = Color(0xFFE7F2EA);
  static const productImageBg = Color(0xFFF4F2EB);
  static const butterLight = Color(0xFFFFF4C9);
  static const promoYellow = Color(0xFFFFF0B8);
  static const promoBrown = Color(0xFF8A6900);
  static const promoBrownText = Color(0xFF6E5B20);

  // Neutral text shades used by specific components (spec §1/§3).
  static const textLabel = Color(0xFF444444); // field labels, category labels
  static const textGreeting = Color(0xFF555555); // "Good morning, …"
  static const textBody = Color(0xFF666666); // auth footer copy
  static const iconToggle = Color(0xFF777777); // password eye, empty-state copy

  static const authHero = Color(0xFFDCEFE4); // auth hero image frame
  static const heroText = Color(0xFF39645A); // listing hero subtitle
  static const cardBorder = Color(0xFFEBE7DC); // cart items, account rows
  static const quickChip = Color(0xFFEDF6F0); // listing quick-filter chips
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
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.primary,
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
      hintStyle: const TextStyle(color: AppColors.inputHint, fontSize: 14),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: border(AppColors.inputBorder),
      enabledBorder: border(AppColors.inputBorder),
      focusedBorder: border(AppColors.primary),
      errorBorder: border(Colors.red.shade400),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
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
        side: const BorderSide(color: AppColors.inputBorder),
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
        side: const BorderSide(color: AppColors.borderCard),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.surface,
      selectedColor: AppColors.primary,
      side: const BorderSide(color: AppColors.border),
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
    dividerTheme: const DividerThemeData(
      color: AppColors.divider,
      thickness: 1,
    ),
  );
}
