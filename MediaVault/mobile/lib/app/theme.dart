import 'package:flutter/material.dart';

/// Semantic design tokens: Black (#000000) + Vibe Purple (#AC58E9) + White (#FFFFFF).
abstract final class AppColors {
  static const Color primary = Color(0xFFAC58E9);
  static const Color secondary = Color(0xFFC98BFF);
  static const Color success = Color(0xFF30D158);
  static const Color warning = Color(0xFFFF9F0A);
  static const Color danger = Color(0xFFFF453A);

  // Dark palette (Pure Black + Vibe Purple + Pure White)
  static const Color darkBackground = Color(0xFF000000);
  static const Color darkSurface = Color(0xFF0D0C10);
  static const Color darkSurfaceElevated = Color(0xFF17151D);
  static const Color darkBorder = Color(0x22FFFFFF);
  static const Color darkText = Color(0xFFFFFFFF);
  static const Color darkTextMuted = Color(0xFFC8C3D4);
  static const Color darkTextSubtle = Color(0xFF908AA0);

  // Light palette (Pure White + Vibe Purple + Pure Black)
  static const Color lightBackground = Color(0xFFFFFFFF);
  static const Color lightSurface = Color(0xFFF7F4FC);
  static const Color lightSurfaceElevated = Color(0xFFEFE9F8);
  static const Color lightBorder = Color(0x18000000);
  static const Color lightText = Color(0xFF000000);
  static const Color lightTextMuted = Color(0xFF474254);
  static const Color lightTextSubtle = Color(0xFF7B758A);
}

abstract final class AppTheme {
  static TextStyle monoStyle({
    double fontSize = 12.5,
    FontWeight fontWeight = FontWeight.w500,
    Color? color,
    double letterSpacing = 0.2,
  }) {
    return TextStyle(
      fontFamily: 'monospace',
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
    );
  }

  static ThemeData dark() => _build(Brightness.dark);
  static ThemeData light() => _build(Brightness.light);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final bg = isDark ? AppColors.darkBackground : AppColors.lightBackground;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final surfaceHigh =
        isDark ? AppColors.darkSurfaceElevated : AppColors.lightSurfaceElevated;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final text = isDark ? AppColors.darkText : AppColors.lightText;
    final textMuted =
        isDark ? AppColors.darkTextMuted : AppColors.lightTextMuted;

    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: AppColors.primary,
      onPrimary: Colors.white,
      primaryContainer:
          isDark ? const Color(0xFF2A1440) : const Color(0xFFF1E3FF),
      onPrimaryContainer:
          isDark ? const Color(0xFFE3C2FF) : const Color(0xFF551A8B),
      secondary: AppColors.secondary,
      onSecondary: isDark ? Colors.black : Colors.white,
      secondaryContainer:
          isDark ? const Color(0xFF1E132E) : const Color(0xFFF4EAFF),
      onSecondaryContainer:
          isDark ? const Color(0xFFE3C2FF) : const Color(0xFF551A8B),
      tertiary: AppColors.success,
      onTertiary: isDark ? const Color(0xFF003910) : Colors.white,
      error: isDark ? const Color(0xFFFFB4AB) : const Color(0xFFBA1A1A),
      onError: isDark ? const Color(0xFF690005) : Colors.white,
      surface: surface,
      onSurface: text,
      onSurfaceVariant: textMuted,
      surfaceContainerLowest: bg,
      surfaceContainerLow: surface,
      surfaceContainer: surface,
      surfaceContainerHigh: surfaceHigh,
      surfaceContainerHighest: surfaceHigh,
      outline: isDark ? AppColors.darkTextSubtle : AppColors.lightTextSubtle,
      outlineVariant: border,
    );

    final rawBase =
        (isDark ? ThemeData.dark().textTheme : ThemeData.light().textTheme)
            .apply(bodyColor: text, displayColor: text);

    // Slightly larger, cleaner, more readable minimalistic type scale
    final baseTextTheme = rawBase.copyWith(
      titleLarge: rawBase.titleLarge?.copyWith(fontSize: 22, fontWeight: FontWeight.w700),
      titleMedium: rawBase.titleMedium?.copyWith(fontSize: 19, fontWeight: FontWeight.w700),
      titleSmall: rawBase.titleSmall?.copyWith(fontSize: 16.5, fontWeight: FontWeight.w600),
      bodyLarge: rawBase.bodyLarge?.copyWith(fontSize: 16.5),
      bodyMedium: rawBase.bodyMedium?.copyWith(fontSize: 15),
      bodySmall: rawBase.bodySmall?.copyWith(fontSize: 13.5),
      labelLarge: rawBase.labelLarge?.copyWith(fontSize: 15, fontWeight: FontWeight.w600),
      labelMedium: rawBase.labelMedium?.copyWith(fontSize: 13.5, fontWeight: FontWeight.w500),
      labelSmall: rawBase.labelSmall?.copyWith(fontSize: 12.5, fontWeight: FontWeight.w500),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: bg,
      splashFactory: InkRipple.splashFactory,
      textTheme: baseTextTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        foregroundColor: text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: 54,
        titleTextStyle: baseTextTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: text,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.4),
        ),
        hintStyle: baseTextTheme.bodyMedium?.copyWith(
          fontSize: 14.5,
          color: isDark ? AppColors.darkTextSubtle : AppColors.lightTextSubtle,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: AppColors.primary.withValues(alpha: isDark ? 0.24 : 0.16),
        side: BorderSide(color: border),
        shape: const StadiumBorder(),
        labelStyle: baseTextTheme.labelMedium?.copyWith(
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
          color: textMuted,
        ),
        secondaryLabelStyle: baseTextTheme.labelMedium?.copyWith(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: isDark ? AppColors.secondary : AppColors.primary,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
        showCheckmark: false,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor:
            isDark ? const Color(0xFF08070B) : AppColors.lightSurface,
        elevation: 0,
        height: 66,
        indicatorColor: AppColors.primary.withValues(alpha: isDark ? 0.24 : 0.16),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 24,
            color: selected ? AppColors.primary : textMuted,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return baseTextTheme.labelSmall?.copyWith(
            fontSize: 13,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? AppColors.primary : textMuted,
          );
        }),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor:
            isDark ? const Color(0xFF3E384D) : const Color(0xFFC9C1D6),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: const StadiumBorder(),
          textStyle: baseTextTheme.labelLarge?.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: text,
          side: BorderSide(color: border),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          shape: const StadiumBorder(),
          textStyle: baseTextTheme.labelLarge?.copyWith(
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: border,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? surfaceHigh : const Color(0xFF141219),
        contentTextStyle: baseTextTheme.bodySmall?.copyWith(
          color: Colors.white,
          fontSize: 14,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}
