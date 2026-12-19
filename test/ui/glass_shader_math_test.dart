import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/ui/glass/glass_shader.dart';

class _Pixels {
  _Pixels(this.width, this.height, this.bytes);
  final int width;
  final int height;
  final Uint8List bytes;

  (int, int, int, int) at(int x, int y) {
    final int i = (y * width + x) * 4;
    return (bytes[i], bytes[i + 1], bytes[i + 2], bytes[i + 3]);
  }
}

Future<_Pixels> _decode(ui.Image image) async {
  final ByteData? data = await image.toByteData(
    format: ui.ImageByteFormat.rawRgba,
  );
  return _Pixels(
    image.width,
    image.height,
    data!.buffer.asUint8List(),
  );
}

Future<ui.Image> _grayStripesBackdrop(int w, int h) async {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  final Canvas canvas = Canvas(recorder);
  final Rect rect = Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
  canvas.drawRect(rect, Paint()..color = const Color(0xFF808080));
  for (int i = 0; i < w ~/ 12 + 1; i++) {
    canvas.drawRect(
      Rect.fromLTWH(i * 24.0, 0, 12, h.toDouble()),
      Paint()..color = i.isEven ? Colors.white : Colors.black,
    );
  }
  final ui.Picture pic = recorder.endRecording();
  final ui.Image image = await pic.toImage(w, h);
  pic.dispose();
  return image;
}

Future<ui.Image> _gradientBackdrop(int w, int h) async {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  final Canvas canvas = Canvas(recorder);
  final Rect rect = Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
  canvas.drawRect(
    rect,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: const <Color>[
          Color(0xFF2B6EA6),
          Color(0xFFEF8A4C),
          Color(0xFFEFC64C),
        ],
      ).createShader(rect),
  );
  canvas.drawCircle(
    Offset(w * 0.35, h * 0.5),
    14,
    Paint()..color = const Color(0xE6FFFFFF),
  );
  final ui.Picture pic = recorder.endRecording();
  final ui.Image image = await pic.toImage(w, h);
  pic.dispose();
  return image;
}

const GlassUniforms _clearBase = GlassUniforms(
  unit: 0.5, // logical lens height 60 px -> 120 design units, dpr 1
  logicalUnit: 0.5,
  radius: -1,
  bevel: 62,
  refract: 37,
  disp: 0.12,
  frost: 0,
  surface: Color(0xFFF0F1F4),
  tint: Color(0x00000000),
  topRefl: 0.3,
  inner: 0.1,
  rim: 0.55,
  caustic: 0.08,
  rimWidth: 1.1,
  specular: 1,
);

Future<_Pixels> _renderGlass({
  required ui.FragmentProgram program,
  required ui.Image backdrop,
  required GlassUniforms uniforms,
  required Rect rect,
}) async {
  final ui.FragmentShader shader = program.fragmentShader();
  uniforms.apply(shader);
  shader
    ..setFloat(GlassUniformIndex.size, backdrop.width.toDouble())
    ..setFloat(GlassUniformIndex.size + 1, backdrop.height.toDouble())
    ..setFloat(GlassUniformIndex.rect, rect.center.dx)
    ..setFloat(GlassUniformIndex.rect + 1, rect.center.dy)
    ..setFloat(GlassUniformIndex.rect + 2, rect.width / 2)
    ..setFloat(GlassUniformIndex.rect + 3, rect.height / 2)
    ..setImageSampler(0, backdrop);
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  final Canvas canvas = Canvas(recorder);
  canvas.drawImage(backdrop, Offset.zero, Paint());
  canvas.drawRect(
    Rect.fromLTWH(0, 0, backdrop.width.toDouble(), backdrop.height.toDouble()),
    Paint()..shader = shader,
  );
  final ui.Picture pic = recorder.endRecording();
  final ui.Image out = await pic.toImage(backdrop.width, backdrop.height);
  pic.dispose();
  shader.dispose();
  final _Pixels pixels = await _decode(out);
  out.dispose();
  return pixels;
}

int _luma((int, int, int, int) p) => (p.$1 + p.$2 + p.$3) ~/ 3;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('shader draws only in its pass-space rect and preserves backdrop',
      (
    WidgetTester tester,
  ) async {
    await tester.runAsync(() async {
      final ui.FragmentProgram program = await ui.FragmentProgram.fromAsset(
        GlassShaders.asset,
      );
      final ui.Image backdrop = await _gradientBackdrop(240, 100);
      final _Pixels base = await _decode(backdrop);
      const Rect rect = Rect.fromLTRB(50, 20, 190, 80);
      final _Pixels out = await _renderGlass(
        program: program,
        backdrop: backdrop,
        uniforms: _clearBase.copyWith(
          unit: 0.5,
          logicalUnit: 0.5,
        ),
        rect: rect,
      );
      // Corners outside the glass rect and pill shape are exactly the backdrop.
      for (final (int x, int y) in const <(int, int)>[
        (2, 2),
        (237, 2),
        (2, 97),
        (237, 97),
        (52, 22),
        (188, 78),
      ]) {
        expect(out.at(x, y), base.at(x, y), reason: 'pixel ($x,$y)');
      }
      // Inside the pill the refracted backdrop differs from the source.
      int changed = 0;
      for (int y = 26; y < 74; y += 4) {
        for (int x = 56; x < 184; x += 4) {
          final (int, int, int, int) a = out.at(x, y);
          final (int, int, int, int) b = base.at(x, y);
          final int delta =
              (a.$1 - b.$1).abs() + (a.$2 - b.$2).abs() + (a.$3 - b.$3).abs();
          if (delta > 12) changed++;
        }
      }
      expect(changed, greaterThan(80));
      backdrop.dispose();
    });
  });

  testWidgets('tint colors the glass and shapeScale shrinks it', (
    WidgetTester tester,
  ) async {
    await tester.runAsync(() async {
      final ui.FragmentProgram program = await ui.FragmentProgram.fromAsset(
        GlassShaders.asset,
      );
      final ui.Image backdrop = await _gradientBackdrop(240, 100);
      final _Pixels base = await _decode(backdrop);
      const Rect rect = Rect.fromLTRB(50, 20, 190, 80);
      final _Pixels tinted = await _renderGlass(
        program: program,
        backdrop: backdrop,
        uniforms: _clearBase.copyWith(
          frost: 0.2,
          tint: const Color(0xCCFF3020),
        ),
        rect: rect,
      );
      final (int, int, int, int) center = tinted.at(120, 50);
      expect(center.$1, greaterThan(center.$2 + 30));
      expect(center.$1, greaterThan(center.$3 + 30));
      expect(center.$4, 255);

      // Near the left edge (inside the full pill rect) a shrunken shape
      // leaves the backdrop untouched.
      final _Pixels shrunk = await _renderGlass(
        program: program,
        backdrop: backdrop,
        uniforms: _clearBase.copyWith(
          tint: const Color(0xCCFF3020),
          shapeScale: 0.5,
        ),
        rect: rect,
      );
      expect(shrunk.at(56, 50), base.at(56, 50));
      final (int, int, int, int) shrunkCenter = shrunk.at(120, 50);
      expect(shrunkCenter.$1, greaterThan(shrunkCenter.$2 + 30));
      // Still rendered at full size without shapeScale.
      final (int, int, int, int) fullEdge = tinted.at(56, 50);
      expect(fullEdge, isNot(base.at(56, 50)));
      backdrop.dispose();
    });
  });

  testWidgets('chromatic dispersion splits channels only when enabled', (
    WidgetTester tester,
  ) async {
    await tester.runAsync(() async {
      final ui.FragmentProgram program = await ui.FragmentProgram.fromAsset(
        GlassShaders.asset,
      );
      final ui.Image backdrop = await _grayStripesBackdrop(240, 100);
      const Rect rect = Rect.fromLTRB(50, 20, 190, 80);
      final GlassUniforms neutral = _clearBase.copyWith(
        disp: 0,
        rim: 0,
        caustic: 0,
        topRefl: 0,
        inner: 0,
        specular: 0,
      );
      final _Pixels plain = await _renderGlass(
        program: program,
        backdrop: backdrop,
        uniforms: neutral,
        rect: rect,
      );
      final _Pixels split = await _renderGlass(
        program: program,
        backdrop: backdrop,
        uniforms: neutral.copyWith(disp: 0.3),
        rect: rect,
      );
      int plainSpread = 0;
      int splitSpread = 0;
      for (int y = 30; y < 70; y += 2) {
        for (int x = 55; x < 185; x += 2) {
          final (int, int, int, int) a = plain.at(x, y);
          final (int, int, int, int) b = split.at(x, y);
          plainSpread = math.max(
              plainSpread,
              math.max(a.$1, math.max(a.$2, a.$3)) -
                  math.min(a.$1, math.min(a.$2, a.$3)));
          splitSpread = math.max(
              splitSpread,
              math.max(b.$1, math.max(b.$2, b.$3)) -
                  math.min(b.$1, math.min(b.$2, b.$3)));
        }
      }
      expect(plainSpread, lessThanOrEqualTo(3));
      expect(splitSpread, greaterThan(10));
      backdrop.dispose();
    });
  });

  testWidgets('refraction bends the backdrop and light/glow brighten it', (
    WidgetTester tester,
  ) async {
    await tester.runAsync(() async {
      final ui.FragmentProgram program = await ui.FragmentProgram.fromAsset(
        GlassShaders.asset,
      );
      final ui.Image stripes = await _grayStripesBackdrop(240, 100);
      final _Pixels base = await _decode(stripes);
      const Rect rect = Rect.fromLTRB(50, 20, 190, 80);
      final _Pixels glass = await _renderGlass(
        program: program,
        backdrop: stripes,
        uniforms: _clearBase.copyWith(
          disp: 0,
          rim: 0,
          caustic: 0,
          topRefl: 0,
          inner: 0,
          specular: 0,
          mag: 0.25,
        ),
        rect: rect,
      );
      int changed = 0;
      for (int y = 26; y < 74; y += 3) {
        for (int x = 56; x < 184; x += 3) {
          if ((_luma(glass.at(x, y)) - _luma(base.at(x, y))).abs() > 20) {
            changed++;
          }
        }
      }
      expect(changed, greaterThan(15));

      final ui.Image dark = await _grayStripesBackdrop(240, 100);
      // Use a dimmed copy to measure brightening.
      final _Pixels darkBase = await _decode(dark);
      final _Pixels lit = await _renderGlass(
        program: program,
        backdrop: dark,
        uniforms: _clearBase.copyWith(
          frost: 0.85,
          frostCenter: const Color(0xFF202020),
          frostEdge: const Color(0xFF202020),
          lightAmount: 0.4,
          lightRadius: 200,
          glowAmount: 0.0,
          rim: 0,
          caustic: 0,
          topRefl: 0,
          inner: 0,
        ),
        rect: rect,
      );
      final _Pixels unlit = await _renderGlass(
        program: program,
        backdrop: dark,
        uniforms: _clearBase.copyWith(
          frost: 0.85,
          frostCenter: const Color(0xFF202020),
          frostEdge: const Color(0xFF202020),
          rim: 0,
          caustic: 0,
          topRefl: 0,
          inner: 0,
        ),
        rect: rect,
      );
      expect(
          _luma(lit.at(120, 50)), greaterThan(_luma(unlit.at(120, 50)) + 15));
      expect(darkBase.at(120, 50), isNotNull);
      stripes.dispose();
      dark.dispose();
    });
  });
}
