import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'glass_physics.dart';
import 'glass_shader.dart';
import 'liquid_glass.dart';

/// A draggable liquid-glass segmented slider (reference `GlassLens`:
/// travelling clear lens, drag-follow, swell while travelling, spring snap).
///
/// Used for the bottom tab dock and the noise-mode selector. Children (tabs
/// or chips) are supplied as an [overlay] of equal-width segments; the glass
/// lens sits behind them and follows the finger:
///
/// * tap/touch swells the lens in place;
/// * dragging slides the lens with the finger (`SPRINGS.drag`), stretching it
///   along its velocity like the reference RangeSlider and ticking a
///   selection haptic when crossing a segment centre; selection is committed
///   on release (reference GlassLens behaviour) so pages/commands only fire
///   once per deliberate choice;
/// * releasing snaps to the nearest segment, or one step in the flick
///   direction on a short fast swipe (`SPRINGS.slide`);
/// * while travelling the lens swells by `swellWidth` / `swellHeight`.
///
/// Reduced-motion snaps everything immediately. The children keep their own
/// Material/Material-state contracts (`NavigationBar`, `ChoiceChip`, ...).
class GlassSegmentedControl extends StatefulWidget {
  const GlassSegmentedControl({
    super.key,
    required this.itemCount,
    required this.selectedIndex,
    required this.onSelected,
    required this.overlay,
    required this.height,
    this.enabled = true,
    this.background,
    this.panelStyle,
    this.panelUseBackdrop = true,
    this.lensStyle,
    this.lensHorizontalInset = 6,
    this.lensVerticalInset = 6,
    this.swellWidth = 0.12,
    this.swellHeight = 0.35,
    this.maxLensWidth,
    this.flickVelocity = 420,
    this.liveBackdrop = true,
  }) : assert(itemCount > 0);

  final int itemCount;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final Widget overlay;
  final double height;
  final bool enabled;

  /// Optional painted background behind the panel/lens (e.g. a seeded
  /// gradient wash for the noise-mode deck).
  final Widget? background;

  /// Optional glass panel filling the control (e.g. the dock capsule).
  final LiquidGlassStyle? panelStyle;

  /// Whether the panel itself refracts the backdrop; set false to keep only
  /// the moving lens live (fewer full-screen backdrop copies).
  final bool panelUseBackdrop;

  /// Style of the travelling lens.
  final LiquidGlassStyle? lensStyle;
  final double lensHorizontalInset;
  final double lensVerticalInset;
  final double swellWidth;
  final double swellHeight;

  /// Optional cap for the resting lens width (e.g. the dock capsule).
  final double? maxLensWidth;
  final double flickVelocity;
  final bool liveBackdrop;

  @override
  State<GlassSegmentedControl> createState() => _GlassSegmentedControlState();
}

class _GlassSegmentedControlState extends State<GlassSegmentedControl>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final GlassSpring _pos = GlassSpring();
  final GlassSpring _open = GlassSpring();
  Duration _lastElapsed = Duration.zero;

  double _itemWidth = 1;
  bool _dragging = false;
  bool _pressed = false;
  double _dragTarget = 0;
  double _dragStart = 0;
  int _dragStartIndex = 0;
  int _hoverIndex = 0;
  late int _targetIndex;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _targetIndex = widget.selectedIndex < 0
        ? 0
        : widget.selectedIndex.clamp(0, widget.itemCount - 1);
    _hoverIndex = _targetIndex;
    _pos.reset(_targetIndex.toDouble());
  }

  @override
  void didUpdateWidget(covariant GlassSegmentedControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex) {
      if (!_dragging) {
        _targetIndex = widget.selectedIndex < 0
            ? 0
            : widget.selectedIndex.clamp(0, widget.itemCount - 1);
        _hoverIndex = _targetIndex;
        _startTicker();
      }
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  bool get _reduceMotion {
    if (!mounted) return false;
    return MediaQuery.disableAnimationsOf(context);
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
    final double target = _dragging ? _dragTarget : _targetIndex.toDouble();
    final bool traveling = !_dragging && (_pos.x - target).abs() > 0.05;
    final double openTarget = _dragging || _pressed || traveling ? 1 : 0;

    final bool moving;
    final bool openMoving;
    if (_reduceMotion) {
      _pos.reset(target);
      _open.reset(openTarget);
      moving = false;
      openMoving = false;
    } else {
      final double omega =
          _dragging ? GlassSprings.dragOmega : GlassSprings.slideOmega;
      final double zeta =
          _dragging ? GlassSprings.dragZeta : GlassSprings.slideZeta;
      moving = _pos.step(target, omega, zeta, dt);
      openMoving = _open.step(
        openTarget,
        GlassSprings.pressOmega,
        GlassSprings.pressZeta,
        dt,
      );
    }
    if (mounted) setState(() {});
    if (!moving && !openMoving) {
      _ticker.stop();
    }
  }

  double _indexForLocalX(double localX, {bool rubberBand = false}) {
    if (_itemWidth <= 0) return 0;
    final double raw = localX / _itemWidth - 0.5;
    final double maxIndex = (widget.itemCount - 1).toDouble();
    if (!rubberBand) return raw.clamp(0.0, maxIndex);
    // Rubber-band resistance beyond the first/last segment (reference
    // liquid light segmented controls): 0.42 segment max overscroll.
    if (raw < 0) {
      return -0.42 * (1 - 1 / (-raw * 1.6 + 1));
    }
    if (raw > maxIndex) {
      final double over = raw - maxIndex;
      return maxIndex + 0.42 * (1 - 1 / (over * 1.6 + 1));
    }
    return raw;
  }

  void _hoverTick(int index) {
    if (!widget.enabled || index == _hoverIndex) return;
    _hoverIndex = index;
    HapticFeedback.selectionClick();
  }

  void _onDragStart(DragStartDetails details) {
    if (!widget.enabled) return;
    _dragging = true;
    _dragStartIndex = widget.selectedIndex < 0
        ? 0
        : widget.selectedIndex.clamp(0, widget.itemCount - 1);
    _dragStart = _indexForLocalX(details.localPosition.dx, rubberBand: true);
    _hoverIndex = _dragStart.round().clamp(0, widget.itemCount - 1);
    _dragTarget = _dragStart;
    _targetIndex = widget.selectedIndex;
    if (_reduceMotion) {
      _pos.reset(_dragTarget);
      _open.reset(1);
      setState(() {});
      return;
    }
    _startTicker();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (!widget.enabled || !_dragging) return;
    _dragTarget = _indexForLocalX(details.localPosition.dx, rubberBand: true);
    _hoverTick(_dragTarget.round().clamp(0, widget.itemCount - 1));
    if (_reduceMotion) {
      _pos.reset(_dragTarget);
      setState(() {});
    } else {
      _startTicker();
    }
  }

  void _onDragEnd(DragEndDetails details) {
    if (!widget.enabled || !_dragging) return;
    _dragging = false;
    _pressed = false;
    final double clampedTarget = _dragTarget.clamp(
      0.0,
      (widget.itemCount - 1).toDouble(),
    );
    int chosen = clampedTarget.round();
    final double vx = details.velocity.pixelsPerSecond.dx;
    // A short, fast flick moves one segment in the flick direction even if
    // the finger did not cross the neighbouring midpoint.
    if (vx.abs() >= widget.flickVelocity &&
        (_dragTarget - _dragStart).abs() < 0.5) {
      final int step = vx > 0 ? 1 : -1;
      chosen = (_dragStartIndex + step).clamp(0, widget.itemCount - 1);
    }
    _targetIndex = chosen;
    if (chosen != widget.selectedIndex) {
      HapticFeedback.selectionClick();
      widget.onSelected(chosen);
    }
    _hoverIndex = chosen;
    if (_reduceMotion) {
      _pos.reset(chosen.toDouble());
      _open.reset(0);
      setState(() {});
      return;
    }
    _startTicker();
  }

  void _onDragCancel() {
    if (!_dragging) return;
    _dragging = false;
    _pressed = false;
    _targetIndex = widget.selectedIndex < 0
        ? 0
        : widget.selectedIndex.clamp(0, widget.itemCount - 1);
    _hoverIndex = _targetIndex;
    if (_reduceMotion) {
      _pos.reset(_targetIndex.toDouble());
      _open.reset(0);
      setState(() {});
    } else {
      _startTicker();
    }
  }

  void _setPressed(bool down) {
    if (!widget.enabled) return;
    if (_pressed == down) return;
    _pressed = down;
    if (_reduceMotion) {
      _open.reset(down ? 1 : 0);
      setState(() {});
    } else {
      _startTicker();
    }
  }

  @override
  Widget build(BuildContext context) {
    final LiquidGlassStyle lensStyle = widget.lensStyle ??
        LiquidGlassStyle(
          material: LiquidGlassMaterial.clear,
          tint: Theme.of(context).brightness == Brightness.dark
              ? const Color(0xFF4A4C52)
              : Colors.white,
          tintOpacity:
              Theme.of(context).brightness == Brightness.dark ? 0.50 : 0.58,
          frostOverride: 0.20,
          borderRadius: 999,
          refraction: 1.15,
          rimIntensity: 0.66,
          shadow: <BoxShadow>[
            BoxShadow(
              color: Colors.black.withValues(
                alpha: Theme.of(context).brightness == Brightness.dark
                    ? 0.38
                    : 0.15,
              ),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        );

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown:
          widget.enabled ? (PointerDownEvent _) => _setPressed(true) : null,
      onPointerUp:
          widget.enabled ? (PointerUpEvent _) => _setPressed(false) : null,
      onPointerCancel:
          widget.enabled ? (PointerCancelEvent _) => _setPressed(false) : null,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: widget.enabled ? _onDragStart : null,
        onHorizontalDragUpdate: widget.enabled ? _onDragUpdate : null,
        onHorizontalDragEnd: widget.enabled ? _onDragEnd : null,
        onHorizontalDragCancel: widget.enabled ? _onDragCancel : null,
        child: SizedBox(
          height: widget.height,
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final double width = constraints.maxWidth;
              _itemWidth = width / widget.itemCount;
              final double position = _pos.x.clamp(
                -0.45,
                (widget.itemCount - 1).toDouble() + 0.45,
              );
              final double open = _open.x.clamp(0.0, 1.15);
              final double maxLensW = widget.maxLensWidth == null
                  ? width
                  : math.min(width, widget.maxLensWidth!);
              final double baseLensW =
                  (_itemWidth - widget.lensHorizontalInset * 2).clamp(
                24.0,
                math.max(24.0, maxLensW),
              );
              final double baseLensH =
                  (widget.height - widget.lensVerticalInset * 2)
                      .clamp(20.0, widget.height);
              final double lensW = math.min(
                baseLensW * (1 + widget.swellWidth * open),
                _itemWidth,
              );
              final double lensH = math.min(
                baseLensH * (1 + widget.swellHeight * open),
                widget.height,
              );
              final double centerX = position * _itemWidth + _itemWidth / 2;
              // Keep the swelled / rubber-band lens inside the control so edge
              // stations never slide off-screen or under scroll clipping.
              final double left = (centerX - lensW / 2).clamp(
                0.0,
                math.max(0.0, width - lensW),
              );
              final double top = (widget.height - lensH) / 2;

              // Velocity-driven squash & stretch (reference RangeSlider).
              final double speedPx = _pos.v * _itemWidth;
              final double stretchSigned = (speedPx * 3e-5 * 3).clamp(
                -0.04,
                0.04,
              );
              final double stretchAbs = stretchSigned.abs();

              return Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  if (widget.background != null)
                    Positioned.fill(child: widget.background!),
                  if (widget.panelStyle != null)
                    Positioned.fill(
                      child: LiquidGlass(
                        designHeight: widget.height,
                        style: widget.panelStyle!,
                        useBackdrop: widget.panelUseBackdrop,
                        child: const SizedBox.expand(),
                      ),
                    ),
                  if (widget.selectedIndex >= 0 ||
                      _dragging ||
                      _pressed ||
                      _open.x > 0.02 ||
                      (_pos.x - _targetIndex).abs() > 0.05)
                    Positioned(
                      left: left,
                      top: top,
                      width: lensW,
                      height: lensH,
                      child: IgnorePointer(
                        child: Builder(
                          builder: (BuildContext context) {
                            final Widget lens = LiquidGlass(
                              key: const ValueKey<String>(
                                'glass-segmented-lens',
                              ),
                              geometryKey: (left, top, lensW, lensH),
                              designHeight: lensH,
                              style: lensStyle,
                              press: open,
                              glow: 0,
                              lensOn: widget.enabled ? 1 : 0.55,
                              forceFallback: !widget.enabled,
                              useBackdrop:
                                  widget.liveBackdrop && widget.enabled,
                              uniformsOverride:
                                  (GlassUniforms base, double logicalUnit) {
                                return base.copyWith(
                                  stretch: Offset(
                                    1 + stretchAbs,
                                    1 - stretchAbs * 0.45,
                                  ),
                                  shift: Offset(-stretchSigned * 60, 0),
                                );
                              },
                              child: const SizedBox.expand(),
                            );
                            // Never wrap an enabled live lens in Opacity: it
                            // adds a repaint boundary that can move the layer
                            // without re-running paint(), leaving the shader's
                            // pass-space uRect frozen at the previous position.
                            return widget.enabled
                                ? lens
                                : Opacity(opacity: 0.55, child: lens);
                          },
                        ),
                      ),
                    ),
                  Positioned.fill(child: widget.overlay),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
