import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/core/aap/aap_protocol.dart';
import 'package:podsbridge/core/store/pods_state.dart';
import 'package:podsbridge/ui/shell/dashboard_shell.dart';
import 'package:podsbridge/ui/theme/app_theme.dart';

import 'fake_app_view_model.dart';

const PodsUi _connectedPods = PodsUi(
  connected: true,
  status: '已连接 · Shizuku',
  deviceName: 'AirPods Pro',
  deviceAddress: 'AA:BB:CC:DD:EE:FF',
  battery: <Part, Battery>{
    Part.left: Battery(80, Charge.charging),
    Part.right: Battery(70, Charge.unknown),
    Part.case_: Battery(50, Charge.discharging),
  },
  noise: NoiseMode.anc,
);

Future<void> _pumpAt(
  WidgetTester tester, {
  required Size size,
  required Brightness brightness,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final FakeAppViewModel vm = FakeAppViewModel(initialPods: _connectedPods);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.fromSeed(0xFF2B6EA6, Brightness.light),
      darkTheme: AppTheme.fromSeed(0xFF2B6EA6, Brightness.dark),
      themeMode:
          brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
      home: DashboardShell(viewModel: vm),
    ),
  );
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('phone width uses the floating NavigationBar dock', (
    WidgetTester tester,
  ) async {
    await _pumpAt(
      tester,
      size: const Size(390, 844),
      brightness: Brightness.light,
    );
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.text('AirPods Pro'), findsOneWidget);
    expect(find.byTooltip('个性化与外观'), findsOneWidget);
    expect(find.byIcon(Icons.palette_outlined), findsWidgets);
  });

  testWidgets('wide window switches to the side NavigationRail', (
    WidgetTester tester,
  ) async {
    await _pumpAt(
      tester,
      size: const Size(1200, 800),
      brightness: Brightness.light,
    );
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('自动化'), findsOneWidget);
  });

  testWidgets('dark theme primary stays vivid and readable', (
    WidgetTester tester,
  ) async {
    final ThemeData dark = AppTheme.fromSeed(0xFF8E3B2F, Brightness.dark);
    final HSLColor primary = HSLColor.fromColor(dark.colorScheme.primary);
    expect(primary.lightness, inInclusiveRange(0.5, 0.75));
    expect(
      dark.colorScheme.onPrimary.computeLuminance() !=
          dark.colorScheme.primary.computeLuminance(),
      isTrue,
    );
    await _pumpAt(
      tester,
      size: const Size(390, 844),
      brightness: Brightness.dark,
    );
    expect(find.text('PodsBridge'), findsOneWidget);
  });
}
