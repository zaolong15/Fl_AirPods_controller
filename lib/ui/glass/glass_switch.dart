import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme/app_theme.dart';
import 'glass_physics.dart';
import 'glass_shader.dart';
import 'liquid_glass.dart';

/// Liquid glass switch ported from the reference kit's `Switch`
/// (`controls/Switch.tsx`): a pill track with an accent fill and a frosted
/// knob that swells into a clear glass lens while it crosses the track, then
/// settles back into a frosted pill.
class GlassSwitch extends StatefulWidget {
  const GlassSwitch({
    super.key,
    required this.value,
    required this.enabled,
    this.height = 30,
  });

  final bool value;
  final bool enabled;

  /// Track height in logical pixels (reference sizes: 22 / 28 / 36).
  final double height;

  @override
  State<GlassSwitch> createState() => _GlassSwitchState();
}

class _GlassSwitchState extends State<GlassSwitch>
    with SingleTickerProviderStateMixin {
  // Reference Switch design units: track 137 x 60, knob 81 x 51.
  static const double _trackW = 137;
  static const double _trackH = 60;
  static const double _knobW = 81;
  static const double _knobH = 51;
  static const double _pad = (_trackH - _knobH) / 2;
  static const double _travel = _trackW - _knobW - _pad * 2;
  static const double _lensScale = 1.55;
  static const double _refraction = 26;

  late final Ticker _ticker;
  final GlassSpring _pos = GlassSpring();
  final GlassSpring _press = GlassSpring();
  Duration _lastElapsed = Duration.zero;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _pos.reset(widget.value ? 1 : 0);
  }

  @override
  void didUpdateWidget(covariant GlassSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _startTicker();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _startTicker() {
    if (_ticker.isActive) return;
    _lastElapsed = Duration.zero;
    _ticker.start();
  }

  void _setPressed(bool down) {
    if (!widget.enabled) return;
    _pressed = down;
    _startTicker();
  }

  void _onTick(Duration elapsed) {
    final double rawDt = (elapsed - _lastElapsed).inMicroseconds / 1e6;
    _lastElapsed = elapsed;
    final double dt =
        rawDt <= 0 ? 1 / 60 : rawDt.clamp(1 / 240, 1 / 30).toDouble();
    final double target = widget.value ? 1 : 0;
    final bool travelling = (_pos.x - target).abs() > 0.08 && widget.enabled;
    final bool reduceMotion =
        mounted && MediaQuery.disableAnimationsOf(context);
    final bool posMoving;
    final bool pressMoving;
    if (reduceMotion) {
      _pos.reset(target);
      _press.reset(_pressed ? 1 : 0);
      posMoving = false;
      pressMoving = false;
    } else {
      posMoving = _pos.step(
        target,
        GlassSprings.switchOmega,
        GlassSprings.switchZeta,
        dt,
      );
      pressMoving = _press.step(
        _pressed || travelling ? 1 : 0,
        GlassSprings.pressOmega,
        GlassSprings.pressZeta,
        dt,
      );
    }
    if (mounted) setState(() {});
    if (!posMoving && !pressMoving) {
      _ticker.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppColors colors = AppTheme.colorsOf(context);
    final bool dark = theme.brightness == Brightness.dark;
    final double dpr = MediaQuery.devicePixelRatioOf(context);
    final double unit = widget.height / _trackH;
    final double width = _trackW * unit;
    final double pos = saturate(_pos.x);
    final double press = _press.x;
    final bool travelling = (_pos.x - (widget.value ? 1 : 0)).abs() > 0.02;
    final bool liveLens =
        widget.enabled && (_pressed || travelling || press > 0.015);

    // Scale the hero slider optics to the held knob lens (reference Switch).
    final double opticsK = (_knobH * _lensScale) / 120;
    final GlassOptics optics = GlassOptics.slider.scaled(opticsK).copyWith(
          refraction: _refraction,
          cornerRadius: 999,
        );
    final GlassLensState lens = pressedLens(
      press: press,
      rest: (w: _knobW, h: _knobH),
      lens: (w: _knobW * _lensScale, h: _knobH * _lensScale),
      frostAtRest: 1,
      optics: optics,
    );
    final double centerX = (_pad + _knobW / 2 + pos * _travel) * unit;
    final double centerY = _trackH / 2 * unit;
    final double lensW = lens.hx * 2 * unit;
    final double lensH = lens.hy * 2 * unit;
    final double lensRadius = lens.radius * unit;
    final double shadowAlpha =
        (lens.shadowOpacity * (dark ? 2.0 : 1.0)).clamp(0.0, 0.35);

    final GlassUniforms lensUniforms = GlassUniforms(
      unit: unit * dpr,
      logicalUnit: unit,
      radius: lens.radius,
      bevel: lens.bevel,
      refract: lens.refract * LiquidGlassConfig.refractionScaleOf(context),
      mag: lens.mag,
      disp: lens.disp,
      frost: lens.frost,
      frostCenter: const Color(0xFFFFFFFF),
      frostEdge: const Color(0xFFE9EBEF),
      surface: colors.page,
      tint: const Color(0x00000000),
      topRefl: lens.topRefl,
      inner: lens.inner,
      rim: lens.rim,
      caustic: lens.caustic,
      lightDir: const Offset(-0.35, -0.94) / 0.99,
      lightMix: 0,
      light: Offset.zero,
      lightRadius: (0.9 * _knobW * _lensScale) / 1.0,
      lightAmount:
          saturate(press) * (dark ? 0.16 : 0.30) * (widget.enabled ? 1 : 0),
      glow: Offset.zero,
      glowRadius: 1,
      glowAmount: 0,
      lensOn: 1,
      rimWidth: 1.1,
      specular: 1,
    );

    final Color accent = widget.enabled
        ? scheme.primary
        : scheme.onSurface.withValues(alpha: 0.28);
    final Color track =
        dark ? const Color(0xFF34353B) : const Color(0xFFC6C5C9);

    final Widget content = SizedBox(
      width: width,
      height: widget.height,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Positioned.fill(
            child: CustomPaint(
              painter: _GlassSwitchTrackPainter(
                inactive: track,
                accent: accent,
                fillOpacity: pos,
                dark: dark,
              ),
            ),
          ),
          Positioned(
            left: centerX - lensW / 2,
            top: centerY - lensH / 2,
            width: lensW,
            height: lensH,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(lensRadius),
                  boxShadow: shadowAlpha > 0.004
                      ? <BoxShadow>[
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: shadowAlpha,
                            ),
                            blurRadius: lens.shadowSoftness * unit,
                            offset: Offset(0, lens.shadowOffset * unit),
                          ),
                        ]
                      : const <BoxShadow>[],
                ),
                child: LiquidGlassBackdrop(
                  uniforms: lensUniforms,
                  borderRadius: lensRadius,
                  forceFallback: !liveLens,
                  geometryKey: (
                    centerX - lensW / 2,
                    centerY - lensH / 2,
                    lensW,
                    lensH,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown:
          widget.enabled ? (PointerDownEvent _) => _setPressed(true) : null,
      onPointerUp:
          widget.enabled ? (PointerUpEvent _) => _setPressed(false) : null,
      onPointerCancel:
          widget.enabled ? (PointerCancelEvent _) => _setPressed(false) : null,
      // Wrapping an enabled live lens in Opacity creates a repaint boundary
      // that can move the layer without refreshing uRect; only the disabled
      // (fallback) state is dimmed here.
      child: widget.enabled ? content : Opacity(opacity: 0.55, child: content),
    );
  }
}

class _GlassSwitchTrackPainter extends CustomPainter {
  const _GlassSwitchTrackPainter({
    required this.inactive,
    required this.accent,
    required this.fillOpacity,
    required this.dark,
  });

  final Color inactive;
  final Color accent;
  final double fillOpacity;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final RRect rr = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.height / 2),
    );
    canvas.drawRRect(rr, Paint()..color = inactive);
    if (fillOpacity > 0.001) {
      canvas.drawRRect(
        rr,
        Paint()..color = accent.withValues(alpha: fillOpacity.clamp(0.0, 1.0)),
      );
    }
    // Subtle inner top highlight so the flat track reads as a soft well.
    final Rect sheen = Rect.fromLTWH(
      size.height * 0.28,
      1,
      math.max(0, size.width - size.height * 0.56),
      size.height * 0.34,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(sheen, Radius.circular(sheen.height / 2)),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            Colors.white.withValues(alpha: dark ? 0.12 : 0.34),
            Colors.white.withValues(alpha: 0.0),
          ],
        ).createShader(sheen),
    );
  }

  @override
  bool shouldRepaint(covariant _GlassSwitchTrackPainter oldDelegate) {
    return oldDelegate.inactive != inactive ||
        oldDelegate.accent != accent ||
        oldDelegate.fillOpacity != fillOpacity ||
        oldDelegate.dark != dark;
  }
}
