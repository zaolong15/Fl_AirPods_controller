import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/core/aap/aap_protocol.dart';
import 'package:podsbridge/core/store/pods_state.dart';
import 'package:podsbridge/ui/glass/glass_segmented.dart';
import 'package:podsbridge/ui/screens/control_tab.dart';
import 'package:podsbridge/ui/shell/dashboard_shell.dart';
import 'package:podsbridge/ui/theme/app_theme.dart';
import 'package:podsbridge/ui/widgets/mode_chip.dart';

import 'fake_app_view_model.dart';
import 'test_harness.dart';

Widget _host(Widget child) {
  return MaterialApp(
    theme: AppTheme.light(),
    home: Scaffold(body: Center(child: SizedBox(width: 320, child: child))),
  );
}

Widget _segmentOverlay(List<String> labels, int selected) {
  return Row(
    children: <Widget>[
      for (int i = 0; i < labels.length; i++)
        Expanded(
          child: Center(
            child: Text(
              labels[i],
              style: TextStyle(
                fontWeight: i == selected ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
        ),
    ],
  );
}

void main() {
  testWidgets('drag slides the lens and selects segments live, then snaps', (
    WidgetTester tester,
  ) async {
    int selected = 0;
    final List<int> calls = <int>[];
    await tester.pumpWidget(
      _host(
        StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            return GlassSegmentedControl(
              itemCount: 4,
              selectedIndex: selected,
              height: 50,
              onSelected: (int i) {
                calls.add(i);
                setState(() => selected = i);
              },
              overlay: _segmentOverlay(
                <String>['一', '二', '三', '四'],
                selected,
              ),
            );
          },
        ),
      ),
    );
    final Offset start = tester.getCenter(find.text('一'));
    final Offset target = tester.getCenter(find.text('三'));
    final TestGesture gesture = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 20));
    await gesture.moveTo(
      tester.getCenter(find.text('二')),
      timeStamp: const Duration(milliseconds: 80),
    );
    await tester.pump(const Duration(milliseconds: 20));
    await gesture.moveTo(target, timeStamp: const Duration(milliseconds: 160));
    await tester.pump(const Duration(milliseconds: 40));
    // Reference GlassLens behaviour: dragging previews the lens, selection is
    // committed on release.
    expect(calls, isEmpty);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(selected, 2);
    expect(calls, <int>[2]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a short fast flick advances one segment', (
    WidgetTester tester,
  ) async {
    int selected = 0;
    await tester.pumpWidget(
      _host(
        StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            return GlassSegmentedControl(
              itemCount: 4,
              selectedIndex: selected,
              height: 50,
              flickVelocity: 300,
              onSelected: (int i) => setState(() => selected = i),
              overlay: _segmentOverlay(
                <String>['一', '二', '三', '四'],
                selected,
              ),
            );
          },
        ),
      ),
    );
    final Offset start = tester.getCenter(find.text('一'));
    final TestGesture gesture = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 10));
    await gesture.moveBy(
      const Offset(40, 0),
      timeStamp: const Duration(milliseconds: 30),
    );
    await tester.pump(const Duration(milliseconds: 10));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(selected, 1);
  });

  testWidgets('disabled segmented control ignores drags', (
    WidgetTester tester,
  ) async {
    final List<int> calls = <int>[];
    await tester.pumpWidget(
      _host(
        GlassSegmentedControl(
          itemCount: 4,
          selectedIndex: 1,
          height: 50,
          enabled: false,
          onSelected: calls.add,
          overlay: _segmentOverlay(<String>['一', '二', '三', '四'], 1),
        ),
      ),
    );
    final TestGesture gesture = await tester.startGesture(
      tester.getCenter(find.text('二')),
    );
    await gesture.moveTo(tester.getCenter(find.text('四')));
    await tester.pump(const Duration(milliseconds: 50));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('noise mode chips drag across the liquid glass slider', (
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
      noise: NoiseMode.off,
    );
    final FakeAppViewModel vm = FakeAppViewModel(initialPods: connected);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: ControlTab(viewModel: vm, onOpenPlayer: () {}),
          ),
        ),
      ),
    );
    await settle(tester);
    final Finder from = find.widgetWithText(ModeChip, '关闭');
    final Finder to = find.widgetWithText(ModeChip, '自适应');
    await scrollTo(tester, from);
    final Offset start = tester.getCenter(from);
    final Offset target = tester.getCenter(to);
    final TestGesture gesture = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 20));
    await gesture.moveTo(target, timeStamp: const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 40));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(
      vm.calls.where((String c) => c.startsWith('setNoise:')),
      isNotEmpty,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('swiping the bottom dock switches tabs', (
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
        theme: AppTheme.light(),
        home: DashboardShell(viewModel: vm),
      ),
    );
    await settle(tester);
    expect(find.text('控制'), findsOneWidget);
    final Offset start = tester.getCenter(find.text('控制'));
    final Offset target = tester.getCenter(find.text('音效'));
    final TestGesture gesture = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 20));
    await gesture.moveTo(target, timeStamp: const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 40));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('均衡器 / 音效'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
