import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme/app_theme.dart';
import 'glass_physics.dart';
import 'glass_shader.dart';
import 'render_liquid_glass.dart';

/// Material family of a liquid glass surface (reference kit: clear / tinted /
/// frosted glass).
enum LiquidGlassMaterial { clear, frosted, tinted }

/// Controls whether liquid glass surfaces in a subtree may use the real
/// backdrop-refraction shader.
///
/// Used during page transitions: opacity/slide transforms change the pass
/// origin or skip child repaints, which would invalidate the pass-space rect
/// written to the shader. Disabling refraction there falls back to the
/// painted glass and re-enables the shader once the transition settles.
class LiquidGlassScope extends InheritedWidget {
  const LiquidGlassScope(
      {super.key, required this.enabled, required super.child});

  final bool enabled;

  static bool enabledOf(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<LiquidGlassScope>()
            ?.enabled ??
        true;
  }

  @override
  bool updateShouldNotify(LiquidGlassScope oldWidget) =>
      oldWidget.enabled != enabled;
}

/// App-level liquid glass tuning supplied by the personalisation settings.
///
/// Unlike [LiquidGlassScope] (which temporarily disables shader refraction
/// during page transitions), this config persists user preferences: refraction
/// strength and whether live backdrop shader refraction is allowed at all.
class LiquidGlassConfig extends InheritedWidget {
  const LiquidGlassConfig({
    super.key,
    this.refractionScale = 1,
    this.liveBackdrop = true,
    required super.child,
  });

  final double refractionScale;
  final bool liveBackdrop;

  static LiquidGlassConfig? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<LiquidGlassConfig>();
  }

  static double refractionScaleOf(BuildContext context) {
    return maybeOf(context)?.refractionScale ?? 1;
  }

  static bool liveBackdropOf(BuildContext context) {
    return maybeOf(context)?.liveBackdrop ?? true;
  }

  @override
  bool updateShouldNotify(LiquidGlassConfig oldWidget) {
    return oldWidget.refractionScale != refractionScale ||
        oldWidget.liveBackdrop != liveBackdrop;
  }
}

/// Visual configuration of a [LiquidGlass] surface.
@immutable
class LiquidGlassStyle {
  const LiquidGlassStyle({
    this.material = LiquidGlassMaterial.clear,
    this.tint,
    this.borderRadius = 999,
    this.refraction = 1,
    this.dispersion = 0.12,
    this.rimIntensity = 0.55,
    this.magnification = 0,
    this.frostOverride,
    this.tintOpacity,
    this.shadow = const <BoxShadow>[],
    this.lightDirection = const Offset(-0.35, -0.94),
    this.specular = 1,
    this.rimWidth = 1.1,
  });

  /// Clear glass: bends whatever is behind it, tinted by nothing.
  static LiquidGlassStyle clear({
    double borderRadius = 999,
    double refraction = 1,
    double dispersion = 0.12,
    double rimIntensity = 0.55,
    double magnification = 0,
    Color? tint,
    double? tintOpacity,
    List<BoxShadow> shadow = const <BoxShadow>[],
  }) {
    return LiquidGlassStyle(
      material: LiquidGlassMaterial.clear,
      tint: tint,
      tintOpacity: tintOpacity,
      borderRadius: borderRadius,
      refraction: refraction,
      dispersion: dispersion,
      rimIntensity: rimIntensity,
      magnification: magnification,
      shadow: shadow,
    );
  }

  /// Frosted glass: milky neutral pill (reference Switch knob / resting
  /// slider thumb).
  static LiquidGlassStyle frosted({
    double borderRadius = 999,
    double frost = 0.82,
    double refraction = 0.55,
    double rimIntensity = 0.55,
    List<BoxShadow> shadow = const <BoxShadow>[],
  }) {
    return LiquidGlassStyle(
      material: LiquidGlassMaterial.frosted,
      borderRadius: borderRadius,
      frostOverride: frost,
      refraction: refraction,
      rimIntensity: rimIntensity,
      shadow: shadow,
    );
  }

  /// Tinted glass: a coloured glass surface (selected chip / primary button).
  static LiquidGlassStyle tinted(
    Color tint, {
    double borderRadius = 999,
    double tintOpacity = 0.78,
    double frost = 0.16,
    double refraction = 1,
    double rimIntensity = 0.6,
    List<BoxShadow> shadow = const <BoxShadow>[],
  }) {
    return LiquidGlassStyle(
      material: LiquidGlassMaterial.tinted,
      tint: tint,
      tintOpacity: tintOpacity,
      frostOverride: frost,
      borderRadius: borderRadius,
      refraction: refraction,
      rimIntensity: rimIntensity,
      shadow: shadow,
    );
  }

  final LiquidGlassMaterial material;

  /// Base colour for tinted glass (or an optional tint on clear glass).
  final Color? tint;

  /// Corner radius in logical pixels (>= 999 means a pill/circle).
  final double borderRadius;

  /// Multiplies the reference refraction strength (37 design units).
  final double refraction;

  /// Chromatic dispersion (reference 0.12).
  final double dispersion;

  /// Rim light intensity (reference 0.55).
  final double rimIntensity;

  /// Magnification inside the lens (0 = none).
  final double magnification;

  /// Frost amount override (0 = clear, 1 = flat frosted pill).
  final double? frostOverride;

  /// Tint alpha override (default 0.78 for tinted, 0 for clear/frosted).
  final double? tintOpacity;

  /// Flutter drop shadows painted behind the glass surface.
  final List<BoxShadow> shadow;

  /// Normalised studio light direction for the rim highlight.
  final Offset lightDirection;

  final double specular;
  final double rimWidth;
}

/// Liquid glass visual surface: a real backdrop-refraction shader on Impeller
/// (`ImageFilter.shader` + `BackdropFilter`), with a painted frosted fallback
/// on other renderers (including `flutter test`).
///
/// The glass body fills the widget bounds; [padding] insets [child] inside it.
/// [designHeight] is the logical height that maps to the reference 120-design
/// unit lens and controls how strongly optics (bevel, refraction) scale.
class LiquidGlass extends StatelessWidget {
  const LiquidGlass({
    super.key,
    required this.designHeight,
    this.child,
    this.style = const LiquidGlassStyle(),
    this.padding = EdgeInsets.zero,
    this.press = 0,
    this.glow = 0,
    this.lensOn = 1,
    this.forceFallback = false,
    this.useBackdrop = true,
    this.pressSwell = false,
    this.uniformsOverride,
    this.geometryKey,
  });

  final double designHeight;
  final Widget? child;
  final LiquidGlassStyle style;
  final EdgeInsetsGeometry padding;

  /// Press progress (0..1, may overshoot) driving the pointer light and a
  /// subtle refraction swell.
  final double press;

  /// Press flash progress (0..1) driving the GLOW luminance boost.
  final double glow;

  /// Lens visibility multiplier (0 hides the glass and shadow).
  final double lensOn;

  /// Force the painted fallback (used by disabled controls inside Opacity).
  final bool forceFallback;

  /// Whether this surface may use the live backdrop-refraction shader. Small
  /// controls that are mostly painted glass pass `false` to avoid a full-screen
  /// backdrop flip per control.
  final bool useBackdrop;

  /// Whether press progress swells the glass shape from 96.5% to 100% of its
  /// bounds (pressable buttons/chips). Static panels keep `false` so they fill
  /// their layout box exactly.
  final bool pressSwell;

  /// Optional uniform transform for specialised lenses (slider / switch).
  final GlassUniforms Function(GlassUniforms base, double logicalUnit)?
      uniformsOverride;

  /// Optional value that changes whenever the surface moves or resizes even
  /// if its [GlassUniforms] stay identical (moving slider/switch lenses).
  /// Forces a repaint so the pass-space `uRect` is refreshed.
  final Object? geometryKey;

  GlassUniforms _resolve(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppColors colors = AppTheme.colorsOf(context);
    final bool dark = theme.brightness == Brightness.dark;
    final double dpr = MediaQuery.devicePixelRatioOf(context);
    final double logicalUnit = designHeight / 120.0;
    final double p = press.clamp(0.0, 1.15);
    final double pc = press.clamp(0.0, 1.0);
    final double glowAmount = glow.clamp(0.0, 1.5);

    final Color frostCenterDefault =
        dark ? const Color(0xFF2A2C31) : const Color(0xFFF9FAFC);
    final Color frostEdgeDefault =
        dark ? const Color(0xFF1C1D21) : const Color(0xFFE2E4E9);
    Color frostCenter = frostCenterDefault;
    Color frostEdge = frostEdgeDefault;
    final double frost = style.frostOverride ??
        switch (style.material) {
          LiquidGlassMaterial.clear => 0,
          LiquidGlassMaterial.frosted => 0.82,
          LiquidGlassMaterial.tinted => 0.16,
        };
    final Color tintBase = style.tint ?? scheme.primary;
    double tintAlpha = style.tintOpacity ??
        switch (style.material) {
          LiquidGlassMaterial.tinted => 0.78,
          LiquidGlassMaterial.clear => 0,
          LiquidGlassMaterial.frosted => 0,
        };
    if (style.material == LiquidGlassMaterial.clear &&
        style.tint != null &&
        style.tintOpacity == null) {
      tintAlpha = 0.18;
    }
    if (style.material == LiquidGlassMaterial.tinted) {
      frostCenter = Color.lerp(frostCenter, tintBase, 0.28)!;
      frostEdge = Color.lerp(frostEdge, tintBase, 0.36)!;
    }

    final double radiusDesign =
        style.borderRadius >= 999 ? -1 : style.borderRadius / logicalUnit;
    final GlassOptics optics = GlassOptics.slider;
    final Offset lightDir = style.lightDirection.distance > 0
        ? style.lightDirection / style.lightDirection.distance
        : const Offset(0, -1);
    final double lightRadiusLogical = (0.9 * designHeight).clamp(36.0, 180.0);
    final double lightAmount = pc * (dark ? 0.16 : 0.30);
    final double glowRadiusDesign = 1.65 * 120.0;
    final double glowLift = (glowAmount * 2.6).clamp(0.0, 3.55);

    GlassUniforms uniforms = GlassUniforms(
      unit: logicalUnit * dpr,
      logicalUnit: logicalUnit,
      radius: radiusDesign,
      bevel: optics.bevelWidth * (1 + 0.12 * pc),
      refract: optics.refraction *
          style.refraction *
          LiquidGlassConfig.refractionScaleOf(context) *
          (1 + 0.22 * pc),
      mag: style.magnification * pc,
      disp: style.dispersion,
      frost: frost,
      frostCenter: frostCenter,
      frostEdge: frostEdge,
      surface: colors.page,
      tint: tintBase.withValues(alpha: tintAlpha.clamp(0.0, 1.0)),
      topRefl: optics.topReflection,
      inner: optics.innerShading,
      rim: optics.rimIntensity * style.rimIntensity,
      caustic: optics.causticStrength,
      lightDir: lightDir,
      lightMix: 0,
      light: Offset.zero,
      lightRadius: lightRadiusLogical / logicalUnit,
      lightAmount: lightAmount,
      glow: Offset.zero,
      glowRadius: glowRadiusDesign,
      glowAmount: glowLift,
      lensOn: lensOn,
      rimWidth: style.rimWidth,
      specular: style.specular,
      shapeScale: pressSwell ? (0.965 + 0.035 * p).clamp(0.92, 1.0) : 1,
    );
    if (uniformsOverride != null) {
      uniforms = uniformsOverride!(uniforms, logicalUnit);
    }
    return uniforms;
  }

  @override
  Widget build(BuildContext context) {
    final GlassUniforms uniforms = _resolve(context);
    Widget surface = LiquidGlassBackdrop(
      uniforms: uniforms,
      borderRadius: style.borderRadius,
      forceFallback: forceFallback || !useBackdrop,
      geometryKey: geometryKey,
      child: padding == EdgeInsets.zero
          ? child
          : Padding(padding: padding, child: child),
    );
    if (style.shadow.isNotEmpty) {
      surface = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(style.borderRadius),
          boxShadow: style.shadow,
        ),
        child: surface,
      );
    }
    return surface;
  }
}

/// The backdrop-refraction layer plus its optional child. Sizes itself to the
/// child (or fills its tight constraints when [child] is null).
///
/// On Impeller this pushes a [RenderLiquidGlassFilter] (a real backdrop
/// refraction shader); elsewhere (flutter test / Skia / when disabled) it
/// paints the frosted glass fallback.
class LiquidGlassBackdrop extends StatefulWidget {
  const LiquidGlassBackdrop({
    super.key,
    required this.uniforms,
    required this.borderRadius,
    this.child,
    this.forceFallback = false,
    this.geometryKey,
  });

  final GlassUniforms uniforms;
  final double borderRadius;
  final Widget? child;
  final Object? geometryKey;

  /// Always use the painted fallback (e.g. disabled controls wrapped in
  /// [Opacity], which would put the backdrop in a different pass).
  final bool forceFallback;

  @override
  State<LiquidGlassBackdrop> createState() => _LiquidGlassBackdropState();
}

class _LiquidGlassBackdropState extends State<LiquidGlassBackdrop> {
  final GlobalKey _filterKey = GlobalKey();
  ScrollPosition? _scrollPosition;
  bool _loadScheduled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _attachScrollListener();
    _maybeLoadShader();
  }

  @override
  void didUpdateWidget(covariant LiquidGlassBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.forceFallback != widget.forceFallback) {
      _maybeLoadShader();
    }
  }

  @override
  void dispose() {
    _scrollPosition?.removeListener(_onScroll);
    _scrollPosition = null;
    super.dispose();
  }

  void _maybeLoadShader() {
    if (!GlassShaders.filterSupported || GlassShaders.ready) return;
    if (widget.forceFallback ||
        !LiquidGlassScope.enabledOf(context) ||
        !LiquidGlassConfig.liveBackdropOf(context)) {
      return;
    }
    if (_loadScheduled) return;
    _loadScheduled = true;
    GlassShaders.ensureLoaded().then((bool ok) {
      _loadScheduled = false;
      if (mounted && ok) setState(() {});
    });
  }

  void _attachScrollListener() {
    final ScrollableState? scrollable = Scrollable.maybeOf(context);
    final ScrollPosition? next = scrollable?.position;
    if (identical(next, _scrollPosition)) return;
    _scrollPosition?.removeListener(_onScroll);
    _scrollPosition = next;
    _scrollPosition?.addListener(_onScroll);
  }

  void _onScroll() {
    final RenderObject? render = _filterKey.currentContext?.findRenderObject();
    if (render is RenderLiquidGlassFilter) {
      render.markNeedsPaint();
    }
  }

  bool _canUseShader(BuildContext context) {
    return GlassShaders.ready &&
        !widget.forceFallback &&
        LiquidGlassScope.enabledOf(context) &&
        LiquidGlassConfig.liveBackdropOf(context);
  }

  @override
  Widget build(BuildContext context) {
    final Widget layer;
    if (_canUseShader(context)) {
      final double dpr = MediaQuery.devicePixelRatioOf(context);
      // ClipRect bounds the BackdropFilterLayer's paint_bounds to this
      // widget; without it an empty child would make the layer coverage fall
      // back to the whole cull rect. The shader itself keeps the rounded mask.
      layer = ClipRect(
        child: LiquidGlassFilter(
          key: _filterKey,
          uniforms: widget.uniforms,
          devicePixelRatio: dpr,
          geometryKey: widget.geometryKey,
          child: const SizedBox.expand(),
        ),
      );
    } else {
      layer = CustomPaint(
        painter: _GlassFallbackPainter(widget.uniforms),
        child: const SizedBox.expand(),
      );
    }
    final Widget? child = widget.child;
    if (child == null) {
      return IgnorePointer(child: layer);
    }
    return Stack(
      fit: StackFit.passthrough,
      children: <Widget>[
        Positioned.fill(child: IgnorePointer(child: layer)),
        child,
      ],
    );
  }
}

/// Painted approximation of the liquid glass look for renderers without
/// `ImageFilter.shader` (flutter test / Skia) and as a graceful fallback.
class _GlassFallbackPainter extends CustomPainter {
  const _GlassFallbackPainter(this.u);

  final GlassUniforms u;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final double sc = u.shapeScale.clamp(0.5, 1.0);
    final Rect rect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: size.width * sc,
      height: size.height * sc,
    );
    final Size bodySize = rect.size;
    final double rawRadius =
        u.radius < 0 ? bodySize.shortestSide / 2 : u.radius * u.logicalUnit;
    final double radius = rawRadius.clamp(0.0, bodySize.shortestSide / 2);
    final RRect rr = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    final bool dark = u.surface.computeLuminance() < 0.45;
    final double frost = u.frost.clamp(0.0, 1.0);
    final double tintA = u.tint.a.clamp(0.0, 1.0);

    Color top;
    Color bottom;
    if (frost > 0.05) {
      top = Color.lerp(u.frostCenter, Colors.white, dark ? 0.05 : 0.25)!;
      bottom = Color.lerp(u.frostEdge, Colors.black, dark ? 0.0 : 0.04)!;
      final double alpha =
          ((dark ? 0.42 : 0.50) + 0.42 * frost).clamp(0.0, 0.93);
      top = top.withValues(alpha: alpha);
      bottom = bottom.withValues(alpha: alpha);
    } else {
      final Color sheen = dark ? const Color(0xFF8A93A5) : Colors.white;
      top = sheen.withValues(alpha: dark ? 0.18 : 0.32);
      bottom = sheen.withValues(alpha: dark ? 0.07 : 0.12);
    }

    canvas.save();
    canvas.clipRRect(rr);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[top, bottom],
        ).createShader(rect),
    );

    if (tintA > 0.001) {
      final Color baseTint = u.tint.withValues(alpha: 1);
      final Color tintTop = Color.lerp(
        baseTint,
        Colors.white,
        dark ? 0.18 : 0.28,
      )!
          .withValues(alpha: tintA);
      final Color tintBottom = Color.lerp(
        baseTint,
        Colors.black,
        dark ? 0.18 : 0.10,
      )!
          .withValues(alpha: tintA);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[tintTop, tintBottom],
          ).createShader(rect),
      );
    }

    // Top sheen band.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            Colors.white.withValues(alpha: dark ? 0.20 : 0.40),
            Colors.white.withValues(alpha: 0.0),
          ],
          stops: const <double>[0.0, 0.55],
        ).createShader(rect),
    );

    // Specular highlight near the top-left edge.
    final Rect spec = Rect.fromLTWH(
      bodySize.width * 0.07,
      bodySize.height * 0.05,
      bodySize.width * 0.62,
      math.max(2.0, bodySize.height * 0.34),
    );
    canvas.drawOval(
      spec,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Colors.white.withValues(alpha: dark ? 0.26 : 0.52),
            Colors.white.withValues(alpha: 0.0),
          ],
        ).createShader(spec),
    );

    // Warm caustic near the lower bezel.
    if (u.caustic > 0.001) {
      final Offset c = Offset(bodySize.width * 0.80, bodySize.height * 0.92);
      final double cr = math.min(bodySize.width, bodySize.height) * 0.72;
      canvas.drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.radial(c, cr, <Color>[
            const Color(0xFFFFF0E0).withValues(
              alpha: (u.caustic * 1.15).clamp(0.0, 0.32),
            ),
            const Color(0x00000000),
          ]),
      );
    }

    // Press glow (GLOW): white bloom at the press point.
    if (u.glowAmount > 0.001) {
      final Offset gc = rect.center + u.glow * u.logicalUnit;
      final double gr = math.max(1.0, u.glowRadius * u.logicalUnit * 0.55);
      final double ga = (u.glowAmount / 3.55 * 0.52).clamp(0.0, 0.55);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.radial(gc, gr, <Color>[
            Colors.white.withValues(alpha: ga),
            Colors.white.withValues(alpha: 0.0),
          ]),
      );
    }

    // Pointer light (LIGHT): soft white near the pointer.
    if (u.lightAmount > 0.001) {
      final Offset lc = rect.center + u.light * u.logicalUnit;
      final double lr = math.max(1.0, u.lightRadius * u.logicalUnit);
      final double la = (u.lightAmount * 0.85).clamp(0.0, 0.5);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.radial(lc, lr, <Color>[
            Colors.white.withValues(alpha: la),
            Colors.white.withValues(alpha: 0.0),
          ]),
      );
    }
    canvas.restore();

    // Rim light: brighter along the top-left, cool bounce bottom-right.
    final Paint rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          Colors.white.withValues(alpha: dark ? 0.58 : 0.94),
          Colors.white.withValues(alpha: dark ? 0.12 : 0.34),
          Colors.white.withValues(alpha: dark ? 0.05 : 0.12),
          Colors.white.withValues(alpha: dark ? 0.34 : 0.58),
        ],
        stops: const <double>[0.0, 0.34, 0.64, 1.0],
      ).createShader(rect);
    canvas.drawRRect(rr.deflate(0.65), rim);

    // Faint outer hairline so light glass separates from light pages.
    canvas.drawRRect(
      rr.deflate(0.25),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.6
        ..color = (dark ? Colors.black : Colors.black).withValues(
          alpha: dark ? 0.22 : 0.07,
        ),
    );
  }

  @override
  bool shouldRepaint(covariant _GlassFallbackPainter oldDelegate) {
    return oldDelegate.u != u;
  }
}

/// Animated press + glow values exposed by [GlassPressRegion].
@immutable
class GlassPressValues {
  const GlassPressValues(this.press, this.glow);

  final double press;
  final double glow;

  static const GlassPressValues idle = GlassPressValues(0, 0);
}

/// Tracks pointer presses and drives liquid-glass press/glow springs.
///
/// It only observes pointer events; taps/toggles stay with the wrapped child
/// (e.g. [ChoiceChip], [Slider]) or with [LiquidGlassButton]'s gesture
/// detector.
class GlassPressRegion extends StatefulWidget {
  const GlassPressRegion({
    super.key,
    required this.builder,
    this.enabled = true,
    this.child,
  });

  final Widget Function(
    BuildContext context,
    GlassPressValues values,
    Widget? child,
  ) builder;
  final bool enabled;
  final Widget? child;

  @override
  State<GlassPressRegion> createState() => _GlassPressRegionState();
}

class _GlassPressRegionState extends State<GlassPressRegion>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<GlassPressValues> _values =
      ValueNotifier<GlassPressValues>(GlassPressValues.idle);
  final GlassSpring _pressSpring = GlassSpring();
  final GlassSpring _glowSpring = GlassSpring();
  Duration _lastElapsed = Duration.zero;
  bool _pressed = false;
  int _activePointers = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _values.dispose();
    super.dispose();
  }

  void _start() {
    if (_ticker.isActive) return;
    _lastElapsed = Duration.zero;
    _ticker.start();
  }

  void _setPressed(bool down) {
    if (!widget.enabled) return;
    if (down) {
      _activePointers++;
      _pressed = true;
    } else {
      if (_activePointers > 0) _activePointers--;
      if (_activePointers == 0) _pressed = false;
    }
    if (mounted && MediaQuery.disableAnimationsOf(context)) {
      _pressSpring.reset(_pressed ? 1 : 0);
      _glowSpring.reset(_pressed ? 1 : 0);
      _values.value = GlassPressValues(_pressSpring.x, _glowSpring.x);
      return;
    }
    _start();
  }

  void _onTick(Duration elapsed) {
    final double rawDt = (elapsed - _lastElapsed).inMicroseconds / 1e6;
    _lastElapsed = elapsed;
    final double dt =
        rawDt <= 0 ? 1 / 60 : rawDt.clamp(1 / 240, 1 / 30).toDouble();
    final bool pressMoving = _pressSpring.step(
      _pressed ? 1 : 0,
      GlassSprings.pressOmega,
      GlassSprings.pressZeta,
      dt,
    );
    final double glowOmega = _pressed ? 42 : 7.0;
    final double glowZeta = _pressed ? 0.72 : 0.95;
    final bool glowMoving = _glowSpring.step(
      _pressed ? 1 : 0,
      glowOmega,
      glowZeta,
      dt,
    );
    _values.value = GlassPressValues(_pressSpring.x, _glowSpring.x);
    if (!pressMoving && !glowMoving) {
      _pressSpring.reset(_pressed ? 1 : 0);
      _glowSpring.reset(_pressed ? 1 : 0);
      _values.value = GlassPressValues(_pressSpring.x, _glowSpring.x);
      _ticker.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown:
          widget.enabled ? (PointerDownEvent _) => _setPressed(true) : null,
      onPointerUp:
          widget.enabled ? (PointerUpEvent _) => _setPressed(false) : null,
      onPointerCancel:
          widget.enabled ? (PointerCancelEvent _) => _setPressed(false) : null,
      child: ValueListenableBuilder<GlassPressValues>(
        valueListenable: _values,
        child: widget.child,
        builder:
            (BuildContext context, GlassPressValues values, Widget? child) {
          return widget.builder(context, values, child);
        },
      ),
    );
  }
}

/// A pressable liquid glass button with spring swell and press glow.
class LiquidGlassButton extends StatelessWidget {
  const LiquidGlassButton({
    super.key,
    required this.child,
    required this.designHeight,
    this.onTap,
    this.onLongPress,
    this.style = const LiquidGlassStyle(),
    this.padding = EdgeInsets.zero,
    this.enabled = true,
    this.tooltip,
    this.semanticLabel,
    this.useBackdrop = true,
  });

  final Widget child;
  final double designHeight;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final LiquidGlassStyle style;
  final EdgeInsetsGeometry padding;
  final bool enabled;
  final String? tooltip;
  final String? semanticLabel;
  final bool useBackdrop;

  @override
  Widget build(BuildContext context) {
    final bool interactive = enabled && (onTap != null || onLongPress != null);
    Widget button = GlassPressRegion(
      enabled: interactive,
      builder: (
        BuildContext context,
        GlassPressValues values,
        Widget? _,
      ) {
        return LiquidGlass(
          designHeight: designHeight,
          style: style,
          padding: padding,
          press: values.press,
          glow: values.glow,
          lensOn: enabled ? 1 : 0.55,
          useBackdrop: useBackdrop,
          pressSwell: true,
          child: child,
        );
      },
    );
    button = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: interactive ? onTap : null,
      onLongPress: interactive ? onLongPress : null,
      child: button,
    );
    if (semanticLabel != null) {
      button = Semantics(
        button: true,
        enabled: interactive,
        label: semanticLabel,
        child: button,
      );
    }
    if (tooltip != null) {
      button = Tooltip(message: tooltip!, child: button);
    }
    return button;
  }
}
