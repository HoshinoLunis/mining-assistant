import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Material Design 3 Scheme A — Tonal Blueprint palette & theme builder.
class MiningTheme {
  static const seedBlue = Color(0xFF1B4D7E);
  static const lightPrimary = Color(0xFF1B4D7E);
  static const lightTertiary = Color(0xFF8B5300);
  static const darkPrimary = Color(0xFFA2C9FF);
  static const darkTertiary = Color(0xFFFFB96E);

  static final ThemeData _lightTheme = _build(_lightColorScheme);
  static final ThemeData _darkTheme = _build(_darkColorScheme);

  static ThemeData light() => _lightTheme;
  static ThemeData dark() => _darkTheme;

  static final _lightColorScheme =
      ColorScheme.fromSeed(
        seedColor: seedBlue,
        brightness: Brightness.light,
      ).copyWith(
        primary: lightPrimary,
        onPrimary: Colors.white,
        primaryContainer: const Color(0xFFD3E4FF),
        onPrimaryContainer: const Color(0xFF001C38),
        secondary: const Color(0xFF4E6076),
        onSecondary: Colors.white,
        secondaryContainer: const Color(0xFFD4E4F8),
        onSecondaryContainer: const Color(0xFF0E1D2F),
        tertiary: lightTertiary,
        onTertiary: Colors.white,
        tertiaryContainer: const Color(0xFFFFDCBC),
        onTertiaryContainer: const Color(0xFF2C1600),
        surface: const Color(0xFFF6F9FE),
        surfaceContainerLowest: Colors.white,
        surfaceContainerLow: const Color(0xFFEEF3FA),
        surfaceContainer: const Color(0xFFE6EEF8),
        surfaceContainerHigh: const Color(0xFFDCE6F4),
        surfaceContainerHighest: const Color(0xFFD2DFEF),
        onSurface: const Color(0xFF171C22),
        onSurfaceVariant: const Color(0xFF434B56),
        outline: const Color(0xFF737B87),
        outlineVariant: const Color(0xFFC3CCD8),
        error: const Color(0xFFBA1A1A),
        onError: Colors.white,
        errorContainer: const Color(0xFFFFDAD6),
        onErrorContainer: const Color(0xFF410002),
      );

  static final _darkColorScheme =
      ColorScheme.fromSeed(
        seedColor: seedBlue,
        brightness: Brightness.dark,
      ).copyWith(
        primary: darkPrimary,
        onPrimary: const Color(0xFF00315B),
        primaryContainer: const Color(0xFF0A467C),
        onPrimaryContainer: const Color(0xFFD3E4FF),
        secondary: const Color(0xFFB8C8DF),
        onSecondary: const Color(0xFF213246),
        secondaryContainer: const Color(0xFF37485E),
        onSecondaryContainer: const Color(0xFFD4E4F8),
        tertiary: darkTertiary,
        onTertiary: const Color(0xFF4A2800),
        tertiaryContainer: const Color(0xFF6A3D00),
        onTertiaryContainer: const Color(0xFFFFDCBC),
        surface: const Color(0xFF101419),
        surfaceContainerLowest: const Color(0xFF0B0F14),
        surfaceContainerLow: const Color(0xFF181D24),
        surfaceContainer: const Color(0xFF1E242C),
        surfaceContainerHigh: const Color(0xFF282F39),
        surfaceContainerHighest: const Color(0xFF323A46),
        onSurface: const Color(0xFFE1E7F0),
        onSurfaceVariant: const Color(0xFFB7C2D0),
        outline: const Color(0xFF8B96A4),
        outlineVariant: const Color(0xFF3E4754),
        error: const Color(0xFFFFB4AB),
        onError: const Color(0xFF690005),
        errorContainer: const Color(0xFF93000A),
        onErrorContainer: const Color(0xFFFFDAD6),
      );

  static ThemeData _build(ColorScheme colors) {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      fontFamilyFallback: defaultTargetPlatform == TargetPlatform.windows
          ? const ['Microsoft YaHei UI', 'Microsoft YaHei', 'Segoe UI']
          : null,
      scaffoldBackgroundColor: colors.surface,
      dividerTheme: DividerThemeData(
        color: colors.outlineVariant.withValues(alpha: 0.55),
        thickness: 1,
      ),
      cardTheme: CardThemeData(
        color: colors.brightness == Brightness.light
            ? colors.surfaceContainerLowest
            : colors.surfaceContainerLow,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        clipBehavior: Clip.antiAlias,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.brightness == Brightness.light
            ? colors.surfaceContainerLowest
            : colors.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surfaceContainerHigh,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        side: BorderSide(color: colors.outlineVariant),
        selectedColor: colors.secondaryContainer,
        checkmarkColor: colors.onSecondaryContainer,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: colors.primaryContainer,
          selectedForegroundColor: colors.onPrimaryContainer,
          foregroundColor: colors.onSurfaceVariant,
          side: BorderSide(color: colors.outlineVariant),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          minimumSize: const Size(0, 42),
          maximumSize: Size.infinite,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.brightness == Brightness.light
            ? colors.surfaceContainerLowest
            : colors.surfaceContainer,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.primary, width: 1.8),
        ),
      ),
    );
    final textTheme = base.textTheme;
    return base.copyWith(
      appBarTheme: AppBarThemeData(
        backgroundColor: colors.surface,
        foregroundColor: colors.onSurface,
        surfaceTintColor: colors.primary,
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 1.5,
        titleSpacing: 16,
        toolbarHeight: 60,
        // Derive from the theme text style so font family and fallbacks stay.
        titleTextStyle: textTheme.titleLarge?.copyWith(
          color: colors.onSurface,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 70,
        backgroundColor: colors.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        indicatorColor: colors.primaryContainer,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? colors.onPrimaryContainer
                : colors.onSurfaceVariant,
            size: 22,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return textTheme.labelMedium?.copyWith(
                fontSize: 12,
                color: selected ? colors.onSurface : colors.onSurfaceVariant,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ) ??
              const TextStyle(fontSize: 12);
        }),
      ),
      textTheme: textTheme.copyWith(
        headlineMedium: textTheme.headlineMedium?.copyWith(
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        headlineSmall: textTheme.headlineSmall?.copyWith(
          fontSize: 22,
          fontWeight: FontWeight.w700,
        ),
        titleMedium: textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
        titleSmall: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }

  /// Harmonious M3 tonal container colors for the 4 domain categories.
  static ({Color background, Color foreground}) categoryTone(
    BuildContext context,
    String categoryId,
  ) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return switch (categoryId) {
      'metrics' =>
        dark
            ? (
                background: const Color(0xFF16365B),
                foreground: const Color(0xFFCBE0FF),
              )
            : (
                background: const Color(0xFFD3E4FF),
                foreground: const Color(0xFF0D355C),
              ),
      'reagents' =>
        dark
            ? (
                background: const Color(0xFF322459),
                foreground: const Color(0xFFE2D6FF),
              )
            : (
                background: const Color(0xFFE7DEFF),
                foreground: const Color(0xFF3B286E),
              ),
      'slurry' =>
        dark
            ? (
                background: const Color(0xFF113E47),
                foreground: const Color(0xFFBEEAF2),
              )
            : (
                background: const Color(0xFFCBEBF2),
                foreground: const Color(0xFF083D47),
              ),
      'particle' =>
        dark
            ? (
                background: const Color(0xFF4C2E06),
                foreground: const Color(0xFFFFDBB8),
              )
            : (
                background: const Color(0xFFFFDCBC),
                foreground: const Color(0xFF4D2B00),
              ),
      _ => (
        background: Theme.of(context).colorScheme.secondaryContainer,
        foreground: Theme.of(context).colorScheme.onSecondaryContainer,
      ),
    };
  }
}
