import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../core/aap/aap_protocol.dart';
import '../widgets/mode_chip.dart';
import 'glass_physics.dart';
import 'glass_shader.dart';
import 'liquid_glass.dart';

/// Unified liquid-glass noise-control slider.
///
/// The travelling lens moves continuously over four stations, left to right:
///
/// `通透` → `自适应·低` (adaptive level 0) → `自适应·高` (level 100) → `降噪`.
///
/// Dragging across the middle two stations blends both controls into one:
/// the position between `自适应·低` and `自适应·高` maps linearly to the
/// earphones' adaptive strength (0..100). Pulling the adaptive slider down or
/// long-pressing it opens an in-place fine-tune mode where vertical movement
/// adjusts the adaptive strength (up = stronger). A separate `关闭` chip is
/// rendered by the parent card.
///
/// Selection is committed on release (tap/drag end/fine-tune end), mirroring
/// the reference glass lens behaviour and keeping AAP traffic to one command
/// per deliberate action. Reduced motion snaps immediately.
class GlassNoiseControl extends StatefulWidget {
  const GlassNoiseControl({
    super.key,
    required this.noise,
    required this.adaptiveLevel,
    required this.enabled,
    required this.onModeSelected,
    required this.onAdaptiveLevel,
    this.height = 56,
    this.liveBackdrop = true,
    this.flickVelocity = 420,
  });

  /// Current earphone noise mode (`null` while unknown).
  final NoiseMode? noise;

  /// Current adaptive strength (0..100).
  final int adaptiveLevel;
  final bool enabled;
  final ValueChanged<NoiseMode> onModeSelected;
  final ValueChanged<int> onAdaptiveLevel;
  final double height;

  /// Whether the travelling lens may sample the live backdrop. Parent pages
  /// pass `ui.connected` so the disabled state stays on the painted fallback.
  final bool liveBackdrop;

  /// Minimum horizontal release velocity that turns a short drag into a
  /// one-station flick.
  final double flickVelocity;

  @override
  State<GlassNoiseControl> createState() => _GlassNoiseControlState();
}

class _GlassNoiseControlState extends State<GlassNoiseControl>
    with SingleTickerProviderStateMixin {
  static const List<String> _labels = <String>[
    '通透',
    '自适应·低',
    '自适应·高',
    '降噪',
  ];

  late final Ticker _ticker;
  final GlassSpring _pos = GlassSpring();
  final GlassSpring _open = GlassSpring();
  Duration _lastElapsed = Duration.zero;

  double _itemWidth = 1;
  bool _dragging = false;
  bool _pressed = false;
  bool _fineTuning = false;
  bool _pullFineTuning = false;
  double _targetPos = 0;
  double _dragTargetPos = 0;
  double _dragStartPos = 0;
  double _panStartX = 0;
  double _panStartY = 0;
  double _fineStartY = 0;
  double _fineStartLevel = 50;
  int _hoverStation = 0;
  NoiseMode? _visualMode;
  int _visualLevel = 50;
  int _previewLevel = 50;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _visualMode = widget.noise;
    _visualLevel = widget.adaptiveLevel.clamp(0, 100);
    _previewLevel = _visualLevel;
    _targetPos = _stationFor(widget.noise, _visualLevel);
    _dragTargetPos = _targetPos;
    _hoverStation = _targetPos.round().clamp(0, 3);
    _pos.reset(_targetPos);
  }

  @override
  void didUpdateWidget(covariant GlassNoiseControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    final bool modeChanged = oldWidget.noise != widget.noise;
    final bool levelChanged = oldWidget.adaptiveLevel != widget.adaptiveLevel;
    // While a mode choice is still waiting for earphone confirmation the
    // widget's `noise` prop is stale. An optimistic adaptive-level update
    // (setAdaptiveLevel emits immediately) must not snap the lens back to the
    // old mode before `noise` catches up.
    final bool aheadOfConfirmation = _visualMode != widget.noise;
    if (modeChanged || (levelChanged && !aheadOfConfirmation)) {
      if (!_dragging && !_fineTuning) {
        _syncFromWidget();
        _startTicker();
      }
    }
    if (!widget.enabled && oldWidget.enabled && (_dragging || _pressed)) {
      _cancelInteraction();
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

  double _stationFor(NoiseMode? mode, int level) {
    return switch (mode) {
      NoiseMode.transparency => 0,
      NoiseMode.adaptive => 1 + level.clamp(0, 100) / 100.0,
      NoiseMode.anc => 3,
      NoiseMode.off || null => 0,
    };
  }

  void _syncFromWidget() {
    _visualMode = widget.noise;
    _visualLevel = widget.adaptiveLevel.clamp(0, 100);
    _previewLevel = _visualLevel;
    _targetPos = _stationFor(widget.noise, _visualLevel);
    _dragTargetPos = _targetPos;
    _hoverStation = _targetPos.round().clamp(0, 3);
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
    final bool active = _dragging || _fineTuning;
    final double target = active ? _dragTargetPos : _targetPos;
    final bool traveling = !active && (_pos.x - target).abs() > 0.02;
    final double openTarget =
        _dragging || _pressed || _fineTuning || traveling ? 1 : 0;

    final bool moving;
    final bool openMoving;
    if (_reduceMotion) {
      _pos.reset(target);
      _open.reset(openTarget);
      moving = false;
      openMoving = false;
    } else {
      final double omega =
          active ? GlassSprings.dragOmega : GlassSprings.slideOmega;
      final double zeta =
          active ? GlassSprings.dragZeta : GlassSprings.slideZeta;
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

  double _stationForLocalX(double localX, {bool rubberBand = false}) {
    if (_itemWidth <= 0) return 0;
    final double raw = localX / _itemWidth - 0.5;
    const double maxStation = 3.0;
    if (!rubberBand) return raw.clamp(0.0, maxStation);
    if (raw < 0) {
      return -0.42 * (1 - 1 / (-raw * 1.6 + 1));
    }
    if (raw > maxStation) {
      final double over = raw - maxStation;
      return maxStation + 0.42 * (1 - 1 / (over * 1.6 + 1));
    }
    return raw;
  }

  (NoiseMode, int) _modeForStation(double station) {
    final double s = station.clamp(0.0, 3.0).toDouble();
    if (s < 0.5) return (NoiseMode.transparency, _visualLevel);
    if (s > 2.5) return (NoiseMode.anc, _visualLevel);
    final int level = ((s - 1).clamp(0.0, 1.0) * 100).round();
    return (NoiseMode.adaptive, level);
  }

  void _hoverTick(int station) {
    if (!widget.enabled || station == _hoverStation) return;
    _hoverStation = station;
    HapticFeedback.selectionClick();
  }

  void _hapticStep(int previous, int next) {
    if ((previous / 5).floor() != (next / 5).floor()) {
      HapticFeedback.selectionClick();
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

  // ---------------------------------------------------------------------------
  // Horizontal drag + downward pull fine-tune
  // ---------------------------------------------------------------------------

  void _onPanStart(DragStartDetails details) {
    if (!widget.enabled) return;
    _dragging = true;
    _fineTuning = false;
    _pullFineTuning = false;
    _dragStartPos =
        _stationForLocalX(details.localPosition.dx, rubberBand: true);
    _dragTargetPos = _dragStartPos;
    _panStartX = details.localPosition.dx;
    _panStartY = details.localPosition.dy;
    _fineStartY = details.localPosition.dy;
    _fineStartLevel = _visualLevel.toDouble();
    _previewLevel = _visualLevel;
    _hoverStation = _dragTargetPos.round().clamp(0, 3);
    if (_reduceMotion) {
      _pos.reset(_dragTargetPos);
      _open.reset(1);
      setState(() {});
    } else {
      _startTicker();
    }
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (!widget.enabled || !_dragging) return;
    final double dxTotal = details.localPosition.dx - _panStartX;
    final double dyTotal = details.localPosition.dy - _panStartY;
    if (_pullFineTuning) {
      _applyFineDelta(details.localPosition.dy - _fineStartY);
      return;
    }
    if (!_fineTuning) {
      final (NoiseMode zoneMode, int zoneLevel) = _modeForStation(
        _dragTargetPos,
      );
      final bool canPullDown =
          _visualMode == NoiseMode.adaptive || zoneMode == NoiseMode.adaptive;
      if (canPullDown && dyTotal > 16 && dyTotal > dxTotal.abs() * 1.2) {
        _pullFineTuning = true;
        _fineTuning = true;
        final int startLevel =
            zoneMode == NoiseMode.adaptive && _visualMode != NoiseMode.adaptive
                ? zoneLevel
                : _visualLevel;
        _fineStartLevel = startLevel.toDouble();
        _previewLevel = startLevel;
        _fineStartY = _panStartY + 16;
        _dragTargetPos = 1 + startLevel / 100.0;
        HapticFeedback.selectionClick();
        _applyFineDelta(details.localPosition.dy - _fineStartY);
        return;
      }
    }
    if (_fineTuning) return;
    final double target = _stationForLocalX(
      details.localPosition.dx,
      rubberBand: true,
    );
    _dragTargetPos = target;
    _hoverTick(target.round().clamp(0, 3));
    if (_reduceMotion) {
      _pos.reset(target);
      setState(() {});
    } else {
      _startTicker();
    }
  }

  void _onPanEnd(DragEndDetails details) {
    if (!widget.enabled || !_dragging) return;
    _dragging = false;
    _pressed = false;
    final bool wasFine = _fineTuning;
    _fineTuning = false;
    _pullFineTuning = false;
    if (wasFine) {
      _commitAdaptive(_previewLevel);
    } else {
      double station = _dragTargetPos.clamp(0.0, 3.0).toDouble();
      final double vx = details.velocity.pixelsPerSecond.dx;
      if (vx.abs() >= widget.flickVelocity &&
          (_dragTargetPos.clamp(0.0, 3.0) - _dragStartPos).abs() < 0.5) {
        final int step = vx > 0 ? 1 : -1;
        final int baseStation = _dragStartPos.clamp(0.0, 3.0).round();
        station = (baseStation + step).clamp(0, 3).toDouble();
      }
      final (NoiseMode mode, int _) = _modeForStation(station);
      if (mode == NoiseMode.adaptive) {
        _commitAdaptive(
          ((station - 1).clamp(0.0, 1.0) * 100).round(),
        );
      } else {
        _commitMode(mode, mode == NoiseMode.anc ? 3 : 0);
      }
    }
    _hoverStation = _targetPos.round().clamp(0, 3);
    _finishInteraction();
  }

  void _onPanCancel() {
    if (!_dragging) return;
    _cancelInteraction();
  }

  void _finishInteraction() {
    if (_reduceMotion) {
      _pos.reset(_targetPos);
      _open.reset(0);
      setState(() {});
    } else {
      _startTicker();
      setState(() {});
    }
  }

  void _cancelInteraction() {
    _dragging = false;
    _pressed = false;
    _fineTuning = false;
    _pullFineTuning = false;
    _syncFromWidget();
    if (_reduceMotion) {
      _pos.reset(_targetPos);
      _open.reset(0);
      setState(() {});
    } else {
      _startTicker();
      setState(() {});
    }
  }

  // ---------------------------------------------------------------------------
  // Long-press fine-tune
  // ---------------------------------------------------------------------------

  void _onLongPressStart(LongPressStartDetails details) {
    if (!widget.enabled) return;
    final double station = _stationForLocalX(details.localPosition.dx);
    final (NoiseMode zoneMode, int zoneLevel) = _modeForStation(station);
    final bool inAdaptiveZone = zoneMode == NoiseMode.adaptive;
    if (!inAdaptiveZone && _visualMode != NoiseMode.adaptive) return;
    _dragging = true;
    _fineTuning = true;
    _pullFineTuning = false;
    _pressed = true;
    final int startLevel = inAdaptiveZone && _visualMode != NoiseMode.adaptive
        ? zoneLevel
        : _visualLevel;
    _fineStartLevel = startLevel.toDouble();
    _previewLevel = startLevel;
    _fineStartY = details.localPosition.dy;
    _dragStartPos = station;
    _dragTargetPos = 1 + startLevel / 100.0;
    _hoverStation = _dragTargetPos.round().clamp(0, 3);
    HapticFeedback.selectionClick();
    if (_reduceMotion) {
      _pos.reset(_dragTargetPos);
      _open.reset(1);
      setState(() {});
    } else {
      _startTicker();
      setState(() {});
    }
  }

  void _onLongPressMoveUpdate(LongPressMoveUpdateDetails details) {
    if (!widget.enabled || !_dragging || !_fineTuning) return;
    _applyFineDelta(details.localPosition.dy - _fineStartY);
  }

  void _onLongPressEnd(LongPressEndDetails details) {
    if (!widget.enabled || !_dragging || !_fineTuning) return;
    _dragging = false;
    _pressed = false;
    _fineTuning = false;
    _pullFineTuning = false;
    _commitAdaptive(_previewLevel);
    _hoverStation = _targetPos.round().clamp(0, 3);
    _finishInteraction();
  }

  void _applyFineDelta(double dy) {
    final int next = (_fineStartLevel - dy * 0.5).round().clamp(0, 100);
    if (next != _previewLevel) {
      _hapticStep(_previewLevel, next);
      _previewLevel = next;
    }
    _dragTargetPos = 1 + _previewLevel / 100.0;
    if (_reduceMotion) {
      _pos.reset(_dragTargetPos);
      setState(() {});
    } else {
      _startTicker();
      setState(() {});
    }
  }

  // ---------------------------------------------------------------------------
  // Tap anchors and commits
  // ---------------------------------------------------------------------------

  void _onAnchorTap(int station) {
    if (!widget.enabled) return;
    switch (station) {
      case 0:
        _commitMode(NoiseMode.transparency, 0);
        break;
      case 1:
        _commitAdaptive(0);
        break;
      case 2:
        _commitAdaptive(100);
        break;
      case 3:
        _commitMode(NoiseMode.anc, 3);
        break;
    }
    _hoverStation = _targetPos.round().clamp(0, 3);
    _finishInteraction();
  }

  void _commitMode(NoiseMode mode, double station) {
    if (widget.noise != mode) {
      widget.onModeSelected(mode);
      HapticFeedback.selectionClick();
    }
    _visualMode = mode;
    _previewLevel = _visualLevel;
    _targetPos = station.toDouble();
  }

  void _commitAdaptive(int level) {
    final int clamped = level.clamp(0, 100);
    final bool entering = widget.noise != NoiseMode.adaptive;
    if (entering) {
      widget.onModeSelected(NoiseMode.adaptive);
      HapticFeedback.selectionClick();
    }
    if (widget.adaptiveLevel != clamped || entering) {
      widget.onAdaptiveLevel(clamped);
    }
    _visualMode = NoiseMode.adaptive;
    _visualLevel = clamped;
    _previewLevel = clamped;
    _targetPos = 1 + clamped / 100.0;
  }

  bool _isAnchorSelected(int station, NoiseMode? mode) {
    return switch (station) {
      0 => mode == NoiseMode.transparency,
      1 || 2 => mode == NoiseMode.adaptive,
      _ => mode == NoiseMode.anc,
    };
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool dark = theme.brightness == Brightness.dark;

    final NoiseMode? displayMode;
    final int displayLevel;
    if (_fineTuning) {
      displayMode = NoiseMode.adaptive;
      displayLevel = _previewLevel;
    } else if (_dragging) {
      final (NoiseMode mode, int level) = _modeForStation(_dragTargetPos);
      displayMode = mode;
      displayLevel = level;
    } else {
      displayMode = _visualMode;
      displayLevel = _visualLevel;
    }

    final String status = switch (displayMode) {
      NoiseMode.transparency => '通透模式',
      NoiseMode.adaptive =>
        _fineTuning ? '微调自适应强度：$displayLevel' : '自适应 · 强度 $displayLevel',
      NoiseMode.anc => '主动降噪',
      NoiseMode.off => '已关闭',
      null => '等待耳机状态',
    };
    final String hint = _fineTuning ? '上下拖动微调，松开生效' : '长按或向下拉动自适应区可微调';

    final LiquidGlassStyle lensStyle = LiquidGlassStyle(
      material: LiquidGlassMaterial.clear,
      tint: dark ? const Color(0xFF4A4C52) : Colors.white,
      tintOpacity: dark ? 0.50 : 0.58,
      frostOverride: 0.18,
      borderRadius: 999,
      refraction: 1.15,
      rimIntensity: 0.66,
      shadow: <BoxShadow>[
        BoxShadow(
          color: Colors.black.withValues(alpha: dark ? 0.34 : 0.12),
          blurRadius: 14,
          offset: const Offset(0, 5),
        ),
      ],
    );

    final Widget overlay = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        for (int i = 0; i < _labels.length; i++)
          Expanded(
            child: Center(
              child: ModeChip(
                label: _labels[i],
                selected: _isAnchorSelected(i, displayMode),
                enabled: widget.enabled,
                bare: true,
                compact: true,
                selectedTextColor: scheme.primary,
                onSelected: () {
                  _onAnchorTap(i);
                },
              ),
            ),
          ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown:
              widget.enabled ? (PointerDownEvent _) => _setPressed(true) : null,
          onPointerUp:
              widget.enabled ? (PointerUpEvent _) => _setPressed(false) : null,
          onPointerCancel: widget.enabled
              ? (PointerCancelEvent _) => _setPressed(false)
              : null,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onPanStart: widget.enabled ? _onPanStart : null,
            onPanUpdate: widget.enabled ? _onPanUpdate : null,
            onPanEnd: widget.enabled ? _onPanEnd : null,
            onPanCancel: widget.enabled ? _onPanCancel : null,
            onLongPressStart: widget.enabled ? _onLongPressStart : null,
            onLongPressMoveUpdate:
                widget.enabled ? _onLongPressMoveUpdate : null,
            onLongPressEnd: widget.enabled ? _onLongPressEnd : null,
            child: SizedBox(
              height: widget.height,
              child: LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  final double width = constraints.maxWidth;
                  _itemWidth = width / _labels.length;
                  final double position = _pos.x.clamp(-0.45, 3.45);
                  final double open = _open.x.clamp(0.0, 1.15);
                  const double horizontalInset = 5;
                  const double verticalInset = 5;
                  final double baseLensW =
                      (_itemWidth - horizontalInset * 2).clamp(
                    24.0,
                    math.min(width, 110.0),
                  );
                  final double baseLensH =
                      (widget.height - verticalInset * 2).clamp(
                    20.0,
                    widget.height,
                  );
                  // Keep the swelled lens inside its own column and inside the
                  // control bounds so edge stations never paint outside the
                  // refracted/backdrop region or get occluded by sibling cards.
                  final double lensW = math.min(
                    baseLensW * (1 + 0.10 * open),
                    _itemWidth,
                  );
                  final double lensH = math.min(
                    baseLensH * (1 + 0.16 * open),
                    widget.height,
                  );
                  final double centerX = (position + 0.5) * _itemWidth;
                  final double rawLeft = centerX - lensW / 2;
                  final double left = rawLeft.clamp(
                    0.0,
                    math.max(0.0, width - lensW),
                  );
                  final double top = (widget.height - lensH) / 2;

                  final double speedPx = _pos.v * _itemWidth;
                  final double stretchSigned =
                      (speedPx * 3e-5 * 3).clamp(-0.04, 0.04);
                  final double stretchAbs = stretchSigned.abs();

                  final bool lensVisible = widget.enabled &&
                      (_dragging ||
                          _pressed ||
                          _fineTuning ||
                          _open.x > 0.02 ||
                          displayMode != NoiseMode.off && displayMode != null ||
                          (_pos.x - _targetPos).abs() > 0.02);

                  return Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(
                              widget.height / 2,
                            ),
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: <Color>[
                                scheme.primary.withValues(
                                  alpha: dark ? 0.20 : 0.10,
                                ),
                                scheme.primaryContainer.withValues(
                                  alpha: dark ? 0.34 : 0.58,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (lensVisible)
                        Positioned(
                          left: left,
                          top: top,
                          width: lensW,
                          height: lensH,
                          child: IgnorePointer(
                            child: LiquidGlass(
                              key: const ValueKey<String>('glass-noise-lens'),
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
                            ),
                          ),
                        ),
                      Positioned.fill(child: overlay),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Text(
                status,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: widget.enabled
                      ? scheme.onSurfaceVariant
                      : scheme.onSurface.withValues(alpha: 0.38),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                hint,
                textAlign: TextAlign.end,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant.withValues(
                    alpha: widget.enabled ? 0.78 : 0.38,
                  ),
                  fontSize: 11,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
