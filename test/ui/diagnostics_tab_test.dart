import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/core/aap/aap_protocol.dart';
import 'package:podsbridge/core/store/pods_state.dart';
import 'package:podsbridge/ui/app_view_model.dart';

import 'fake_app_view_model.dart';
import 'test_harness.dart';

Future<void> _openDiagnostics(
  WidgetTester tester,
  FakeAppViewModel vm,
) async {
  await pumpDashboardApp(tester, viewModel: vm);
  await tapAndSettle(tester, find.text('诊断'));
}

void main() {
  testWidgets('diagnostics shows device, Shizuku and HyperOS details', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(
      initialPods: const PodsUi(
        connected: true,
        status: '已连接 · Shizuku',
        shizuku: '已授权',
        transport: Transport.shizuku,
      ),
      initialDeviceInfo: const DeviceInfo(
        manufacturer: 'Xiaomi',
        model: '24129PN74C',
        androidRelease: '15',
        sdkInt: 35,
        securityPatch: '2025-05-01',
        display: 'HyperOS 3.0.5',
      ),
      initialSelfCheck: const SelfCheckInfo(
        hiddenApi: true,
        ctor6: false,
        ctor8: true,
        l2capMethod: false,
      ),
      isXiaomi: true,
      isHyperOs: true,
      hyperOsVersion: '3',
      l2capCapabilityLabel: '不可用（已回退）',
    );
    await _openDiagnostics(tester, vm);

    expect(
      find.text(
        'Xiaomi 24129PN74C · Android 15（API 35）\n'
        '补丁 2025-05-01\n'
        'HyperOS 3.0.5',
      ),
      findsOneWidget,
    );
    expect(
      find.text('状态：已授权　L2CAP：不可用（已回退）'),
      findsOneWidget,
    );
    expect(find.text('当前通道：Shizuku'), findsOneWidget);
    expect(
      find.text(
        '启动自检：HiddenApiBypass ✓ · 6 参构造器 ✗ · '
        '8 参构造器 ✓ · createL2capChannel ✗',
      ),
      findsOneWidget,
    );
    expect(find.text('Xiaomi HyperOS 3'), findsOneWidget);
    expect(find.text('未忽略'), findsOneWidget);
    expect(find.text('HyperOS 3 / 4 后台保活'), findsOneWidget);

    for (final List<String> action in const <List<String>>[
      <String>['授权', 'requestShizukuPermission'],
      <String>['授予蓝牙权限', 'grantBluetoothViaShizuku'],
      <String>['重置通道探测缓存', 'resetShizukuCapability'],
      <String>['打开自启动设置', 'openAutostartSettings'],
      <String>['打开电池设置', 'openBatterySettings'],
      <String>['应用详情设置', 'openAppDetailsSettings'],
    ]) {
      final Finder button = find.text(action[0]);
      await scrollTo(tester, button);
      await tapAndSettle(tester, button);
      expect(vm.calls, contains(action[1]));
    }

    final Finder ignoreButton = find.text('忽略电池优化');
    await scrollTo(tester, ignoreButton);
    await tapAndSettle(tester, ignoreButton);
    expect(vm.calls, contains('requestIgnoreBatteryOptimizations'));
    expect(find.text('已忽略'), findsOneWidget);
  });

  testWidgets('degraded transport and non-Xiaomi detection are reported', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(
      initialPods: const PodsUi(
        status: '已连接',
        connected: true,
        transport: Transport.reflection,
        transportDegraded: true,
      ),
    );
    await _openDiagnostics(tester, vm);

    expect(
      find.text('当前通道：反射（降级运行：Shizuku 已断开，会话仍在跑）'),
      findsOneWidget,
    );
    expect(find.text('非小米设备'), findsOneWidget);
    expect(
      find.text('当前设备不是小米 / Redmi，以下入口可能不可用。'),
      findsOneWidget,
    );
    expect(find.text('HyperOS 3 / 4 后台保活'), findsNothing);
  });

  testWidgets('logs show the last 80 entries and copy/probe actions work', (
    WidgetTester tester,
  ) async {
    final List<String> logs = List<String>.generate(
      100,
      (int index) => 'line $index',
    );
    final FakeAppViewModel vm = FakeAppViewModel(
      initialPods: PodsUi(
        connected: true,
        status: '已连接',
        logs: logs,
      ),
      initialDeviceInfo: const DeviceInfo(
        manufacturer: 'Xiaomi',
        model: 'Test Phone',
        androidRelease: '15',
        sdkInt: 35,
        securityPatch: '2025-01-01',
        display: 'TestDisplay',
      ),
    );
    final List<MethodCall> platformCalls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async {
        platformCalls.add(call);
        return null;
      },
    );
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    await _openDiagnostics(tester, vm);

    final String expectedTail = logs.sublist(20).join('\n');
    expect(find.text(expectedTail), findsOneWidget);
    expect(find.text('line 19'), findsNothing);

    final String expectedReport = 'PodsBridge 诊断报告\n'
        '${vm.deviceInfo.summary}\n'
        '状态：已连接\n\n'
        'FAKE_BLUETOOTH_PROBE\n\n'
        '${logs.join('\n')}';

    final Finder copyButton = find.text('复制完整诊断报告');
    await scrollTo(tester, copyButton);
    await tapAndSettle(tester, copyButton);
    expect(find.text('诊断报告已复制到剪贴板'), findsOneWidget);
    final MethodCall clipboardCall = platformCalls.firstWhere(
      (MethodCall call) => call.method == 'Clipboard.setData',
    );
    final Map<Object?, Object?> args =
        clipboardCall.arguments as Map<Object?, Object?>;
    expect(args['text'], expectedReport);
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);

    final Finder probeButton = find.text('探测蓝牙接口');
    await scrollTo(tester, probeButton);
    await tapAndSettle(tester, probeButton);
    expect(vm.calls, contains('logProbeBluetooth'));
    expect(find.textContaining('FAKE_BLUETOOTH_PROBE'), findsOneWidget);
    expect(find.text('探测结果已写入连接日志'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);

    final Finder bluetoothButton = find.text('打开系统蓝牙设置');
    await scrollTo(tester, bluetoothButton);
    await tapAndSettle(tester, bluetoothButton);
    expect(vm.calls, contains('openBluetoothSettings'));
  });

  testWidgets('empty logs show placeholder', (WidgetTester tester) async {
    final FakeAppViewModel vm = FakeAppViewModel(initialPods: const PodsUi());
    await _openDiagnostics(tester, vm);
    expect(find.text('暂无日志'), findsOneWidget);
  });
}
