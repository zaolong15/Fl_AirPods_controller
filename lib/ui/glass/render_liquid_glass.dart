import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import 'glass_shader.dart';

/// A single-child render object that pushes a [BackdropFilterLayer] whose
/// filter is the liquid glass runtime shader (`ImageFilter.shader`).
///
/// The shader's uniform layout and its coordinate space are specific to
/// Impeller's `ImageFilter.shader` implementation:
/// * the engine fills `uSize` with the full parent pass texture size (physical
///   pixels) and `uBack` with the parent pass backdrop;
/// * `FlutterFragCoord()` is in that same parent-pass physical pixel space,
///   so the widget rect must be passed to the shader explicitly in `uRect`;
/// * the native filter snapshots uniforms when it is created, and filters
///   compare equal only by shader identity. Therefore a fresh
///   [FragmentShader] + [ui.ImageFilter] is built whenever the uniform payload
///   or the widget rect changes, and retired shaders are disposed after the
///   frame.
class RenderLiquidGlassFilter extends RenderProxyBox {
  RenderLiquidGlassFilter({
    required GlassUniforms uniforms,
    required double devicePixelRatio,
    Object? geometryKey,
  })  : _uniforms = uniforms,
        _devicePixelRatio = devicePixelRatio,
        _geometryKey = geometryKey;

  GlassUniforms _uniforms;
  double _devicePixelRatio;
  Object? _geometryKey;
  ui.FragmentShader? _shader;
  ui.ImageFilter? _filter;
  Rect? _lastRect;
  GlassUniforms? _lastUniforms;
  double? _lastDevicePixelRatio;
  final List<ui.FragmentShader> _retired = <ui.FragmentShader>[];
  bool _disposeScheduled = false;

  set uniforms(GlassUniforms value) {
    if (_uniforms == value) return;
    _uniforms = value;
    markNeedsPaint();
  }

  set devicePixelRatio(double value) {
    if (_devicePixelRatio == value) return;
    _devicePixelRatio = value;
    markNeedsPaint();
  }

  /// Explicit geometry invalidation for moving lenses. Uniform changes alone
  /// do not cover a pure translation (the shader receives `uRect` in
  /// pass-space), and a repaint boundary above this render object (for
  /// example an `Opacity` wrapper) can otherwise skip `paint()` while the
  /// layer offset moves, freezing `uRect` at the old position.
  set geometryKey(Object? value) {
    if (_geometryKey == value) return;
    _geometryKey = value;
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => child != null;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) {
      layer = null;
      return;
    }
    final Matrix4 transform = getTransformTo(null);
    final Rect logical = MatrixUtils.transformRect(
      transform,
      Offset.zero & size,
    );
    final double dpr = _devicePixelRatio <= 0 ? 1 : _devicePixelRatio;
    final Rect physical = Rect.fromLTRB(
      logical.left * dpr,
      logical.top * dpr,
      logical.right * dpr,
      logical.bottom * dpr,
    );
    final bool changed = _filter == null ||
        _lastUniforms != _uniforms ||
        _lastDevicePixelRatio != dpr ||
        _lastRect != physical;
    if (changed) {
      final ui.FragmentShader? shader = GlassShaders.newShader();
      if (shader == null) {
        layer = null;
        return;
      }
      _uniforms.apply(shader);
      shader
        ..setFloat(GlassUniformIndex.rect, physical.center.dx)
        ..setFloat(GlassUniformIndex.rect + 1, physical.center.dy)
        ..setFloat(GlassUniformIndex.rect + 2, physical.width / 2)
        ..setFloat(GlassUniformIndex.rect + 3, physical.height / 2);
      final ui.ImageFilter filter = ui.ImageFilter.shader(shader);
      final ui.FragmentShader? old = _shader;
      if (old != null) _retired.add(old);
      _shader = shader;
      _filter = filter;
      _lastUniforms = _uniforms;
      _lastDevicePixelRatio = dpr;
      _lastRect = physical;
      _scheduleRetiredDispose();
    }
    layer ??= BackdropFilterLayer();
    final BackdropFilterLayer filterLayer = layer! as BackdropFilterLayer;
    filterLayer
      ..filter = _filter
      ..blendMode = BlendMode.srcOver;
    context.pushLayer(filterLayer, super.paint, offset);
    assert(() {
      filterLayer.debugCreator = debugCreator;
      return true;
    }());
  }

  void _scheduleRetiredDispose() {
    if (_disposeScheduled) return;
    _disposeScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((Duration _) {
      _disposeScheduled = false;
      for (final ui.FragmentShader shader in _retired) {
        shader.dispose();
      }
      _retired.clear();
    });
  }

  @override
  void dispose() {
    final ui.FragmentShader? current = _shader;
    _shader = null;
    _filter = null;
    if (current != null) _retired.add(current);
    if (_retired.isNotEmpty) _scheduleRetiredDispose();
    super.dispose();
  }
}

/// Widget wrapper for [RenderLiquidGlassFilter]. Must be given tight or
/// explicit constraints (it is normally placed in a `Positioned.fill`).
class LiquidGlassFilter extends SingleChildRenderObjectWidget {
  const LiquidGlassFilter({
    super.key,
    required this.uniforms,
    required this.devicePixelRatio,
    this.geometryKey,
    super.child,
  });

  final GlassUniforms uniforms;
  final double devicePixelRatio;
  final Object? geometryKey;

  @override
  RenderLiquidGlassFilter createRenderObject(BuildContext context) {
    return RenderLiquidGlassFilter(
      uniforms: uniforms,
      devicePixelRatio: devicePixelRatio,
      geometryKey: geometryKey,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    RenderLiquidGlassFilter renderObject,
  ) {
    renderObject
      ..uniforms = uniforms
      ..devicePixelRatio = devicePixelRatio
      ..geometryKey = geometryKey;
  }
}
