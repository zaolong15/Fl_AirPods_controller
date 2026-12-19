import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Loads and drives the Flutter runtime shader used by the liquid glass
/// surfaces (`shaders/liquid_glass.frag`).
///
/// The shader is applied through `ImageFilter.shader` inside a
/// `BackdropFilterLayer` pushed by [RenderLiquidGlass] (`render_liquid_glass.dart`),
/// which is only available on Impeller (`ImageFilter.isShaderFilterSupported`).
/// Widgets fall back to a painted frosted-glass look when the shader cannot be
/// used (flutter tests, Skia fallback, or when the asset fails to load), so
/// the UI stays functional everywhere.
abstract final class GlassShaders {
  static const String asset = 'shaders/liquid_glass.frag';

  static ui.FragmentProgram? _program;
  static bool _tried = false;

  /// Whether the platform can apply a fragment shader as an image filter.
  static bool get filterSupported => ui.ImageFilter.isShaderFilterSupported;

  /// True when [ensureLoaded] succeeded and the shader filter can be used.
  static bool get ready => filterSupported && _program != null;

  /// Loads the runtime shader program. Safe to call multiple times; failures
  /// are swallowed so the app can keep running with the painted fallback.
  static Future<bool> ensureLoaded() async {
    if (_program != null) return true;
    if (_tried || !filterSupported) return false;
    _tried = true;
    try {
      _program = await ui.FragmentProgram.fromAsset(asset);
      return true;
    } catch (_) {
      _program = null;
      return false;
    }
  }

  /// Creates a fresh shader instance from the loaded program, or null when
  /// the shader cannot be used.
  ///
  /// A fresh instance is required whenever uniforms change: Flutter snapshots
  /// the uniform buffer into the native image filter and compares filters by
  /// shader identity.
  static ui.FragmentShader? newShader() {
    final ui.FragmentProgram? program = _program;
    if (program == null || !filterSupported) return null;
    return program.fragmentShader();
  }
}

/// Float uniform indices of `shaders/liquid_glass.frag`.
///
/// `uSize` (vec2, slots 0..1), `uBack` (sampler) and `uRect` (vec4, slots
/// 2..5) are filled by the render object / engine. Every remaining uniform is
/// a scalar, vec2 or vec4 without padding, so float offsets are contiguous
/// starting at slot 6. No `vec3` or arrays are used (Vulkan/SkSL layout safe).
abstract final class GlassUniformIndex {
  static const int size = 0; // vec2 -> 0,1 (engine)
  static const int rect = 2; // vec4 -> 2..5 (render object)
  static const int unit = 6;
  static const int radius = 7;
  static const int bevel = 8;
  static const int refract = 9;
  static const int mag = 10;
  static const int disp = 11;
  static const int frost = 12;
  static const int frostCenter = 13; // vec4 -> 13..16
  static const int frostEdge = 17; // vec4 -> 17..20
  static const int surface = 21; // vec4 -> 21..24
  static const int tint = 25; // vec4 -> 25..28
  static const int topRefl = 29;
  static const int inner = 30;
  static const int rim = 31;
  static const int caustic = 32;
  static const int lightDir = 33; // vec2 -> 33,34
  static const int lightMix = 35;
  static const int devicePx = 36;
  static const int light = 37; // vec4 -> 37..40
  static const int glow = 41; // vec4 -> 41..44
  static const int lensOn = 45;
  static const int rimWidth = 46;
  static const int specular = 47;
  static const int stretch = 48; // vec2 -> 48,49
  static const int shift = 50; // vec2 -> 50,51
  static const int shapeScale = 52;
  static const int floatCount = 53;
}

/// Complete widget-space uniform payload for one frame of the liquid glass
/// shader (everything except the engine-filled `uSize`/`uBack` and the
/// pass-space `uRect`, which [RenderLiquidGlass] writes at paint time).
@immutable
class GlassUniforms {
  const GlassUniforms({
    required this.unit,
    required this.surface,
    this.radius = -1,
    this.bevel = 62,
    this.refract = 37,
    this.mag = 0,
    this.disp = 0.12,
    this.frost = 0,
    this.frostCenter = const Color(0xFFFFFFFF),
    this.frostEdge = const Color(0xFFE2E4E9),
    this.tint = const Color(0x00000000),
    this.topRefl = 0.3,
    this.inner = 0.1,
    this.rim = 0.55,
    this.caustic = 0.08,
    this.lightDir = const Offset(0, -1),
    this.lightMix = 0,
    this.light = Offset.zero,
    this.lightRadius = 1,
    this.lightAmount = 0,
    this.glow = Offset.zero,
    this.glowRadius = 1,
    this.glowAmount = 0,
    this.lensOn = 1,
    this.rimWidth = 1.1,
    this.specular = 1,
    this.stretch = const Offset(1, 1),
    this.shift = Offset.zero,
    this.shapeScale = 1,
    this.logicalUnit = 1,
  });

  /// Physical pixels per design unit (`logicalUnit * devicePixelRatio`).
  final double unit;

  /// Logical pixels per design unit (not uploaded; used by the fallback
  /// painter and layout helpers).
  final double logicalUnit;

  /// Corner radius in design units; negative means pill/circle.
  final double radius;
  final double bevel;
  final double refract;
  final double mag;
  final double disp;
  final double frost;
  final Color frostCenter;
  final Color frostEdge;
  final Color surface;
  final Color tint;
  final double topRefl;
  final double inner;
  final double rim;
  final double caustic;
  final Offset lightDir;
  final double lightMix;
  final Offset light;
  final double lightRadius;
  final double lightAmount;
  final Offset glow;
  final double glowRadius;
  final double glowAmount;
  final double lensOn;
  final double rimWidth;
  final double specular;
  final Offset stretch;
  final Offset shift;
  final double shapeScale;

  double get devicePx => 1 / (unit <= 0 ? 1 : unit);

  GlassUniforms copyWith({
    double? unit,
    double? logicalUnit,
    double? radius,
    double? bevel,
    double? refract,
    double? mag,
    double? disp,
    double? frost,
    Color? frostCenter,
    Color? frostEdge,
    Color? surface,
    Color? tint,
    double? topRefl,
    double? inner,
    double? rim,
    double? caustic,
    Offset? lightDir,
    double? lightMix,
    Offset? light,
    double? lightRadius,
    double? lightAmount,
    Offset? glow,
    double? glowRadius,
    double? glowAmount,
    double? lensOn,
    double? rimWidth,
    double? specular,
    Offset? stretch,
    Offset? shift,
    double? shapeScale,
  }) {
    return GlassUniforms(
      unit: unit ?? this.unit,
      logicalUnit: logicalUnit ?? this.logicalUnit,
      radius: radius ?? this.radius,
      bevel: bevel ?? this.bevel,
      refract: refract ?? this.refract,
      mag: mag ?? this.mag,
      disp: disp ?? this.disp,
      frost: frost ?? this.frost,
      frostCenter: frostCenter ?? this.frostCenter,
      frostEdge: frostEdge ?? this.frostEdge,
      surface: surface ?? this.surface,
      tint: tint ?? this.tint,
      topRefl: topRefl ?? this.topRefl,
      inner: inner ?? this.inner,
      rim: rim ?? this.rim,
      caustic: caustic ?? this.caustic,
      lightDir: lightDir ?? this.lightDir,
      lightMix: lightMix ?? this.lightMix,
      light: light ?? this.light,
      lightRadius: lightRadius ?? this.lightRadius,
      lightAmount: lightAmount ?? this.lightAmount,
      glow: glow ?? this.glow,
      glowRadius: glowRadius ?? this.glowRadius,
      glowAmount: glowAmount ?? this.glowAmount,
      lensOn: lensOn ?? this.lensOn,
      rimWidth: rimWidth ?? this.rimWidth,
      specular: specular ?? this.specular,
      stretch: stretch ?? this.stretch,
      shift: shift ?? this.shift,
      shapeScale: shapeScale ?? this.shapeScale,
    );
  }

  /// Writes every widget-space uniform into [shader], in declaration order
  /// starting at [GlassUniformIndex.unit]. `uSize`, `uBack` and `uRect` are
  /// left to the engine / [RenderLiquidGlass].
  void apply(ui.FragmentShader shader) {
    shader
      ..setFloat(GlassUniformIndex.unit, unit)
      ..setFloat(GlassUniformIndex.radius, radius)
      ..setFloat(GlassUniformIndex.bevel, bevel)
      ..setFloat(GlassUniformIndex.refract, refract)
      ..setFloat(GlassUniformIndex.mag, mag)
      ..setFloat(GlassUniformIndex.disp, disp)
      ..setFloat(GlassUniformIndex.frost, frost);
    _setColor(shader, GlassUniformIndex.frostCenter, frostCenter);
    _setColor(shader, GlassUniformIndex.frostEdge, frostEdge);
    _setColor(shader, GlassUniformIndex.surface, surface);
    _setColor(shader, GlassUniformIndex.tint, tint);
    shader
      ..setFloat(GlassUniformIndex.topRefl, topRefl)
      ..setFloat(GlassUniformIndex.inner, inner)
      ..setFloat(GlassUniformIndex.rim, rim)
      ..setFloat(GlassUniformIndex.caustic, caustic)
      ..setFloat(GlassUniformIndex.lightDir, lightDir.dx)
      ..setFloat(GlassUniformIndex.lightDir + 1, lightDir.dy)
      ..setFloat(GlassUniformIndex.lightMix, lightMix)
      ..setFloat(GlassUniformIndex.devicePx, devicePx)
      ..setFloat(GlassUniformIndex.light, light.dx)
      ..setFloat(GlassUniformIndex.light + 1, light.dy)
      ..setFloat(GlassUniformIndex.light + 2, lightRadius)
      ..setFloat(GlassUniformIndex.light + 3, lightAmount)
      ..setFloat(GlassUniformIndex.glow, glow.dx)
      ..setFloat(GlassUniformIndex.glow + 1, glow.dy)
      ..setFloat(GlassUniformIndex.glow + 2, glowRadius)
      ..setFloat(GlassUniformIndex.glow + 3, glowAmount)
      ..setFloat(GlassUniformIndex.lensOn, lensOn)
      ..setFloat(GlassUniformIndex.rimWidth, rimWidth)
      ..setFloat(GlassUniformIndex.specular, specular)
      ..setFloat(GlassUniformIndex.stretch, stretch.dx)
      ..setFloat(GlassUniformIndex.stretch + 1, stretch.dy)
      ..setFloat(GlassUniformIndex.shift, shift.dx)
      ..setFloat(GlassUniformIndex.shift + 1, shift.dy)
      ..setFloat(GlassUniformIndex.shapeScale, shapeScale);
  }

  static void _setColor(ui.FragmentShader shader, int index, Color color) {
    shader
      ..setFloat(index, color.r)
      ..setFloat(index + 1, color.g)
      ..setFloat(index + 2, color.b)
      ..setFloat(index + 3, color.a);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is GlassUniforms &&
            other.unit == unit &&
            other.logicalUnit == logicalUnit &&
            other.radius == radius &&
            other.bevel == bevel &&
            other.refract == refract &&
            other.mag == mag &&
            other.disp == disp &&
            other.frost == frost &&
            other.frostCenter == frostCenter &&
            other.frostEdge == frostEdge &&
            other.surface == surface &&
            other.tint == tint &&
            other.topRefl == topRefl &&
            other.inner == inner &&
            other.rim == rim &&
            other.caustic == caustic &&
            other.lightDir == lightDir &&
            other.lightMix == lightMix &&
            other.light == light &&
            other.lightRadius == lightRadius &&
            other.lightAmount == lightAmount &&
            other.glow == glow &&
            other.glowRadius == glowRadius &&
            other.glowAmount == glowAmount &&
            other.lensOn == lensOn &&
            other.rimWidth == rimWidth &&
            other.specular == specular &&
            other.stretch == stretch &&
            other.shift == shift &&
            other.shapeScale == shapeScale;
  }

  @override
  int get hashCode => Object.hashAll(<Object>[
        unit,
        logicalUnit,
        radius,
        bevel,
        refract,
        mag,
        disp,
        frost,
        frostCenter,
        frostEdge,
        surface,
        tint,
        topRefl,
        inner,
        rim,
        caustic,
        lightDir,
        lightMix,
        light,
        lightRadius,
        lightAmount,
        glow,
        glowRadius,
        glowAmount,
        lensOn,
        rimWidth,
        specular,
        stretch,
        shift,
        shapeScale,
      ]);
}
