import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/ui/glass/glass_shader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('liquid glass shader asset compiles and loads', (
    WidgetTester tester,
  ) async {
    final ui.FragmentProgram program = await ui.FragmentProgram.fromAsset(
      GlassShaders.asset,
    );
    final ui.FragmentShader shader = program.fragmentShader();
    const GlassUniforms uniforms = GlassUniforms(
      unit: 0.5,
      surface: ui.Color(0xFFF0F1F4),
      radius: -1,
      frost: 0.2,
      tint: ui.Color(0x882B6EA6),
    );
    uniforms.apply(shader);
    shader
      ..setFloat(GlassUniformIndex.rect, 100)
      ..setFloat(GlassUniformIndex.rect + 1, 50)
      ..setFloat(GlassUniformIndex.rect + 2, 80)
      ..setFloat(GlassUniformIndex.rect + 3, 25);
    shader.dispose();
  });

  test('uniform indices match the shader declaration order', () {
    expect(GlassUniformIndex.floatCount, 53);
    expect(GlassUniformIndex.unit, 6);
    expect(GlassUniformIndex.radius, 7);
    expect(GlassUniformIndex.lensOn, 45);
    expect(GlassUniformIndex.rimWidth, 46);
    expect(GlassUniformIndex.specular, 47);
    expect(GlassUniformIndex.stretch, 48);
    expect(GlassUniformIndex.shift, 50);
    expect(GlassUniformIndex.shapeScale, 52);
    expect(GlassUniformIndex.shapeScale, GlassUniformIndex.floatCount - 1);
  });
}
