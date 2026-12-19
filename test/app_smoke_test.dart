import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/app/podsbridge_app.dart';
import 'package:podsbridge/core/aap/aap_protocol.dart';
import 'package:podsbridge/core/media/now_playing.dart';
import 'package:podsbridge/core/store/pods_state.dart';
import 'package:podsbridge/ui/widgets/labeled_slider.dart';
import 'package:podsbridge/ui/widgets/mode_chip.dart';
import 'package:podsbridge/ui/widgets/toggle_row.dart';

import 'ui/fake_app_view_model.dart';
import 'ui/test_harness.dart';

const PodsUi _connectedPods = PodsUi(
  connected: true,
  status: '已连接 · 反射',
  deviceName: '阿东的 AirPods',
  deviceAddress: 'AA:BB:CC:DD:EE:FF',
  battery: <Part, Battery>{
    Part.left: Battery(80, Charge.charging),
    Part.right: Battery(70, Charge.unknown),
    Part.case_: Battery(50, Charge.discharging),
  },
  ear: (Ear.inEar, Ear.out),
  noise: NoiseMode.anc,
  convAware: true,
  adaptiveLevel: 60,
);

void main() {
  testWidgets('PodsBridgeApp builds with the view model', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(
      initialPods: _connectedPods,
    );
    await tester.pumpWidget(PodsBridgeApp(viewModel: vm));
    await settle(tester);

    expect(find.text('PodsBridge'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('自动化'), findsOneWidget);
  });

  testWidgets('dashboard builds and switches across the four tabs', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(
      initialPods: _connectedPods,
    );
    await pumpDashboardApp(tester, viewModel: vm);

    expect(vm.calls, contains('initialize'));
    expect(find.text('PodsBridge'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('控制'), findsOneWidget);
    expect(find.text('音效'), findsOneWidget);
    expect(find.text('头部'), findsOneWidget);
    expect(find.text('诊断'), findsOneWidget);

    expect(find.text('正在播放'), findsOneWidget);
    expect(find.text('当前没有媒体'), findsOneWidget);
    expect(find.text('打开'), findsOneWidget);
    expect(find.text('阿东的 AirPods'), findsOneWidget);
    expect(find.text('自动化'), findsOneWidget);
    expect(find.text('耳机调节 / 通透细调'), findsOneWidget);
    expect(find.text('触控'), findsOneWidget);
    expect(find.text('听力保护'), findsOneWidget);
    expect(find.text('重命名'), findsOneWidget);

    await tapAndSettle(tester, find.text('音效'));
    expect(find.text('均衡器 / 音效'), findsOneWidget);
    expect(find.text('耳机端均衡器'), findsOneWidget);
    expect(find.text('系统空间音频状态（只读）'), findsOneWidget);

    await tapAndSettle(tester, find.text('头部'));
    expect(find.text('头部传感器跟踪'), findsOneWidget);
    expect(find.text('心率（Pro 3）'), findsOneWidget);
    expect(find.text('点头 / 摇头手势（实验）'), findsOneWidget);

    await tapAndSettle(tester, find.text('诊断'));
    expect(find.text('设备信息'), findsOneWidget);
    expect(find.text('Shizuku 特权通道'), findsOneWidget);
    expect(find.text('Xiaomi HyperOS 适配'), findsOneWidget);
    expect(find.text('连接日志'), findsOneWidget);

    await tapAndSettle(tester, find.text('控制'));
    expect(find.text('自动化'), findsOneWidget);
    expect(find.text('重命名'), findsOneWidget);
  });

  testWidgets('permission banner requests Bluetooth permissions', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(
      hasBluetoothPermission: false,
      initialPods: const PodsUi(),
    );
    await pumpDashboardApp(tester, viewModel: vm);

    expect(find.text('需要授权'), findsOneWidget);
    expect(find.text('需要「附近的设备」权限才能连接 AirPods'), findsOneWidget);
    expect(find.text('授予权限'), findsOneWidget);

    await tapAndSettle(tester, find.text('授予权限'));

    expect(vm.calls, contains('requestBluetoothPermissions'));
    expect(find.text('需要授权'), findsNothing);
  });

  testWidgets('noise chip invokes setNoise', (WidgetTester tester) async {
    final FakeAppViewModel vm = FakeAppViewModel(
      initialPods: const PodsUi(connected: true, status: '已连接'),
    );
    await pumpDashboardApp(tester, viewModel: vm);

    final Finder chip = find.widgetWithText(ModeChip, '降噪');
    await scrollTo(tester, chip);
    await tapAndSettle(tester, chip);

    expect(vm.calls, contains('setNoise:anc'));
  });

  testWidgets('toggle, rename and slider callbacks reach the view model', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(
      initialPods: _connectedPods,
    );
    await pumpDashboardApp(tester, viewModel: vm);

    final Finder toggle = find.widgetWithText(ToggleRow, '摘下任意一只就暂停');
    await scrollTo(tester, toggle);
    await tapAndSettle(tester, toggle);
    expect(vm.calls, contains('setPauseOnAnyRemoval:true'));

    final Finder nameField = find.byType(TextField);
    await scrollTo(tester, nameField);
    await tester.enterText(nameField, '新名字');
    await tester.pump();
    final Finder applyButton = find.widgetWithText(FilledButton, '应用');
    await scrollTo(tester, applyButton);
    await tapAndSettle(tester, applyButton);
    expect(vm.calls, contains('rename:新名字'));

    final Finder assistSlider = find.descendant(
      of: find.byWidgetPredicate(
        (Widget widget) => widget is LabeledSlider && widget.label == '增音',
      ),
      matching: find.byType(Slider),
    );
    await scrollTo(tester, assistSlider);
    await tester.drag(assistSlider, const Offset(80, 0));
    await settle(tester);
    expect(vm.callsStartingWith('setAssist:'), isNotEmpty);
  });

  testWidgets('now playing screen opens and closes from the entry card', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(
      initialPods: const PodsUi(connected: true, status: '已连接'),
      initialNowPlaying: NowPlaying(
        title: '测试歌曲',
        artist: '测试歌手',
        playing: false,
        positionMs: 1000,
        durationMs: 4000,
      ),
    );
    await pumpDashboardApp(tester, viewModel: vm);

    expect(find.text('测试歌曲'), findsOneWidget);
    expect(find.text('测试歌手'), findsOneWidget);

    await tapAndSettle(tester, find.text('打开'));
    expect(find.text('测试歌曲'), findsOneWidget);
    expect(find.text('测试歌手'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('打开'), findsNothing);

    await tapAndSettle(tester, find.byTooltip('关闭'));
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('打开'), findsOneWidget);
  });

  testWidgets('last error banner is shown and can be dismissed', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(
      initialPods: const PodsUi(),
      lastError: '连接失败，请重试',
    );
    await pumpDashboardApp(tester, viewModel: vm);

    expect(find.text('操作未完成'), findsOneWidget);
    expect(find.text('连接失败，请重试'), findsOneWidget);

    await tapAndSettle(tester, find.text('知道了'));
    expect(vm.lastError, isNull);
    expect(find.text('操作未完成'), findsNothing);
  });

  testWidgets('renders in dark theme at the default 800x600 surface', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(
      initialPods: _connectedPods,
      isXiaomi: true,
      isHyperOs: true,
      hyperOsVersion: '4',
      seedArgb: 0xFF8E3B2F,
    );
    await pumpDashboardApp(
      tester,
      viewModel: vm,
      brightness: Brightness.dark,
    );

    expect(find.text('PodsBridge'), findsOneWidget);

    await tapAndSettle(tester, find.text('诊断'));
    expect(find.text('Xiaomi HyperOS 适配'), findsOneWidget);
    expect(find.text('Xiaomi HyperOS 4'), findsOneWidget);
  });
}
