import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/ui/shell/dashboard_shell.dart';
import 'package:podsbridge/ui/theme/app_theme.dart';

import 'fake_app_view_model.dart';

/// Pumps the dashboard shell wrapped in a themed [MaterialApp] mirroring the
/// real host wiring (`AppTheme.fromSeed(vm.seedArgb, brightness)`).
Future<void> pumpDashboardApp(
  WidgetTester tester, {
  required FakeAppViewModel viewModel,
  Brightness brightness = Brightness.light,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      title: 'PodsBridge',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.fromSeed(viewModel.seedArgb, Brightness.light),
      darkTheme: AppTheme.fromSeed(viewModel.seedArgb, Brightness.dark),
      themeMode:
          brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
      home: DashboardShell(viewModel: viewModel),
    ),
  );
  await settle(tester);
}

/// Pumps until animations settle and asserts that no framework exception
/// (including RenderFlex overflow) was reported.
Future<void> settle(WidgetTester tester) async {
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

/// Scrolls [finder] into view and settles.
Future<void> scrollTo(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await settle(tester);
}

/// Taps [finder] and settles.
Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await settle(tester);
}
