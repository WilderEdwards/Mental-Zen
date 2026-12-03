import 'package:flutter/material.dart';

/// ============================================================================
/// Mental Zen — Design System & Theme
/// ============================================================================
/// Color palette:
///   - Pure White Background: #FFFFFF
///   - Primary:               #512D38 (deep plum — primary text, CTAs, active)
///   - Secondary:             #B27092 (muted rose — accents, chart line, badges)
///   - Tertiary:              #F4BFDB (soft blush — M3 indicator tint)
///   - Hairline Border:       #E6DFE2
///   - Muted Text:            #7A636B
///
/// Typography:
///   - Unified LT Superior Serif (`LTSuperiorSerif`) across headings and body.
/// ============================================================================
class AppColors {
  AppColors._();

  static const Color background = Color(0xFFFFFFFF);
  static const Color primary = Color(0xFF512D38);
  static const Color secondary = Color(0xFFB27092);
  static const Color tertiary = Color(0xFFF4BFDB);

  static const Color border = Color(0xFFE6DFE2);
  static const Color mutedInk = Color(0xFF7A636B);
}

class AppTheme {
  AppTheme._();

  static const String headingFont = 'AktivGroteskTrial';
  static const String serifFont = 'LTSuperiorSerif';

  static ThemeData get light {
    final baseScheme = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      brightness: Brightness.light,
      surface: AppColors.background,
      primary: AppColors.primary,
      secondary: AppColors.secondary,
      tertiary: AppColors.tertiary,
      outline: AppColors.border,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: baseScheme,
      scaffoldBackgroundColor: AppColors.background,
      fontFamily: serifFont,
      textTheme: const TextTheme(
        headlineLarge: TextStyle(
          fontFamily: headingFont,
          fontSize: 34,
          fontWeight: FontWeight.w500,
          color: AppColors.primary,
          letterSpacing: -0.6,
          height: 1.14,
        ),
        headlineMedium: TextStyle(
          fontFamily: headingFont,
          fontSize: 27,
          fontWeight: FontWeight.w400,
          color: AppColors.primary,
          letterSpacing: -0.4,
          height: 1.2,
        ),
        titleLarge: TextStyle(
          fontFamily: headingFont,
          fontSize: 22,
          fontWeight: FontWeight.w500,
          color: AppColors.primary,
          letterSpacing: -0.3,
          height: 1.22,
        ),
        titleMedium: TextStyle(
          fontFamily: serifFont,
          fontSize: 17,
          fontWeight: FontWeight.w400,
          color: AppColors.primary,
          height: 1.3,
        ),
        bodyLarge: TextStyle(
          fontFamily: serifFont,
          fontSize: 15.5,
          fontWeight: FontWeight.w400,
          color: AppColors.primary,
          height: 1.45,
        ),
        bodyMedium: TextStyle(
          fontFamily: serifFont,
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: AppColors.primary,
          height: 1.4,
        ),
        bodySmall: TextStyle(
          fontFamily: serifFont,
          fontSize: 12.5,
          fontWeight: FontWeight.w400,
          color: AppColors.mutedInk,
          height: 1.35,
        ),
        labelLarge: TextStyle(
          fontFamily: serifFont,
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: AppColors.primary,
        ),
        labelMedium: TextStyle(
          fontFamily: serifFont,
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          color: AppColors.mutedInk,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.primary,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        indicatorColor: AppColors.tertiary.withValues(alpha: 0.55),
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: serifFont,
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? AppColors.primary : AppColors.mutedInk,
          );
        }),
      ),
      cardTheme: CardThemeData(
        color: AppColors.background,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.border, width: 1),
        ),
        margin: EdgeInsets.zero,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: AppColors.background,
          elevation: 0,
          minimumSize: const Size(double.infinity, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          textStyle: const TextStyle(
            fontFamily: serifFont,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          backgroundColor: AppColors.background,
          minimumSize: const Size(double.infinity, 50),
          side: const BorderSide(color: AppColors.border, width: 1.1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          textStyle: const TextStyle(
            fontFamily: serifFont,
            fontSize: 14.5,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.background,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border, width: 1.1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border, width: 1.1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.4),
        ),
        hintStyle: const TextStyle(
          fontFamily: serifFont,
          fontSize: 14,
          color: AppColors.mutedInk,
        ),
        labelStyle: const TextStyle(
          fontFamily: serifFont,
          fontSize: 14,
          color: AppColors.mutedInk,
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.border,
        thickness: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.primary,
        contentTextStyle: const TextStyle(
          fontFamily: serifFont,
          fontSize: 13.5,
          color: AppColors.background,
        ),
        actionTextColor: AppColors.tertiary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}
