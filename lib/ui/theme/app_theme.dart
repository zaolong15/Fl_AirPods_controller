import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Design language inspired by FlClash: Material You seeded accents combined
/// with Apple-style interaction conventions — near-neutral surfaces stepped by
/// tone instead of borders, large rounded cards with soft shadows, pill
/// controls, a floating bottom dock and status colors independent of the seed.
///
/// The seed color follows the current album artwork (falling back to
/// [defaultSeedArgb]); the host rebuilds [MaterialApp] whenever it changes.
abstract final class AppTheme {
  /// Default blue seed used when there is no album artwork or palette result.
  static const int defaultSeedArgb = 0xFF2B6EA6;

  /// Default seed as a [Color].
  static const Color seedColor = Color(defaultSeedArgb);

  /// Corner radius for standard dashboard cards (full-bleed surfaces).
  static const double cardRadius = 26;

  /// Corner radius for the large hero/status card.
  static const double largeCardRadius = 30;

  /// Corner radius for inner blocks, list rows and metric tiles.
  static const double blockRadius = 20;

  /// Corner radius for controls (buttons, inputs, chips, inner tiles).
  static const double controlRadius = 16;

  /// Corner radius for sheets/dialogs.
  static const double sheetRadius = 28;

  /// Full pill radius.
  static const double pillRadius = 999;

  static const AppColors _lightColors = AppColors(
    page: Color(0xFFF0F1F4),
    card: Color(0xFFFCFCFD),
    block: Color(0xFFF1F2F5),
    inset: Color(0xFFE4E5E9),
    divider: Color(0x241A1C1F),
    success: Color(0xFF006E1C),
    successContainer: Color(0xFFD5E8CF),
    onSuccessContainer: Color(0xFF005313),
    warning: Color(0xFF8B5000),
    warningContainer: Color(0xFFFFDCBE),
    onWarningContainer: Color(0xFF6A3C00),
    error: Color(0xFFBA1A1A),
    errorContainer: Color(0xFFFFDAD6),
    onErrorContainer: Color(0xFF93000A),
    mediaBackdrop: Color(0xFF0B0C10),
    mediaGlass: Color(0xFF17181C),
    mediaOn: Color(0xFFFFFFFF),
    cardShadow: <BoxShadow>[
      BoxShadow(
        color: Color(0x14000000),
        offset: Offset(0, 12),
        blurRadius: 28,
        spreadRadius: -8,
      ),
      BoxShadow(
        color: Color(0x0D000000),
        offset: Offset(0, 2),
        blurRadius: 6,
      ),
    ],
    floatShadow: <BoxShadow>[
      BoxShadow(
        color: Color(0x1F000000),
        offset: Offset(0, 12),
        blurRadius: 32,
        spreadRadius: -6,
      ),
      BoxShadow(
        color: Color(0x0F000000),
        offset: Offset(0, 2),
        blurRadius: 8,
      ),
    ],
  );

  static const AppColors _darkColors = AppColors(
    page: Color(0xFF131315),
    card: Color(0xFF252628),
    block: Color(0xFF323235),
    inset: Color(0xFF404042),
    divider: Color(0x24F3F4F6),
    success: Color(0xFF78DC77),
    successContainer: Color(0xFF3B4B38),
    onSuccessContainer: Color(0xFFD5E8CF),
    warning: Color(0xFFFFB870),
    warningContainer: Color(0xFF59422D),
    onWarningContainer: Color(0xFFFFDCBE),
    error: Color(0xFFFFB4AB),
    errorContainer: Color(0xFF93000A),
    onErrorContainer: Color(0xFFFFDAD6),
    mediaBackdrop: Color(0xFF0B0C10),
    mediaGlass: Color(0xFF17181C),
    mediaOn: Color(0xFFFFFFFF),
    cardShadow: <BoxShadow>[
      BoxShadow(
        color: Color(0x5C000000),
        offset: Offset(0, 10),
        blurRadius: 24,
        spreadRadius: -6,
      ),
    ],
    floatShadow: <BoxShadow>[
      BoxShadow(
        color: Color(0x99000000),
        offset: Offset(0, 16),
        blurRadius: 32,
        spreadRadius: -6,
      ),
      BoxShadow(
        color: Color(0x59000000),
        offset: Offset(0, 2),
        blurRadius: 8,
      ),
    ],
  );

  /// Builds the light or dark theme for [seedArgb].
  static ThemeData fromSeed(int? seedArgb, Brightness brightness) {
    final Color seed = Color(seedArgb ?? defaultSeedArgb);
    final bool dark = brightness == Brightness.dark;
    final AppColors colors = dark ? _darkColors : _lightColors;
    final ColorScheme baseScheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.content,
    );
    final HSLColor seedHsl = HSLColor.fromColor(seed);
    final double primaryLightness = dark
        ? (seedHsl.lightness + 0.16).clamp(0.52, 0.72).toDouble()
        : seedHsl.lightness.clamp(0.34, 0.55).toDouble();
    final Color primary = seedHsl.withLightness(primaryLightness).toColor();
    final Color onPrimary = primaryLightness > (dark ? 0.62 : 0.52)
        ? const Color(0xFF14171B)
        : Colors.white;
    final HSLColor containerHsl = seedHsl
        .withSaturation(seedHsl.saturation.clamp(0.25, 0.75).toDouble())
        .withLightness(dark ? 0.26 : 0.88);
    final Color primaryContainer = containerHsl.toColor();
    final Color onPrimaryContainer =
        dark ? const Color(0xFFEAF2FF) : const Color(0xFF0B2A3F);
    final ColorScheme scheme = baseScheme.copyWith(
      primary: primary,
      onPrimary: onPrimary,
      primaryContainer: primaryContainer,
      onPrimaryContainer: onPrimaryContainer,
      surface: colors.page,
      surfaceDim: dark ? const Color(0xFF0C0D0E) : const Color(0xFFE2E3E7),
      surfaceBright: dark ? const Color(0xFF36383D) : colors.card,
      surfaceContainerLowest: dark ? const Color(0xFF0E0F10) : colors.card,
      surfaceContainerLow:
          dark ? const Color(0xFF1B1C1F) : const Color(0xFFF7F8FA),
      surfaceContainer: dark ? colors.card : colors.block,
      surfaceContainerHigh: dark ? colors.block : const Color(0xFFECEDF0),
      surfaceContainerHighest: colors.inset,
      onSurface: dark ? const Color(0xFFF3F4F6) : const Color(0xFF1A1C1F),
      onSurfaceVariant:
          dark ? const Color(0xFFB7BBC5) : const Color(0xFF454950),
      outline: dark ? const Color(0xFF858A95) : const Color(0xFF8A8E96),
      outlineVariant: dark ? const Color(0xFF3A3C42) : const Color(0xFFDDE0E5),
      error: colors.error,
      onError: dark ? const Color(0xFF3B0908) : Colors.white,
      errorContainer: colors.errorContainer,
      onErrorContainer: colors.onErrorContainer,
      scrim: const Color(0x52000000),
    );
    final ThemeData base = ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      scaffoldBackgroundColor: colors.page,
      visualDensity: VisualDensity.standard,
    );
    final TextTheme text = base.textTheme
        .apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface)
        .copyWith(
          headlineMedium: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
            height: 1.15,
            color: scheme.onSurface,
            fontFeatures: const <ui.FontFeature>[
              ui.FontFeature.tabularFigures()
            ],
          ),
          headlineSmall: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
            height: 1.2,
            color: scheme.onSurface,
            fontFeatures: const <ui.FontFeature>[
              ui.FontFeature.tabularFigures()
            ],
          ),
          titleLarge: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.25,
            height: 1.2,
            color: scheme.onSurface,
            fontFeatures: const <ui.FontFeature>[
              ui.FontFeature.tabularFigures()
            ],
          ),
          titleMedium: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.1,
            height: 1.3,
            color: scheme.onSurface,
            fontFeatures: const <ui.FontFeature>[
              ui.FontFeature.tabularFigures()
            ],
          ),
          titleSmall: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            height: 1.35,
            color: scheme.onSurface,
          ),
          bodyLarge: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w400,
            height: 1.45,
            color: scheme.onSurface,
          ),
          bodyMedium: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w400,
            height: 1.45,
            color: scheme.onSurface,
            fontFeatures: const <ui.FontFeature>[
              ui.FontFeature.tabularFigures()
            ],
          ),
          bodySmall: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w400,
            height: 1.45,
            color: scheme.onSurfaceVariant,
          ),
          labelLarge: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            height: 1.3,
            color: scheme.onSurface,
          ),
          labelMedium: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            height: 1.3,
            color: scheme.onSurfaceVariant,
            fontFeatures: const <ui.FontFeature>[
              ui.FontFeature.tabularFigures()
            ],
          ),
          labelSmall: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            height: 1.3,
            color: scheme.onSurfaceVariant,
          ),
        );
    return base.copyWith(
      textTheme: text,
      iconTheme: IconThemeData(color: scheme.onSurfaceVariant, size: 22),
      extensions: <ThemeExtension<dynamic>>[colors],
      dividerColor: colors.divider,
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: const StadiumBorder(),
          side: BorderSide(color: scheme.outlineVariant),
          foregroundColor: scheme.onSurface,
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: const StadiumBorder(),
          foregroundColor: scheme.primary,
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: false,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
        labelStyle: TextStyle(color: scheme.onSurfaceVariant),
        floatingLabelStyle: TextStyle(
          color: scheme.primary,
          fontWeight: FontWeight.w600,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? colors.block : const Color(0xFF2A2C30),
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(controlRadius),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.page,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(sheetRadius)),
        ),
      ),
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
          if (states.contains(WidgetState.disabled)) {
            return colors.inset.withValues(alpha: 0.5);
          }
          if (states.contains(WidgetState.selected)) {
            return scheme.primary;
          }
          return colors.inset;
        }),
        trackOutlineColor: const WidgetStatePropertyAll<Color>(
          Colors.transparent,
        ),
        thumbColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
          if (states.contains(WidgetState.disabled)) {
            return scheme.onSurface.withValues(alpha: 0.38);
          }
          if (states.contains(WidgetState.selected)) {
            return scheme.onPrimary;
          }
          return scheme.outline;
        }),
      ),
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

  /// Resolves the app's surface/status tokens from the active theme.
  static AppColors colorsOf(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return theme.extension<AppColors>() ??
        (theme.brightness == Brightness.dark ? _darkColors : _lightColors);
  }

  /// Card decoration: tone fill plus soft, FlClash-like shadow (no border).
  static BoxDecoration cardDecoration(
    BuildContext context, {
    double radius = cardRadius,
    bool floating = false,
  }) {
    final AppColors colors = colorsOf(context);
    return BoxDecoration(
      color: colors.card,
      borderRadius: BorderRadius.circular(radius),
      boxShadow: floating ? colors.floatShadow : colors.cardShadow,
    );
  }

  /// Rounded card shape without a structural border.
  static ShapeBorder cardShape(ColorScheme scheme) {
    return RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(cardRadius),
    );
  }

  /// Rounded shape for generic controls.
  static ShapeBorder controlShape([double radius = controlRadius]) {
    return RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
    );
  }
}

/// Tone-based surface levels and fixed semantic status colors, independent of
/// the seeded accent. Mirrors FlClash's surface/state rules.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.page,
    required this.card,
    required this.block,
    required this.inset,
    required this.divider,
    required this.success,
    required this.successContainer,
    required this.onSuccessContainer,
    required this.warning,
    required this.warningContainer,
    required this.onWarningContainer,
    required this.error,
    required this.errorContainer,
    required this.onErrorContainer,
    required this.cardShadow,
    required this.floatShadow,
    required this.mediaBackdrop,
    required this.mediaGlass,
    required this.mediaOn,
  });

  final Color page;
  final Color card;
  final Color block;
  final Color inset;
  final Color divider;
  final Color success;
  final Color successContainer;
  final Color onSuccessContainer;
  final Color warning;
  final Color warningContainer;
  final Color onWarningContainer;
  final Color error;
  final Color errorContainer;
  final Color onErrorContainer;
  final List<BoxShadow> cardShadow;
  final List<BoxShadow> floatShadow;

  /// Immersive dark media surface tokens (Now Playing backdrop, glass and text).
  final Color mediaBackdrop;
  final Color mediaGlass;
  final Color mediaOn;

  @override
  AppColors copyWith({
    Color? page,
    Color? card,
    Color? block,
    Color? inset,
    Color? divider,
    Color? success,
    Color? successContainer,
    Color? onSuccessContainer,
    Color? warning,
    Color? warningContainer,
    Color? onWarningContainer,
    Color? error,
    Color? errorContainer,
    Color? onErrorContainer,
    List<BoxShadow>? cardShadow,
    List<BoxShadow>? floatShadow,
    Color? mediaBackdrop,
    Color? mediaGlass,
    Color? mediaOn,
  }) {
    return AppColors(
      page: page ?? this.page,
      card: card ?? this.card,
      block: block ?? this.block,
      inset: inset ?? this.inset,
      divider: divider ?? this.divider,
      success: success ?? this.success,
      successContainer: successContainer ?? this.successContainer,
      onSuccessContainer: onSuccessContainer ?? this.onSuccessContainer,
      warning: warning ?? this.warning,
      warningContainer: warningContainer ?? this.warningContainer,
      onWarningContainer: onWarningContainer ?? this.onWarningContainer,
      error: error ?? this.error,
      errorContainer: errorContainer ?? this.errorContainer,
      onErrorContainer: onErrorContainer ?? this.onErrorContainer,
      cardShadow: cardShadow ?? this.cardShadow,
      floatShadow: floatShadow ?? this.floatShadow,
      mediaBackdrop: mediaBackdrop ?? this.mediaBackdrop,
      mediaGlass: mediaGlass ?? this.mediaGlass,
      mediaOn: mediaOn ?? this.mediaOn,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) {
      return this;
    }
    return AppColors(
      page: Color.lerp(page, other.page, t)!,
      card: Color.lerp(card, other.card, t)!,
      block: Color.lerp(block, other.block, t)!,
      inset: Color.lerp(inset, other.inset, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      success: Color.lerp(success, other.success, t)!,
      successContainer: Color.lerp(
        successContainer,
        other.successContainer,
        t,
      )!,
      onSuccessContainer: Color.lerp(
        onSuccessContainer,
        other.onSuccessContainer,
        t,
      )!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningContainer: Color.lerp(
        warningContainer,
        other.warningContainer,
        t,
      )!,
      onWarningContainer: Color.lerp(
        onWarningContainer,
        other.onWarningContainer,
        t,
      )!,
      error: Color.lerp(error, other.error, t)!,
      errorContainer: Color.lerp(errorContainer, other.errorContainer, t)!,
      onErrorContainer: Color.lerp(
        onErrorContainer,
        other.onErrorContainer,
        t,
      )!,
      cardShadow: _lerpShadows(cardShadow, other.cardShadow, t),
      floatShadow: _lerpShadows(floatShadow, other.floatShadow, t),
      mediaBackdrop: Color.lerp(mediaBackdrop, other.mediaBackdrop, t)!,
      mediaGlass: Color.lerp(mediaGlass, other.mediaGlass, t)!,
      mediaOn: Color.lerp(mediaOn, other.mediaOn, t)!,
    );
  }

  static List<BoxShadow> _lerpShadows(
    List<BoxShadow> a,
    List<BoxShadow> b,
    double t,
  ) {
    if (a.length != b.length) {
      return t < 0.5 ? a : b;
    }
    return <BoxShadow>[
      for (int i = 0; i < a.length; i++) BoxShadow.lerp(a[i], b[i], t)!,
    ];
  }
}
