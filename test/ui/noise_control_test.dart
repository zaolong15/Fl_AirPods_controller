import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/core/aap/aap_protocol.dart';
import 'package:podsbridge/ui/glass/glass_noise_control.dart';
import 'package:podsbridge/ui/theme/app_theme.dart';
import 'package:podsbridge/ui/widgets/mode_chip.dart';

class _NoiseHost extends StatefulWidget {
  const _NoiseHost({
    super.key,
    required this.initialMode,
    required this.initialLevel,
    this.enabled = true,
  });

  final NoiseMode? initialMode;
  final int initialLevel;
  final bool enabled;

  @override
  State<_NoiseHost> createState() => _NoiseHostState();
}

class _NoiseHostState extends State<_NoiseHost> {
  late NoiseMode? mode = widget.initialMode;
  late int level = widget.initialLevel;
  final List<String> calls = <String>[];

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 340,
            child: GlassNoiseControl(
              noise: mode,
              adaptiveLevel: level,
              enabled: widget.enabled,
              onModeSelected: (NoiseMode value) {
                calls.add('setNoise:${value.name}');
                setState(() {
                  mode = value;
                });
              },
              onAdaptiveLevel: (int value) {
                calls.add('setAdaptiveLevel:$value');
                setState(() {
                  level = value;
                });
              },
            ),
          ),
        ),
      ),
    );
  }
}

Future<GlobalKey<_NoiseHostState>> _pumpHost(
  WidgetTester tester, {
  NoiseMode? mode = NoiseMode.anc,
  int level = 50,
  bool enabled = true,
}) async {
  final GlobalKey<_NoiseHostState> key = GlobalKey<_NoiseHostState>();
  await tester.pumpWidget(
    _NoiseHost(
      key: key,
      initialMode: mode,
      initialLevel: level,
      enabled: enabled,
    ),
  );
  await tester.pumpAndSettle();
  return key;
}

void main() {
  testWidgets('tapping the four stations selects modes and adaptive levels', (
    WidgetTester tester,
  ) async {
    final GlobalKey<_NoiseHostState> key = await _pumpHost(
      tester,
      mode: NoiseMode.anc,
      level: 60,
    );
    final _NoiseHostState state = key.currentState!;

    await tester.tap(find.widgetWithText(ModeChip, '通透'));
    await tester.pumpAndSettle();
    expect(state.mode, NoiseMode.transparency);
    expect(find.text('通透模式'), findsOneWidget);

    await tester.tap(find.widgetWithText(ModeChip, '自适应·高'));
    await tester.pumpAndSettle();
    expect(state.mode, NoiseMode.adaptive);
    expect(state.level, 100);
    expect(
        state.calls,
        containsAll(<String>[
          'setNoise:transparency',
          'setNoise:adaptive',
          'setAdaptiveLevel:100',
        ]));
    expect(find.text('自适应 · 强度 100'), findsOneWidget);

    await tester.tap(find.widgetWithText(ModeChip, '自适应·低'));
    await tester.pumpAndSettle();
    expect(state.mode, NoiseMode.adaptive);
    expect(state.level, 0);
    expect(state.calls.last, 'setAdaptiveLevel:0');
    expect(find.text('自适应 · 强度 0'), findsOneWidget);

    await tester.tap(find.widgetWithText(ModeChip, '降噪'));
    await tester.pumpAndSettle();
    expect(state.mode, NoiseMode.anc);
    expect(state.calls.last, 'setNoise:anc');
    expect(find.text('主动降噪'), findsOneWidget);
  });

  testWidgets('horizontal drag across the adaptive zone blends level 0..100', (
    WidgetTester tester,
  ) async {
    final GlobalKey<_NoiseHostState> key = await _pumpHost(
      tester,
      mode: NoiseMode.transparency,
      level: 60,
    );
    final _NoiseHostState state = key.currentState!;
    final Offset start = tester.getCenter(
      find.widgetWithText(ModeChip, '通透'),
    );
    final Offset low = tester.getCenter(find.widgetWithText(ModeChip, '自适应·低'));
    final Offset high = tester.getCenter(
      find.widgetWithText(ModeChip, '自适应·高'),
    );
    final Offset middle = Offset.lerp(low, high, 0.5)!;

    final TestGesture gesture = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 20));
    await gesture.moveTo(middle, timeStamp: const Duration(milliseconds: 180));
    await tester.pump(const Duration(milliseconds: 40));
    // Selection commits on release: no command while the finger is down.
    expect(state.calls, isEmpty);
    expect(find.text('自适应 · 强度 50'), findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();

    expect(state.mode, NoiseMode.adaptive);
    expect(state.level, 50);
    expect(state.calls, <String>[
      'setNoise:adaptive',
      'setAdaptiveLevel:50',
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dragging to the far edge keeps the lens inside the control', (
    WidgetTester tester,
  ) async {
    await _pumpHost(tester, mode: NoiseMode.transparency, level: 50);
    final Rect control = tester.getRect(find.byType(GlassNoiseControl));
    final Offset start = tester.getCenter(
      find.widgetWithText(ModeChip, '通透'),
    );
    final TestGesture gesture = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 20));
    await gesture.moveBy(
      const Offset(600, 0),
      timeStamp: const Duration(milliseconds: 200),
    );
    await tester.pump(const Duration(milliseconds: 40));
    Rect lens = tester.getRect(
      find.byKey(const ValueKey<String>('glass-noise-lens')),
    );
    expect(lens.left, greaterThanOrEqualTo(control.left - 0.01));
    expect(lens.right, lessThanOrEqualTo(control.right + 0.01));
    expect(lens.top, greaterThanOrEqualTo(control.top - 0.01));
    expect(lens.bottom, lessThanOrEqualTo(control.bottom + 0.01));

    await gesture.moveBy(
      const Offset(-900, 0),
      timeStamp: const Duration(milliseconds: 300),
    );
    await tester.pump(const Duration(milliseconds: 40));
    lens = tester.getRect(
      find.byKey(const ValueKey<String>('glass-noise-lens')),
    );
    expect(lens.left, greaterThanOrEqualTo(control.left - 0.01));
    expect(lens.right, lessThanOrEqualTo(control.right + 0.01));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('long press opens fine tune and vertical drag adjusts strength', (
    WidgetTester tester,
  ) async {
    final GlobalKey<_NoiseHostState> key = await _pumpHost(
      tester,
      mode: NoiseMode.adaptive,
      level: 50,
    );
    final _NoiseHostState state = key.currentState!;
    final Offset center = tester.getCenter(find.byType(GlassNoiseControl));
    final TestGesture gesture = await tester.startGesture(center);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('微调自适应强度：50'), findsOneWidget);
    await gesture.moveBy(
      const Offset(0, -40),
      timeStamp: const Duration(milliseconds: 800),
    );
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('微调自适应强度：70'), findsOneWidget);
    expect(state.calls, isEmpty);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(state.calls, <String>['setAdaptiveLevel:70']);
    expect(state.level, 70);
    expect(find.text('自适应 · 强度 70'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pulling the adaptive slider down opens fine tune', (
    WidgetTester tester,
  ) async {
    final GlobalKey<_NoiseHostState> key = await _pumpHost(
      tester,
      mode: NoiseMode.adaptive,
      level: 50,
    );
    final _NoiseHostState state = key.currentState!;
    final Offset center = tester.getCenter(find.byType(GlassNoiseControl));
    final TestGesture gesture = await tester.startGesture(center);
    await tester.pump(const Duration(milliseconds: 20));
    await gesture.moveBy(
      const Offset(0, 20),
      timeStamp: const Duration(milliseconds: 80),
    );
    await tester.pump(const Duration(milliseconds: 20));
    await gesture.moveBy(
      const Offset(0, 30),
      timeStamp: const Duration(milliseconds: 160),
    );
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.textContaining('微调自适应强度'), findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();

    final Iterable<String> adaptiveCalls = state.calls.where(
      (String c) => c.startsWith('setAdaptiveLevel:'),
    );
    expect(adaptiveCalls, hasLength(1));
    expect(state.level, lessThan(50));
    expect(find.text('自适应 · 强度 ${state.level}'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('disabled control ignores taps, drags and long presses', (
    WidgetTester tester,
  ) async {
    final GlobalKey<_NoiseHostState> key = await _pumpHost(
      tester,
      mode: NoiseMode.adaptive,
      level: 50,
      enabled: false,
    );
    final _NoiseHostState state = key.currentState!;
    expect(
      tester.widget<ModeChip>(find.widgetWithText(ModeChip, '通透')).enabled,
      isFalse,
    );
    await tester.tap(find.widgetWithText(ModeChip, '降噪'));
    await tester.pumpAndSettle();
    final Offset center = tester.getCenter(find.byType(GlassNoiseControl));
    final TestGesture gesture = await tester.startGesture(center);
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveBy(
      const Offset(80, -40),
      timeStamp: const Duration(milliseconds: 800),
    );
    await gesture.up();
    await tester.pumpAndSettle();
    expect(state.calls, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
