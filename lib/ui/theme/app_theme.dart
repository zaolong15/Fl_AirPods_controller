import 'package:flutter/material.dart';

/// Material 3 theme for the redesigned, lightweight card-dashboard UI.
///
/// The legacy Compose glass theme is intentionally not reproduced; Q4 directs
/// the UI to become modern, minimal, card-based Material Design 3. The seed
/// color follows the current album artwork (falling back to
/// [defaultSeedArgb]), so the host should rebuild [MaterialApp] with
/// `AppTheme.fromSeed(vm.seedArgb, brightness)` whenever the seed changes.
///
/// Component surfaces are styled directly by the widgets rather than through
/// version-sensitive `ThemeData` component themes, keeping the theme compatible
/// with the pinned Flutter 3.29.3 toolchain.
abstract final class AppTheme {
  /// Default blue seed used when there is no album artwork or palette result.
  static const int defaultSeedArgb = 0xFF2B6EA6;

  /// Default seed as a [Color].
  static const Color seedColor = Color(defaultSeedArgb);

  /// Corner radius for dashboard cards.
  static const double cardRadius = 22;

  /// Corner radius for controls (buttons, inputs, chips, inner tiles).
  static const double controlRadius = 15;

  /// Builds the Material 3 light or dark theme for [seedArgb].
  ///
  /// When [seedArgb] is null, [defaultSeedArgb] is used.
  static ThemeData fromSeed(int? seedArgb, Brightness brightness) {
    final Color seed = Color(seedArgb ?? defaultSeedArgb);
    final ColorScheme scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
    );
    final ThemeData base = ThemeData(
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      visualDensity: VisualDensity.standard,
    );
    final TextTheme text = base.textTheme.copyWith(
      headlineSmall: base.textTheme.headlineSmall?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
      ),
      titleLarge: base.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.15,
      ),
      titleMedium: base.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
      ),
      titleSmall: base.textTheme.titleSmall?.copyWith(
        fontWeight: FontWeight.w600,
      ),
      bodyLarge: base.textTheme.bodyLarge?.copyWith(height: 1.4),
      bodyMedium: base.textTheme.bodyMedium?.copyWith(height: 1.4),
      bodySmall: base.textTheme.bodySmall?.copyWith(
        color: scheme.onSurfaceVariant,
        height: 1.45,
      ),
      labelLarge: base.textTheme.labelLarge?.copyWith(
        fontWeight: FontWeight.w600,
      ),
      labelMedium: base.textTheme.labelMedium?.copyWith(
        fontWeight: FontWeight.w600,
      ),
    );
    return base.copyWith(
      textTheme: text,
      iconTheme: IconThemeData(color: scheme.onSurfaceVariant, size: 22),
    );
  }

  /// Default light theme.
  static ThemeData light() => fromSeed(null, Brightness.light);

  /// Default dark theme.
  static ThemeData dark() => fromSeed(null, Brightness.dark);

  /// Light theme seeded by [seedArgb] (null falls back to the default blue).
  static ThemeData lightFromSeed(int? seedArgb) =>
      fromSeed(seedArgb, Brightness.light);

  /// Dark theme seeded by [seedArgb] (null falls back to the default blue).
  static ThemeData darkFromSeed(int? seedArgb) =>
      fromSeed(seedArgb, Brightness.dark);

  /// Rounded, low-contrast card outline used by [SectionCard].
  static ShapeBorder cardShape(ColorScheme scheme) {
    return RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(cardRadius),
      side: BorderSide(
        color: scheme.outlineVariant.withValues(alpha: 0.55),
      ),
    );
  }

  /// Rounded shape for generic controls.
  static ShapeBorder controlShape([double radius = controlRadius]) {
    return RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
    );
  }
}
