import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/core/aap/head_codec.dart';
import 'package:podsbridge/core/gestures/gestures.dart';
import 'package:podsbridge/core/store/pods_state.dart';
import 'package:podsbridge/ui/widgets/toggle_row.dart';

import 'fake_app_view_model.dart';
import 'test_harness.dart';

Future<void> _openHead(WidgetTester tester, FakeAppViewModel vm) async {
  await pumpDashboardApp(tester, viewModel: vm);
  await tapAndSettle(tester, find.text('头部'));
}

ButtonStyleButton _buttonWithText(WidgetTester tester, String label) {
  final Finder finder = find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate((Widget w) => w is ButtonStyleButton),
  );
  return tester.widget<ButtonStyleButton>(finder);
}

void main() {
  testWidgets('disconnected head tab explains why controls are disabled', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(initialPods: const PodsUi());
    await _openHead(tester, vm);

    expect(find.text('请先连接 AirPods。'), findsOneWidget);
    expect(find.text('朝向与加速度：等待数据'), findsOneWidget);
    expect(_buttonWithText(tester, '开始').onPressed, isNull);
    expect(_buttonWithText(tester, '停止').onPressed, isNull);
    expect(_buttonWithText(tester, '录入点头').onPressed, isNull);
    expect(_buttonWithText(tester, '录入摇头').onPressed, isNull);
    expect(_buttonWithText(tester, '清除录入').onPressed, isNotNull);

    expect(
      tester
          .widget<ToggleRow>(find.widgetWithText(ToggleRow, '开启心率传感'))
          .enabled,
      isFalse,
    );
  });

  testWidgets('start and stop head tracking drive status text', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(
      initialPods: const PodsUi(connected: true, status: '已连接'),
    );
    await _openHead(tester, vm);

    expect(find.text('跟踪未启动，点击「开始」请求传感器数据。'), findsOneWidget);
    expect(_buttonWithText(tester, '开始').onPressed, isNotNull);
    expect(_buttonWithText(tester, '停止').onPressed, isNull);

    await tapAndSettle(tester, find.text('开始'));
    expect(vm.calls, contains('setHeadTracking:true'));
    expect(
      find.text(
        '已发送启动请求，尚未收到数据；若一直如此，'
        '请检查耳机型号/固件及 AAP 控制连接。',
      ),
      findsOneWidget,
    );
    expect(_buttonWithText(tester, '开始').onPressed, isNull);
    expect(_buttonWithText(tester, '停止').onPressed, isNotNull);

    await tapAndSettle(tester, find.text('停止'));
    expect(vm.calls, contains('setHeadTracking:false'));
    expect(find.text('跟踪未启动，点击「开始」请求传感器数据。'), findsOneWidget);
  });

  testWidgets('head sample values, timestamp, raw frame and calibration', (
    WidgetTester tester,
  ) async {
    final int timestamp = DateTime(2026, 1, 2, 3, 4, 5).millisecondsSinceEpoch;
    final String rawFrame = 'A' * 200;
    final FakeAppViewModel vm = FakeAppViewModel(
      initialPods: PodsUi(
        connected: true,
        status: '已连接',
        headTracking: true,
        head: const HeadSample(
          o1: 1234,
          o2: -567,
          o3: 0,
          ax: 1000,
          ay: -2000,
        ),
        headUpdatedAtMs: timestamp,
        headRaw: rawFrame,
        hrm: false,
      ),
      nod: const GestureProfile(axis: 0, thr: 10),
    );
    await _openHead(tester, vm);

    expect(
      find.text('已收到传感器数据 · 最近更新 03:04:05'),
      findsOneWidget,
    );
    expect(
      find.text(
        '朝向 1/2/3：1.23 / -0.57 / 0.00\n'
        '加速度 水平/垂直：1.00 / -2.00',
      ),
      findsOneWidget,
    );
    expect(
      find.text('最近一帧 0x0017：${'A' * 160}'),
      findsOneWidget,
    );
    expect(find.text('点头：已录入（轴 1）　摇头：未录入'), findsOneWidget);

    await scrollTo(tester, find.text('校准字段映射'));
    await tapAndSettle(tester, find.text('校准字段映射'));
    expect(vm.calls, contains('calibrateHeadMap'));

    final Finder heartRow = find.widgetWithText(ToggleRow, '开启心率传感');
    await scrollTo(tester, heartRow);
    await tapAndSettle(tester, heartRow);
    expect(vm.calls, contains('setHrm:true'));
  });

  testWidgets('gesture learning, clearing and call takeover permission', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(
      initialPods: const PodsUi(
        connected: true,
        status: '已连接',
        headTracking: true,
      ),
    );
    await _openHead(tester, vm);

    final Finder nodButton = find.text('录入点头');
    await scrollTo(tester, nodButton);
    await tapAndSettle(tester, nodButton);
    expect(vm.calls, contains('startGestureLearn:nod'));
    expect(find.text('录入点头中，请重复动作…'), findsOneWidget);
    expect(_buttonWithText(tester, '录入点头').onPressed, isNull);
    expect(_buttonWithText(tester, '录入摇头').onPressed, isNull);

    vm.setLearning('shake');
    await settle(tester);
    expect(find.text('录入摇头中，请重复动作…'), findsOneWidget);

    final Finder clearButton = find.text('清除录入');
    await scrollTo(tester, clearButton);
    await tapAndSettle(tester, clearButton);
    expect(vm.calls, contains('clearGestures'));

    final Finder callRow = find.widgetWithText(ToggleRow, '来电时点头接听 / 摇头拒接');
    await scrollTo(tester, callRow);
    await tapAndSettle(tester, callRow);
    expect(vm.calls, contains('setGestureCalls:true'));
    expect(vm.calls, contains('requestPhonePermissions'));
  });
}
