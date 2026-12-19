import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/core/aap/aap_protocol.dart';
import 'package:podsbridge/core/store/pods_state.dart';
import 'package:podsbridge/ui/glass/glass_switch.dart';
import 'package:podsbridge/ui/glass/liquid_glass.dart';
import 'package:podsbridge/ui/shell/dashboard_shell.dart';
import 'package:podsbridge/ui/theme/app_theme.dart';
import 'package:podsbridge/ui/widgets/app_slider.dart';
import 'package:podsbridge/ui/widgets/mode_chip.dart';
import 'package:podsbridge/ui/widgets/toggle_row.dart';

import 'fake_app_view_model.dart';
import 'test_harness.dart';

Widget _glassStage(Widget child, {bool reduceMotion = false}) {
  return MaterialApp(
    theme: AppTheme.light(),
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduceMotion),
      child: Scaffold(
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: <Color>[Color(0xFF2B6EA6), Color(0xFFEF8A4C)],
            ),
          ),
          child: Center(child: child),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('LiquidGlassButton renders painted glass and handles taps', (
    WidgetTester tester,
  ) async {
    int taps = 0;
    await tester.pumpWidget(
      _glassStage(
        LiquidGlassButton(
          designHeight: 48,
          onTap: () => taps++,
          style: LiquidGlassStyle.tinted(const Color(0xFF2B6EA6)),
          child: const SizedBox(
              width: 120, height: 48, child: Center(child: Text('按钮'))),
        ),
      ),
    );
    expect(find.byType(LiquidGlass), findsOneWidget);
    expect(find.text('按钮'), findsOneWidget);
    await tester.tap(find.text('按钮'));
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('GlassPressRegion springs animate on press and settle on release',
      (
    WidgetTester tester,
  ) async {
    GlassPressValues latest = GlassPressValues.idle;
    await tester.pumpWidget(
      _glassStage(
        GlassPressRegion(
          builder: (BuildContext context, GlassPressValues values, Widget? _) {
            latest = values;
            return const SizedBox(width: 120, height: 48, child: Text('press'));
          },
        ),
      ),
    );
    final TestGesture gesture = await tester.startGesture(
      tester.getCenter(find.text('press')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(latest.press, greaterThan(0.2));
    expect(latest.glow, greaterThan(0.1));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(latest.press, closeTo(0, 1e-3));
    expect(latest.glow, closeTo(0, 1e-3));
  });

  testWidgets('hover-style press respects reduced motion', (
    WidgetTester tester,
  ) async {
    GlassPressValues latest = GlassPressValues.idle;
    await tester.pumpWidget(
      _glassStage(
        reduceMotion: true,
        GlassPressRegion(
          builder: (BuildContext context, GlassPressValues values, Widget? _) {
            latest = values;
            return const SizedBox(width: 120, height: 48, child: Text('press'));
          },
        ),
      ),
    );
    final TestGesture gesture = await tester.startGesture(
      tester.getCenter(find.text('press')),
    );
    await tester.pump();
    expect(latest.press, 1);
    expect(latest.glow, 1);
    await gesture.up();
    await tester.pump();
    expect(latest.press, 0);
    expect(latest.glow, 0);
  });

  testWidgets(
      'LiquidGlassScope false keeps the painted fallback without errors', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _glassStage(
        LiquidGlassScope(
          enabled: false,
          child: LiquidGlass(
            designHeight: 48,
            style: LiquidGlassStyle.frosted(),
            child: const SizedBox(
                width: 100, height: 48, child: Center(child: Text('scope'))),
          ),
        ),
      ),
    );
    expect(find.text('scope'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AppSlider keeps Slider contract and commits on release', (
    WidgetTester tester,
  ) async {
    double value = 20;
    final List<double> changes = <double>[];
    final List<double> commits = <double>[];
    await tester.pumpWidget(
      _glassStage(
        StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            return SizedBox(
              width: 300,
              child: AppSlider(
                value: value,
                onChanged: (double v) {
                  changes.add(v);
                  setState(() => value = v);
                },
                onChangeEnd: commits.add,
              ),
            );
          },
        ),
      ),
    );
    expect(find.byType(Slider), findsOneWidget);
    await tester.drag(find.byType(Slider), const Offset(100, 0));
    await tester.pumpAndSettle();
    expect(changes, isNotEmpty);
    expect(commits, hasLength(1));
    expect(value, greaterThan(20));
  });

  testWidgets('AppSlider disabled exposes null callbacks and ignores drags', (
    WidgetTester tester,
  ) async {
    final List<double> changes = <double>[];
    await tester.pumpWidget(
      _glassStage(
        SizedBox(
          width: 300,
          child: AppSlider(
            value: 50,
            enabled: false,
            onChanged: changes.add,
          ),
        ),
      ),
    );
    final Slider slider = tester.widget<Slider>(find.byType(Slider));
    expect(slider.onChanged, isNull);
    expect(slider.onChangeEnd, isNull);
    await tester.drag(find.byType(Slider), const Offset(80, 0));
    await tester.pumpAndSettle();
    expect(changes, isEmpty);
  });

  testWidgets('ToggleRow uses the liquid glass switch and settles after toggle',
      (
    WidgetTester tester,
  ) async {
    bool value = false;
    await tester.pumpWidget(
      _glassStage(
        StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            return SizedBox(
              width: 300,
              child: ToggleRow(
                title: '切换项',
                value: value,
                onChanged: (bool next) {
                  setState(() => value = next);
                },
              ),
            );
          },
        ),
      ),
    );
    expect(find.byType(GlassSwitch), findsOneWidget);
    await tester.tap(find.text('切换项'));
    await tester.pumpAndSettle();
    expect(value, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ToggleRow respects reduced motion', (WidgetTester tester) async {
    bool value = true;
    await tester.pumpWidget(
      _glassStage(
        reduceMotion: true,
        StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            return SizedBox(
              width: 300,
              child: ToggleRow(
                title: '切换项',
                value: value,
                onChanged: (bool next) {
                  setState(() => value = next);
                },
              ),
            );
          },
        ),
      ),
    );
    await tester.tap(find.text('切换项'));
    await tester.pumpAndSettle();
    expect(value, isFalse);
  });

  testWidgets('ModeChip keeps ChoiceChip inside its glass pill', (
    WidgetTester tester,
  ) async {
    bool tapped = false;
    await tester.pumpWidget(
      _glassStage(
        ModeChip(
          label: '降噪',
          selected: true,
          liveBackdrop: true,
          onSelected: () => tapped = true,
        ),
      ),
    );
    expect(find.byType(ChoiceChip), findsOneWidget);
    expect(find.byType(LiquidGlass), findsOneWidget);
    await tester.tap(find.text('降噪'));
    await tester.pumpAndSettle();
    expect(tapped, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Dashboard glass dock switches tabs and settles', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const PodsUi connected = PodsUi(
      connected: true,
      status: '已连接 · 反射',
      deviceName: 'AirPods Pro',
      deviceAddress: 'AA:BB:CC:DD:EE:FF',
      noise: NoiseMode.anc,
    );
    final FakeAppViewModel vm = FakeAppViewModel(initialPods: connected);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.fromSeed(0xFF2B6EA6, Brightness.light),
        home: DashboardShell(viewModel: vm),
      ),
    );
    await settle(tester);
    expect(find.byType(LiquidGlass).evaluate().length, greaterThanOrEqualTo(3));
    expect(find.byType(NavigationBar), findsOneWidget);
    await tester.tap(find.text('音效'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('均衡器 / 音效'), findsOneWidget);
  });
}
