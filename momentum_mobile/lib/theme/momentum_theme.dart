import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Dark cluster palette — charcoal, paper type, crimson accent.
abstract final class MomentumColors {
  static const ink = Color(0xFF0B0B0C);
  static const surface = Color(0xFF141416);
  static const raised = Color(0xFF1C1C1F);
  static const hairline = Color(0xFF2E2E32);
  static const paper = Color(0xFFF3EEEC);
  static const muted = Color(0xFF9A9390);
  static const accent = Color(0xFFE23B3B);
  static const accentDeep = Color(0xFF7A1818);
  static const copper = accent;
  static const copperDeep = accentDeep;
  static const steel = Color(0xFF8E97A3);
  static const good = Color(0xFF6FBA8C);
  static const warn = Color(0xFFE0A24A);
  static const bad = Color(0xFFFF6B5A);
}

ThemeData momentumDarkTheme() {
  const scheme = ColorScheme.dark(
    brightness: Brightness.dark,
    primary: MomentumColors.accent,
    onPrimary: Color(0xFFFFF7F6),
    primaryContainer: Color(0xFF2C1212),
    onPrimaryContainer: Color(0xFFFFC9C6),
    secondary: MomentumColors.steel,
    onSecondary: Color(0xFF101214),
    secondaryContainer: Color(0xFF1E2228),
    onSecondaryContainer: MomentumColors.steel,
    tertiary: MomentumColors.good,
    onTertiary: Color(0xFF0C1610),
    error: MomentumColors.bad,
    onError: Color(0xFF1A0806),
    errorContainer: Color(0xFF3A1612),
    onErrorContainer: Color(0xFFF0C4BC),
    surface: MomentumColors.ink,
    onSurface: MomentumColors.paper,
    onSurfaceVariant: MomentumColors.muted,
    surfaceContainerLowest: Color(0xFF080809),
    surfaceContainerLow: MomentumColors.surface,
    surfaceContainer: MomentumColors.raised,
    surfaceContainerHigh: Color(0xFF242428),
    surfaceContainerHighest: Color(0xFF2C2C30),
    outline: MomentumColors.hairline,
    outlineVariant: Color(0xFF242428),
    shadow: Colors.black,
    scrim: Colors.black,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: MomentumColors.ink,
    splashFactory: InkSparkle.splashFactory,
  );

  final text = base.textTheme.apply(
    bodyColor: MomentumColors.paper,
    displayColor: MomentumColors.paper,
  );

  return base.copyWith(
    textTheme: text.copyWith(
      headlineLarge: text.headlineLarge?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.8,
        height: 1.05,
      ),
      headlineMedium: text.headlineMedium?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.6,
        height: 1.1,
      ),
      headlineSmall: text.headlineSmall?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.4,
      ),
      titleLarge: text.titleLarge?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
      ),
      titleMedium: text.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.15,
      ),
      labelLarge: text.labelLarge?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: 0.6,
      ),
      labelSmall: text.labelSmall?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: 1.4,
        fontSize: 10.5,
        color: MomentumColors.muted,
      ),
      bodyMedium: text.bodyMedium?.copyWith(height: 1.45),
      bodySmall: text.bodySmall?.copyWith(
        color: MomentumColors.muted,
        height: 1.4,
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: MomentumColors.ink,
      foregroundColor: MomentumColors.paper,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      titleTextStyle: text.titleLarge?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
        color: MomentumColors.paper,
      ),
    ),
    cardTheme: CardThemeData(
      color: MomentumColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: MomentumColors.hairline),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: MomentumColors.surface,
      elevation: 0,
      height: 70,
      indicatorColor: MomentumColors.accent.withValues(alpha: 0.14),
      overlayColor: WidgetStatePropertyAll(
        MomentumColors.accent.withValues(alpha: 0.08),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 11,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          letterSpacing: 0.2,
          color: selected ? MomentumColors.accent : MomentumColors.muted,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          size: 22,
          color: selected ? MomentumColors.accent : MomentumColors.muted,
        );
      }),
    ),
    dividerTheme: const DividerThemeData(
      color: MomentumColors.hairline,
      space: 1,
      thickness: 1,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: MomentumColors.raised,
      contentTextStyle: text.bodyMedium,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: MomentumColors.surface,
      labelStyle: const TextStyle(color: MomentumColors.muted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: MomentumColors.hairline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: MomentumColors.hairline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: MomentumColors.accent, width: 1.2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: MomentumColors.accent,
        foregroundColor: const Color(0xFFFFF7F6),
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, letterSpacing: 0.25),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: MomentumColors.paper,
        side: const BorderSide(color: MomentumColors.hairline),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: MomentumColors.accent),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: MomentumColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: MomentumColors.surface,
      surfaceTintColor: Colors.transparent,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: MomentumColors.accent,
      linearTrackColor: MomentumColors.hairline,
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: MomentumColors.accent,
      foregroundColor: Color(0xFFFFF7F6),
    ),
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.fuchsia: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      },
    ),
  );
}
