import 'package:flutter/material.dart';

/// Material 3 theme for the redesigned, lightweight card-dashboard UI.
///
/// The old Compose glass theme is intentionally not reproduced; Q4 directs the
/// UI to become modern, minimal Material Design 3 with card-based dashboards.
abstract final class AppTheme {
  static const Color seedColor = Color(0xFF2B6EA6);

  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final ColorScheme scheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: brightness,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
    );
  }
}
