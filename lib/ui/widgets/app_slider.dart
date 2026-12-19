import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../glass/glass_physics.dart';
import '../glass/glass_shader.dart';
import '../glass/liquid_glass.dart';
import '../theme/app_theme.dart';

/// A Material [Slider] whose track and thumb are drawn as liquid glass.
///
/// Port of the reference kit's `RangeSlider` (`controls/RangeSlider.tsx`):
/// the resting thumb is a frosted white pill; pressing it runs the press
/// spring and expands it into a clear glass lens that refracts the track and
/// page behind it (with chromatic dispersion and rim light) while sliding
/// along a smooth value spring. The invisible Material [Slider] on top keeps
/// gestures, keyboard control, semantics and the [Slider] widget contract used
/// by tests.
class AppSlider extends StatefulWidget {
  const AppSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 100,
    this.divisions,
    this.onChangeEnd,
    this.enabled = true,
  });

  final double value;
  final ValueChanged<double> onChanged;
  final double min;
  final double max;
  final int? divisions;
  final ValueChanged<double>? onChangeEnd;
  final bool enabled;

  @override
  State<AppSlider> createState() => _AppSliderState();
}

class _AppSliderState extends State<AppSlider>
    with SingleTickerProviderStateMixin {
  // Reference RangeSlider design geometry (hero lens: 245 x 120 design units).
  static const double _rowHeight = 44;
  static const double _slack = 22;
  static const double _designLensHeight = 120;
  static const double _restW = 132;
  static const double _restH = 68;
  static const double _lensW = 245;
  static const double _lensH = 120;
  static const double _trackDesignHeight = 32;

  late final Ticker _ticker;
  final GlassSpring _valueSpring = GlassSpring();
  final GlassSpring _pressSpring = GlassSpring();
  Duration _lastElapsed = Duration.zero;
  bool _pressed = false;

  double get _fraction {
    final double range = widget.max - widget.min;
    if (range <= 0) return 0;
    return ((widget.value.clamp(widget.min, widget.max)) - widget.min) / range;
  }

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _valueSpring.reset(_fraction);
  }

  @override
  void didUpdateWidget(covariant AppSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value ||
        oldWidget.min != widget.min ||
        oldWidget.max != widget.max) {
      if ((_valueSpring.x - _fraction).abs() > 1e-4 || _pressSpring.x > 1e-3) {
        _startTicker();
      }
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

  void _onTick(Duration elapsed) {
    final double rawDt = (elapsed - _lastElapsed).inMicroseconds / 1e6;
    _lastElapsed = elapsed;
    final double dt =
        rawDt <= 0 ? 1 / 60 : rawDt.clamp(1 / 240, 1 / 30).toDouble();
    final bool reduceMotion =
        mounted && MediaQuery.disableAnimationsOf(context);
    final bool valueMoving;
    final bool pressMoving;
    if (reduceMotion) {
      _valueSpring.reset(_fraction);
      _pressSpring.reset(_pressed ? 1 : 0);
      valueMoving = false;
      pressMoving = false;
    } else {
      valueMoving = _valueSpring.step(_fraction, 30, 1, dt);
      pressMoving = _pressSpring.step(
        _pressed ? 1 : 0,
        GlassSprings.pressOmega,
        GlassSprings.pressZeta,
        dt,
      );
    }
    if (mounted) setState(() {});
    if (!valueMoving && !pressMoving) {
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
    final double designUnit = _rowHeight / _designLensHeight;
    final double safeValue =
        widget.value.clamp(widget.min, widget.max).toDouble();
    final double fraction = _valueSpring.x.clamp(0.0, 1.0);

    final GlassOptics optics = GlassOptics.slider;
    final GlassLensState lens = pressedLens(
      press: _pressSpring.x,
      rest: (w: _restW, h: _restH),
      lens: (w: _lensW, h: _lensH),
      frostAtRest: widget.enabled ? 0.88 : 0.55,
      optics: optics,
    );
    final double pc = saturate(_pressSpring.x);
    final bool liveLens =
        widget.enabled && (_pressed || _pressSpring.x > 0.015);
    final double activeAlpha = widget.enabled ? 1.0 : 0.28;

    final double trackHeight = _trackDesignHeight * designUnit;
    final double centerY = _rowHeight / 2;
    final Offset lightDir =
        const Offset(-0.35, -0.94) / const Offset(-0.35, -0.94).distance;
    final double lightRadiusDesign =
        ((0.9 * _lensW * designUnit).clamp(36.0, 180.0)) / designUnit;

    final GlassUniforms lensUniforms = GlassUniforms(
      unit: designUnit * dpr,
      logicalUnit: designUnit,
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
      lightDir: lightDir,
      lightMix: 0,
      light: Offset.zero,
      lightRadius: lightRadiusDesign,
      lightAmount: pc * (dark ? 0.16 : 0.30),
      glow: Offset.zero,
      glowRadius: 1,
      glowAmount: 0,
      lensOn: 1,
      rimWidth: 1.1,
      specular: 1,
    );

    return SizedBox(
      height: _rowHeight,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double width = constraints.maxWidth;
          final double trackWidth = (width - _slack * 2).clamp(1.0, width);
          final double inset = lens.hx * (1 - 0.44 * pc);
          final double centerX =
              _slack + (fraction * trackWidth).clamp(inset, trackWidth - inset);
          final double lensW = lens.hx * 2 * designUnit;
          final double lensH = lens.hy * 2 * designUnit;
          final double lensRadius = lens.radius * designUnit;
          final double shadowAlpha =
              (lens.shadowOpacity * (dark ? 2.0 : 1.0)).clamp(0.0, 0.35);

          final Widget lensWidget = SizedBox(
            width: lensW,
            height: lensH,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(lensRadius),
                boxShadow: shadowAlpha > 0.004
                    ? <BoxShadow>[
                        BoxShadow(
                          color: Colors.black.withValues(alpha: shadowAlpha),
                          blurRadius: lens.shadowSoftness * designUnit,
                          offset: Offset(0, lens.shadowOffset * designUnit),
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
          );

          return Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _GlassSliderTrackPainter(
                      inset: _slack,
                      height: trackHeight,
                      centerY: centerY,
                      fraction: fraction,
                      active: scheme.primary.withValues(alpha: activeAlpha),
                      inactive: colors.inset.withValues(
                        alpha: widget.enabled ? 1 : 0.5,
                      ),
                      highlight: Colors.white.withValues(
                        alpha: dark ? 0.10 : 0.28,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: centerX - lensW / 2,
                top: centerY - lensH / 2,
                width: lensW,
                height: lensH,
                child: IgnorePointer(
                  // Keep the enabled live lens free of Opacity so its
                  // repaint boundary cannot freeze the shader's uRect.
                  child: widget.enabled
                      ? lensWidget
                      : Opacity(opacity: 0.6, child: lensWidget),
                ),
              ),
              Positioned.fill(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 0,
                    trackShape: const _FullWidthSliderTrackShape(
                      inset: _slack,
                    ),
                    thumbShape: SliderComponentShape.noThumb,
                    overlayShape: SliderComponentShape.noOverlay,
                    tickMarkShape: SliderTickMarkShape.noTickMark,
                    showValueIndicator: ShowValueIndicator.never,
                    activeTrackColor: Colors.transparent,
                    inactiveTrackColor: Colors.transparent,
                    disabledActiveTrackColor: Colors.transparent,
                    disabledInactiveTrackColor: Colors.transparent,
                    thumbColor: Colors.transparent,
                    overlayColor: Colors.transparent,
                  ),
                  child: Slider(
                    value: safeValue,
                    min: widget.min,
                    max: widget.max,
                    divisions: widget.divisions,
                    onChanged: widget.enabled ? widget.onChanged : null,
                    onChangeStart: widget.enabled
                        ? (double _) {
                            _pressed = true;
                            _startTicker();
                          }
                        : null,
                    onChangeEnd: widget.enabled
                        ? (double value) {
                            _pressed = false;
                            _startTicker();
                            widget.onChangeEnd?.call(value);
                          }
                        : null,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Invisible track shape that makes the Material [Slider] map the whole
/// pointer/track range between the left and right glass insets.
class _FullWidthSliderTrackShape extends SliderTrackShape
    with BaseSliderTrackShape {
  const _FullWidthSliderTrackShape({required this.inset});

  final double inset;

  @override
  bool get isRounded => false;

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final double left = offset.dx + inset;
    final double right = offset.dx + parentBox.size.width - inset;
    final double width = right - left;
    return Rect.fromLTWH(
      left,
      offset.dy + parentBox.size.height / 2 - 1,
      width < 0 ? 0 : width,
      2,
    );
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 2,
  }) {
    // Painting is done by _GlassSliderTrackPainter beneath the glass lens.
  }
}

class _GlassSliderTrackPainter extends CustomPainter {
  const _GlassSliderTrackPainter({
    required this.inset,
    required this.height,
    required this.centerY,
    required this.fraction,
    required this.active,
    required this.inactive,
    required this.highlight,
  });

  final double inset;
  final double height;
  final double centerY;
  final double fraction;
  final Color active;
  final Color inactive;
  final Color highlight;

  @override
  void paint(Canvas canvas, Size size) {
    final double left = inset;
    final double right = size.width - inset;
    if (right <= left) return;
    final double top = centerY - height / 2;
    final Radius radius = Radius.circular(height / 2);
    final RRect full = RRect.fromLTRBR(left, top, right, top + height, radius);
    canvas.drawRRect(full, Paint()..color = inactive);

    // Subtle inner shadow along the top of the inactive track for depth.
    final Rect highlightRect = Rect.fromLTRB(left, top + 0.6, right, top + 1.4);
    canvas.drawRect(
      highlightRect,
      Paint()..color = highlight.withValues(alpha: highlight.a * 0.6),
    );

    final double fillEnd = left + fraction * (right - left);
    if (fillEnd > left) {
      final double end = (left + height) > fillEnd ? left + height : fillEnd;
      final double clampedEnd = end > right ? right : end;
      final RRect fill = RRect.fromLTRBR(
        left,
        top,
        clampedEnd,
        top + height,
        radius,
      );
      final Paint paint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: <Color>[active, active.withValues(alpha: active.a * 0.92)],
        ).createShader(Rect.fromLTRB(left, top, clampedEnd, top + height));
      canvas.drawRRect(fill, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _GlassSliderTrackPainter oldDelegate) {
    return oldDelegate.inset != inset ||
        oldDelegate.height != height ||
        oldDelegate.centerY != centerY ||
        oldDelegate.fraction != fraction ||
        oldDelegate.active != active ||
        oldDelegate.inactive != inactive ||
        oldDelegate.highlight != highlight;
  }
}
