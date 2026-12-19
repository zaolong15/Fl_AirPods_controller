import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/core/aap/head_codec.dart';
import 'package:podsbridge/core/gestures/gestures.dart';
import 'package:podsbridge/core/storage/key_value_store.dart';

HeadSample _s(int a, int b, int c) =>
    HeadSample(o1: a, o2: b, o3: c, ax: 0, ay: 0);

void main() {
  late InMemoryKeyValueStore store;
  late List<String> logs;
  late Gestures gestures;

  setUp(() {
    store = InMemoryKeyValueStore();
    logs = <String>[];
    gestures = Gestures(store: store, log: logs.add);
  });

  test('learns the axis with largest amplitude and excludes the other axis',
      () {
    gestures.startLearn('nod', 1000);
    // Axis 1 amplitude 20; axis 0 amplitude 60; axis 2 amplitude 10.
    gestures.feed(_s(0, 0, 0), 1000);
    gestures.feed(_s(60, 20, 10), 1500);
    expect(gestures.feed(_s(60, 20, 10), 4000), isNull);
    expect(gestures.learning, isNull);
    expect(gestures.nod, const GestureProfile(axis: 0, thr: 30));
    expect(store.getInt('g_nod_axis', -1), 0);
    expect(store.getInt('g_nod_thr', -1), 30);
    expect(logs.single, '已录入点头：轴 1，阈值 30（示范幅度 60）');

    // Shake excludes axis 0, picks next largest (axis 1 amplitude 20).
    gestures.startLearn('shake', 5000);
    gestures.feed(_s(0, 0, 0), 5000);
    gestures.feed(_s(60, 20, 10), 5500);
    gestures.feed(_s(60, 20, 10), 8000);
    expect(gestures.shake, const GestureProfile(axis: 1, thr: 10));
  });

  test('fails learning when motion is too small', () {
    gestures.startLearn('nod', 0);
    gestures.feed(_s(0, 0, 0), 0);
    gestures.feed(_s(3, 0, 0), 3000);
    expect(gestures.nod, isNull);
    expect(logs.single, '手势录入失败：没有检测到足够大的头部运动');
  });

  test('detects nod after two reversals and respects cooldown/window', () {
    gestures.nod = const GestureProfile(axis: 0, thr: 10);
    // Window samples: 0 -> 12 -> 0 -> 12 gives 2 reversals (h=5).
    expect(gestures.feed(_s(0, 0, 0), 0), isNull);
    expect(gestures.feed(_s(12, 0, 0), 100), isNull);
    expect(gestures.feed(_s(0, 0, 0), 200), isNull);
    expect(gestures.feed(_s(12, 0, 0), 300), 'nod');
    // Cooldown until 2300: samples are still added/trimmed but no match.
    expect(gestures.feed(_s(12, 0, 0), 400), isNull);
    expect(gestures.feed(_s(0, 0, 0), 500), isNull);
    expect(gestures.feed(_s(12, 0, 0), 600), isNull);
    expect(gestures.feed(_s(0, 0, 0), 2200), isNull);
    // After cooldown, old samples are gone; new sequence detects again.
    expect(gestures.feed(_s(12, 0, 0), 2400), isNull);
    expect(gestures.feed(_s(0, 0, 0), 2500), isNull);
    expect(gestures.feed(_s(12, 0, 0), 2600), 'nod');
  });

  test('nod wins on a shared axis and cross-axis movement suppresses match',
      () {
    gestures.nod = const GestureProfile(axis: 0, thr: 10);
    gestures.shake = const GestureProfile(axis: 0, thr: 10);
    // Same axis for both profiles -> nod is checked first and wins.
    expect(gestures.feed(_s(0, 0, 0), 0), isNull);
    expect(gestures.feed(_s(12, 0, 0), 100), isNull);
    expect(gestures.feed(_s(0, 0, 0), 200), isNull);
    expect(gestures.feed(_s(12, 0, 0), 300), 'nod');

    final Gestures g2 = Gestures(store: store, log: logs.add);
    g2.nod = const GestureProfile(axis: 0, thr: 10);
    g2.shake = const GestureProfile(axis: 1, thr: 10);
    // Axis 1 swings 7 >= 10*0.7 -> nod suppressed.
    g2.feed(_s(0, 0, 0), 0);
    g2.feed(_s(12, 7, 0), 100);
    g2.feed(_s(0, 0, 0), 200);
    expect(g2.feed(_s(12, 7, 0), 300), isNull);
  });

  test('load and clear persist axis keys only', () {
    final InMemoryKeyValueStore seeded = InMemoryKeyValueStore(<String, Object>{
      'g_nod_axis': 2,
      'g_nod_thr': 7,
      'g_shake_axis': 1,
    });
    final Gestures g = Gestures(store: seeded, log: logs.add);
    g.load();
    expect(g.nod, const GestureProfile(axis: 2, thr: 7));
    expect(g.shake, const GestureProfile(axis: 1, thr: 1));
    g.clear();
    expect(g.nod, isNull);
    expect(g.shake, isNull);
    expect(seeded.getInt('g_nod_axis', 99), -1);
    expect(seeded.getInt('g_shake_axis', 99), -1);
    expect(seeded.getInt('g_nod_thr', 0), 7);
  });
}
