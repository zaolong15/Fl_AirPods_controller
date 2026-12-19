import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/core/aap/aap_protocol.dart';
import 'package:podsbridge/core/ble/ble_battery.dart';
import 'package:podsbridge/core/store/pods_state.dart';
import 'package:podsbridge/ui/app_view_model.dart';
import 'package:podsbridge/ui/glass/glass_noise_control.dart';
import 'package:podsbridge/ui/widgets/battery_bar.dart';
import 'package:podsbridge/ui/widgets/labeled_slider.dart';
import 'package:podsbridge/ui/widgets/mode_chip.dart';
import 'package:podsbridge/ui/widgets/toggle_row.dart';

import 'fake_app_view_model.dart';
import 'test_harness.dart';

const PodsUi _connectedPods = PodsUi(
  connected: true,
  status: '已连接 · 反射',
  deviceName: '阿东的 AirPods',
  deviceAddress: 'AA:BB:CC:DD:EE:FF',
  battery: <Part, Battery>{
    Part.left: Battery(80, Charge.charging),
    Part.right: Battery(60, Charge.unknown),
    Part.case_: Battery(40, Charge.discharging),
  },
  ear: (Ear.inEar, Ear.out),
  noise: NoiseMode.anc,
  convAware: true,
  adaptiveLevel: 60,
  clickHold: 1,
  hearingProtect: true,
  ppeCap: 2,
  assistAmp: 40,
  assistTone: 60,
  assistBalance: 70,
  meta: Meta(name: 'AirPods Pro', model: 'A3048', firmware: '7A305'),
  autoPause: true,
  pauseOnAnyRemoval: false,
  caDuck: true,
  swapLeftRight: false,
  standby: false,
  bleFallback: true,
  gestureCalls: false,
);

void main() {
  testWidgets('device card shows batteries, metadata, ear state and actions', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(initialPods: _connectedPods);
    await pumpDashboardApp(tester, viewModel: vm);

    expect(find.text('阿东的 AirPods'), findsOneWidget);
    expect(find.text('已连接 · 反射'), findsOneWidget);
    expect(find.text('80% ⚡'), findsOneWidget);
    expect(find.text('60%'), findsOneWidget);
    expect(find.text('40%'), findsOneWidget);
    expect(find.text('AirPods Pro · A3048 · 固件 7A305'), findsOneWidget);
    expect(find.text('佩戴：IN_EAR / OUT'), findsOneWidget);

    await scrollTo(tester, find.text('断开'));
    await tapAndSettle(tester, find.text('断开'));
    expect(vm.calls, contains('disconnectDevice'));

    await scrollTo(tester, find.text('响铃定位'));
    await tapAndSettle(tester, find.text('响铃定位'));
    expect(vm.calls, contains('toggleRinger'));
    expect(find.text('停止响铃'), findsOneWidget);
  });

  testWidgets('swapLeftRight swaps the left and right battery rows', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(
      initialPods: _connectedPods.copyWith(swapLeftRight: true),
    );
    await pumpDashboardApp(tester, viewModel: vm);

    final List<BatteryBar> bars =
        tester.widgetList<BatteryBar>(find.byType(BatteryBar)).toList();
    expect(bars, hasLength(3));
    expect(bars[0].label, '左');
    expect(bars[0].battery?.level, 60);
    expect(bars[1].label, '右');
    expect(bars[1].battery?.level, 80);
    expect(bars[2].label, '盒');
    expect(bars[2].battery?.level, 40);
  });

  testWidgets('offline BLE card appears only when disconnected', (
    WidgetTester tester,
  ) async {
    const BleReading reading = BleReading(
      left: 30,
      right: 40,
      caseBattery: 50,
      chargeL: true,
      chargeR: false,
      chargeCase: false,
      rssi: -60,
      seenAt: 0,
    );
    final FakeAppViewModel vm = FakeAppViewModel(
      initialPods: const PodsUi(ble: reading),
    );
    await pumpDashboardApp(tester, viewModel: vm);

    expect(find.text('离线电量（BLE 广播，实验）'), findsOneWidget);
    expect(find.text('左 30% ⚡　右 40%　盒 50%'), findsOneWidget);
    expect(
      find.text(
        '信号 -60 dBm。取的是附近信号最强的一副 AirPods，'
        '周围有别人的可能读到别人的。',
      ),
      findsOneWidget,
    );

    vm.setUi(const PodsUi(ble: reading, swapLeftRight: true));
    await settle(tester);
    expect(find.text('左 40%　右 30% ⚡　盒 50%'), findsOneWidget);

    vm.setUi(_connectedPods.copyWith(ble: reading));
    await settle(tester);
    expect(find.text('离线电量（BLE 广播，实验）'), findsNothing);
  });

  testWidgets('bonded devices list connects and disables while connecting', (
    WidgetTester tester,
  ) async {
    const List<BondedDeviceInfo> devices = <BondedDeviceInfo>[
      BondedDeviceInfo(name: 'AirPods Pro', address: '11:22:33:44:55:66'),
      BondedDeviceInfo(name: '', address: 'AA:BB'),
    ];
    final FakeAppViewModel vm = FakeAppViewModel(
      initialPods: const PodsUi(),
      initialBondedDevices: devices,
    );
    await pumpDashboardApp(tester, viewModel: vm);

    expect(find.text('选择已配对的设备'), findsOneWidget);
    expect(find.text('AirPods Pro'), findsOneWidget);
    expect(find.text('11:22:33:44:55:66'), findsOneWidget);
    expect(find.text('未知设备'), findsOneWidget);
    expect(find.text('AA:BB'), findsOneWidget);

    final Finder firstConnect = find.ancestor(
      of: find.text('连接').first,
      matching: find.byWidgetPredicate((Widget w) => w is FilledButton),
    );
    expect(tester.widget<FilledButton>(firstConnect).onPressed, isNotNull);

    await scrollTo(tester, find.text('连接').first);
    await tapAndSettle(tester, find.text('连接').first);
    expect(vm.calls, contains('connectDevice:11:22:33:44:55:66'));

    await scrollTo(tester, find.byTooltip('刷新已配对设备'));
    await tapAndSettle(tester, find.byTooltip('刷新已配对设备'));
    expect(vm.calls, contains('refreshBondedDevices'));

    final FakeAppViewModel connectingVm = FakeAppViewModel(
      initialPods: const PodsUi(connecting: true),
      initialBondedDevices: devices,
    );
    await pumpDashboardApp(tester, viewModel: connectingVm);
    final Finder disabledConnect = find.ancestor(
      of: find.text('连接').first,
      matching: find.byWidgetPredicate((Widget w) => w is FilledButton),
    );
    expect(tester.widget<FilledButton>(disabledConnect).onPressed, isNull);

    final FakeAppViewModel emptyVm = FakeAppViewModel(
      initialPods: const PodsUi(),
    );
    await pumpDashboardApp(tester, viewModel: emptyVm);
    expect(
      find.text('没有已配对设备，或还没授予蓝牙权限。请先在系统设置里把 AirPods 配对。'),
      findsOneWidget,
    );
  });

  testWidgets(
      'unified noise slider, separate off option and conversation awareness', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(initialPods: _connectedPods);
    await pumpDashboardApp(tester, viewModel: vm);

    final Finder ancChip = find.widgetWithText(ModeChip, '降噪');
    expect(tester.widget<ModeChip>(ancChip).selected, isTrue);
    expect(find.widgetWithText(ModeChip, '通透'), findsOneWidget);
    expect(find.widgetWithText(ModeChip, '自适应·低'), findsOneWidget);
    expect(find.widgetWithText(ModeChip, '自适应·高'), findsOneWidget);
    expect(find.byType(GlassNoiseControl), findsOneWidget);
    // The old separate adaptive slider is folded into the unified slider.
    expect(
      find.byWidgetPredicate(
        (Widget w) => w is LabeledSlider && w.label == '自适应强度',
      ),
      findsNothing,
    );

    final Finder offChip = find.widgetWithText(ModeChip, '关闭');
    await scrollTo(tester, offChip);
    await tapAndSettle(tester, offChip);
    expect(vm.calls, contains('setNoise:off'));

    final Finder transparencyChip = find.widgetWithText(ModeChip, '通透');
    await scrollTo(tester, transparencyChip);
    await tapAndSettle(tester, transparencyChip);
    expect(vm.calls, contains('setNoise:transparency'));

    final Finder adaptiveHighChip = find.widgetWithText(ModeChip, '自适应·高');
    await scrollTo(tester, adaptiveHighChip);
    await tapAndSettle(tester, adaptiveHighChip);
    expect(vm.calls, contains('setNoise:adaptive'));
    expect(vm.calls, contains('setAdaptiveLevel:100'));
    expect(find.text('自适应 · 强度 100'), findsOneWidget);

    final Finder convRow = find.widgetWithText(ToggleRow, '对话感知（AirPods 端）');
    await scrollTo(tester, convRow);
    await tapAndSettle(tester, convRow);
    expect(vm.calls, contains('setConvAware:false'));

    final FakeAppViewModel offlineVm =
        FakeAppViewModel(initialPods: const PodsUi());
    await pumpDashboardApp(tester, viewModel: offlineVm);
    expect(
      tester.widget<ModeChip>(find.widgetWithText(ModeChip, '降噪')).enabled,
      isFalse,
    );
    expect(
      tester.widget<ModeChip>(find.widgetWithText(ModeChip, '关闭')).enabled,
      isFalse,
    );
    expect(
      tester.widget<GlassNoiseControl>(find.byType(GlassNoiseControl)).enabled,
      isFalse,
    );
    expect(
      tester
          .widget<ToggleRow>(
            find.widgetWithText(ToggleRow, '对话感知（AirPods 端）'),
          )
          .enabled,
      isFalse,
    );
  });

  testWidgets('hearing assist, long-press action and hearing protection', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(initialPods: _connectedPods);
    await pumpDashboardApp(tester, viewModel: vm);

    final Finder ampSlider = find.descendant(
      of: find.byWidgetPredicate(
        (Widget w) => w is LabeledSlider && w.label == '增音',
      ),
      matching: find.byType(Slider),
    );
    await scrollTo(tester, ampSlider);
    await tester.drag(ampSlider, const Offset(80, 0));
    await settle(tester);
    final String assistCall = vm.callsStartingWith('setAssist:').last;
    final List<String> parts = assistCall.split(':');
    expect(parts, hasLength(4));
    expect(parts[1], isNot('40'));
    expect(parts[2], '60');
    expect(parts[3], '70');

    final Finder longPressChip = find.widgetWithText(ModeChip, '噪声控制');
    expect(
      tester.widget<ModeChip>(find.widgetWithText(ModeChip, 'Siri')).selected,
      isTrue,
    );
    await scrollTo(tester, longPressChip);
    await tapAndSettle(tester, longPressChip);
    expect(vm.calls, contains('setClickHold:0'));

    expect(find.text('上限等级：档 2'), findsOneWidget);
    final Finder protectRow = find.widgetWithText(ToggleRow, '降低高音量 / 听力保护');
    await scrollTo(tester, protectRow);
    await tapAndSettle(tester, protectRow);
    expect(vm.calls, contains('setHearingProtect:false'));

    final Finder capChip = find.widgetWithText(ModeChip, '档 3');
    await scrollTo(tester, capChip);
    await tapAndSettle(tester, capChip);
    expect(vm.calls, contains('setPpeCap:3'));
    expect(find.text('上限等级：档 3'), findsOneWidget);
  });

  testWidgets('automation toggles call setters and warn about standby', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(
      initialPods: _connectedPods.copyWith(standby: true, deviceAddress: ''),
    );
    await pumpDashboardApp(tester, viewModel: vm);

    expect(
      find.text('待命需要先手动连接成功一次，用来记住你的 AirPods。'),
      findsOneWidget,
    );

    Future<void> toggle(String title) async {
      final Finder row = find.widgetWithText(ToggleRow, title);
      await scrollTo(tester, row);
      await tapAndSettle(tester, row);
    }

    await toggle('摘下耳机自动暂停 / 戴上恢复');
    expect(vm.calls, contains('setAutoPause:false'));
    await toggle('摘下任意一只就暂停');
    expect(vm.calls, contains('setPauseOnAnyRemoval:true'));
    await toggle('你说话时自动降低媒体音量');
    expect(vm.calls, contains('setCaDuck:false'));
    await toggle('交换左右电量显示（若与实际相反）');
    expect(vm.calls, contains('setSwapLeftRight:true'));
    await toggle('待命模式：AirPods 连上手机后自动接管（常驻通知）');
    expect(vm.calls, contains('setStandby:false'));
    expect(
      find.text('待命需要先手动连接成功一次，用来记住你的 AirPods。'),
      findsNothing,
    );
    await toggle('连不上时用 BLE 广播读取电量（实验）');
    expect(vm.calls, contains('setBleFallback:false'));
    await toggle('来电时点头接听 / 摇头拒接');
    expect(vm.calls, contains('setGestureCalls:true'));
    expect(vm.calls, contains('requestPhonePermissions'));
  });

  testWidgets('Xiaomi/HyperOS guidance appears only on Xiaomi devices', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(
      initialPods: _connectedPods,
      isXiaomi: true,
      isHyperOs: true,
      hyperOsVersion: '3',
    );
    await pumpDashboardApp(tester, viewModel: vm);

    expect(
      find.text(
        '小米系统请把本 App 设为「无限制」省电策略并允许自启动，'
        '否则待命模式会被系统杀掉。',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'HyperOS 3 / 4 的后台限制更严格：请允许自启动，并把省电策略设为「无限制」。',
      ),
      findsOneWidget,
    );

    const List<List<String>> guidanceActions = <List<String>>[
      <String>['打开自启动设置', 'openAutostartSettings'],
      <String>['打开电池设置', 'openBatterySettings'],
      <String>['忽略电池优化', 'requestIgnoreBatteryOptimizations'],
    ];
    for (final List<String> action in guidanceActions) {
      final Finder button = find.text(action[0]);
      await scrollTo(tester, button);
      await tapAndSettle(tester, button);
      expect(vm.calls, contains(action[1]));
    }

    final FakeAppViewModel otherVm = FakeAppViewModel(
      initialPods: _connectedPods,
    );
    await pumpDashboardApp(tester, viewModel: otherVm);
    expect(find.text('打开自启动设置'), findsNothing);
    expect(
      find.text(
        '小米系统请把本 App 设为「无限制」省电策略并允许自启动，'
        '否则待命模式会被系统杀掉。',
      ),
      findsNothing,
    );
  });

  testWidgets('rename applies only when connected and non-blank', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(initialPods: _connectedPods);
    await pumpDashboardApp(tester, viewModel: vm);

    final Finder applyFinder = find.widgetWithText(FilledButton, '应用');
    expect(tester.widget<FilledButton>(applyFinder).onPressed, isNull);

    final Finder field = find.byType(TextField);
    await scrollTo(tester, field);
    await tester.enterText(field, '   ');
    await tester.pump();
    expect(tester.widget<FilledButton>(applyFinder).onPressed, isNull);

    await tester.enterText(field, '新名字');
    await tester.pump();
    expect(tester.widget<FilledButton>(applyFinder).onPressed, isNotNull);

    await scrollTo(tester, applyFinder);
    await tapAndSettle(tester, applyFinder);
    expect(vm.calls, contains('rename:新名字'));

    final FakeAppViewModel offlineVm =
        FakeAppViewModel(initialPods: const PodsUi());
    await pumpDashboardApp(tester, viewModel: offlineVm);
    await scrollTo(tester, find.byType(TextField));
    await tester.enterText(find.byType(TextField), '新名字');
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '应用'))
          .onPressed,
      isNull,
    );
  });
}
