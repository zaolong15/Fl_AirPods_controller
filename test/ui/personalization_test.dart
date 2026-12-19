import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/core/aap/aap_protocol.dart';
import 'package:podsbridge/core/media/now_playing.dart';
import 'package:podsbridge/core/store/pods_state.dart';
import 'package:podsbridge/ui/glass/liquid_glass.dart';
import 'package:podsbridge/ui/screens/personalization_screen.dart';
import 'package:podsbridge/ui/shell/dashboard_shell.dart';
import 'package:podsbridge/ui/theme/app_theme.dart';
import 'package:podsbridge/ui/widgets/labeled_slider.dart';
import 'package:podsbridge/ui/widgets/toggle_row.dart';
import 'package:podsbridge/app/podsbridge_app.dart';

import 'fake_app_view_model.dart';
import 'test_harness.dart';

const PodsUi _connected = PodsUi(
  connected: true,
  status: '已连接 · 反射',
  deviceName: 'AirPods Pro',
  deviceAddress: 'AA:BB:CC:DD:EE:FF',
  noise: NoiseMode.anc,
);

Future<void> _openSettings(
  WidgetTester tester,
  FakeAppViewModel vm,
) async {
  await pumpDashboardApp(tester, viewModel: vm);
  await tester.tap(find.byTooltip('个性化与外观'));
  await tester.pumpAndSettle();
  expect(find.text('个性化与外观'), findsWidgets);
}

void main() {
  testWidgets('personalization screen opens from dashboard and edits accent', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(initialPods: _connected);
    await _openSettings(tester, vm);
    expect(find.text('强调色'), findsOneWidget);
    expect(find.text('应用图标'), findsOneWidget);
    expect(find.text('外观与动效'), findsOneWidget);
    expect(find.text('液态玻璃'), findsWidgets);

    await tester.tap(find.byTooltip('暖橙'));
    await tester.pumpAndSettle();
    expect(vm.calls, contains('setAccentArgb:${0xFFC56A2C}'));
    expect(find.textContaining('手动强调色 #C56A2C'), findsOneWidget);

    await tester.tap(find.byTooltip('跟随封面'));
    await tester.pumpAndSettle();
    expect(vm.calls, contains('setAccentArgb:follow'));
    expect(vm.accentArgb, isNull);

    final Finder hexField = find.byType(TextField);
    await tester.ensureVisible(hexField);
    await tester.enterText(hexField, '#112233');
    final Finder applyButton = find.widgetWithText(FilledButton, '应用');
    await tester.ensureVisible(applyButton);
    await tester.pumpAndSettle();
    await tester.tap(applyButton);
    await tester.pumpAndSettle();
    expect(vm.calls, contains('setAccentArgb:${0xFF112233}'));
    expect(vm.accentArgb, 0xFF112233);

    await tester.enterText(hexField, 'not-a-color');
    await tester.ensureVisible(applyButton);
    await tester.pumpAndSettle();
    await tester.tap(applyButton);
    await tester.pumpAndSettle();
    expect(find.text('请输入 6 位十六进制颜色，例如 #2B6EA6'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dashboard exposes visible personalization entries', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(initialPods: _connected);
    await pumpDashboardApp(tester, viewModel: vm);
    expect(find.byTooltip('个性化与外观'), findsOneWidget);
    expect(find.text('强调色 · 应用图标 · 主题 · 液态玻璃'), findsOneWidget);

    await tester.tap(find.text('个性化与外观'));
    await tester.pumpAndSettle();
    expect(find.byType(PersonalizationScreen), findsOneWidget);
    expect(find.text('强调色'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reset restores glass settings and reports icon failure', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(
      initialPods: _connected,
      accentArgb: 0xFFC56A2C,
      themeMode: ThemeMode.dark,
      reduceMotion: true,
      glassRefractionPercent: 40,
      liveGlassBackdrop: false,
      appIconVariant: 'glass',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: PersonalizationScreen(viewModel: vm),
      ),
    );
    await tester.pumpAndSettle();
    final Finder reset = find.text('恢复默认个性化');
    await scrollTo(tester, reset);
    await tapAndSettle(tester, reset);
    expect(
        vm.calls,
        containsAll(<String>[
          'setAccentArgb:follow',
          'setThemeMode:system',
          'setReduceMotion:false',
          'setGlassRefractionPercent:100',
          'setLiveGlassBackdrop:true',
          'setAppIconVariant:default',
        ]));
    expect(vm.accentArgb, isNull);
    expect(vm.themeMode, ThemeMode.system);
    expect(vm.reduceMotion, isFalse);
    expect(vm.glassRefractionPercent, 100);
    expect(vm.liveGlassBackdrop, isTrue);
    expect(vm.appIconVariant, 'default');

    vm.resetCalls();
    vm.appIconVariant = 'glass';
    vm.appIconResult = false;
    vm.glassRefractionPercent = 30;
    await tester.pumpAndSettle();
    await scrollTo(tester, reset);
    await tapAndSettle(tester, reset);
    expect(vm.glassRefractionPercent, 100);
    expect(vm.liveGlassBackdrop, isTrue);
    expect(vm.appIconVariant, 'glass');
    expect(find.textContaining('切换应用图标失败'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('personalization screen switches launcher icon variants', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(initialPods: _connected);
    await _openSettings(tester, vm);
    await scrollTo(tester, find.byTooltip('液态玻璃'));
    await tapAndSettle(tester, find.byTooltip('液态玻璃'));
    expect(vm.calls, contains('setAppIconVariant:glass'));
    expect(vm.appIconVariant, 'glass');
    expect(find.textContaining('已切换应用图标'), findsOneWidget);

    vm.appIconResult = false;
    await scrollTo(tester, find.text('降噪波形'));
    await tapAndSettle(tester, find.text('降噪波形'));
    expect(vm.calls, contains('setAppIconVariant:wave'));
    expect(vm.appIconVariant, 'glass');
    expect(find.textContaining('切换应用图标失败'), findsOneWidget);
  });

  testWidgets('personalization edits theme mode, motion and glass settings', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(initialPods: _connected);
    await _openSettings(tester, vm);

    await scrollTo(tester, find.text('深色'));
    await tapAndSettle(tester, find.text('深色'));
    expect(vm.calls, contains('setThemeMode:dark'));
    expect(vm.themeMode, ThemeMode.dark);

    final Finder motion = find.widgetWithText(ToggleRow, '减少动画');
    await scrollTo(tester, motion);
    await tapAndSettle(tester, motion);
    expect(vm.calls, contains('setReduceMotion:true'));
    expect(vm.reduceMotion, isTrue);

    final Finder live = find.widgetWithText(ToggleRow, '实时背景折射');
    await scrollTo(tester, live);
    await tapAndSettle(tester, live);
    expect(vm.calls, contains('setLiveGlassBackdrop:false'));
    expect(vm.liveGlassBackdrop, isFalse);

    final Finder slider = find.descendant(
      of: find.byWidgetPredicate(
        (Widget w) => w is LabeledSlider && w.label == '折射强度',
      ),
      matching: find.byType(Slider),
    );
    await scrollTo(tester, slider);
    await tester.drag(slider, const Offset(100, 0));
    await tester.pumpAndSettle();
    expect(vm.callsStartingWith('setGlassRefractionPercent:'), isNotEmpty);
    expect(vm.glassRefractionPercent, isNot(100));
  });

  testWidgets(
      'PodsBridgeApp applies accent, theme mode, motion and glass config', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(
      initialPods: _connected,
      seedArgb: 0xFF2B6EA6,
    );
    await tester.pumpWidget(PodsBridgeApp(viewModel: vm));
    await tester.pumpAndSettle();

    MaterialApp app() => tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app().themeMode, ThemeMode.system);

    // Follow artwork by default: media seed drives the effective seed.
    vm.setNowPlaying(
      NowPlaying(title: 'Song', artist: 'Artist', seedArgb: 0xFF8E3B2F),
    );
    await tester.pumpAndSettle();
    expect(vm.effectiveSeedArgb, 0xFF8E3B2F);
    expect(
      app().theme!.colorScheme.primary,
      AppTheme.lightFromSeed(0xFF8E3B2F).colorScheme.primary,
    );

    // Manual accent overrides the artwork seed.
    await vm.setAccentArgb(0xFFC56A2C);
    await tester.pumpAndSettle();
    expect(
      app().theme!.colorScheme.primary,
      AppTheme.lightFromSeed(0xFFC56A2C).colorScheme.primary,
    );
    vm.setNowPlaying(
      NowPlaying(title: 'Song', artist: 'Artist', seedArgb: 0xFF123456),
    );
    await tester.pumpAndSettle();
    expect(vm.effectiveSeedArgb, 0xFFC56A2C);
    expect(
      app().theme!.colorScheme.primary,
      AppTheme.lightFromSeed(0xFFC56A2C).colorScheme.primary,
    );

    // Back to artwork seed.
    await vm.setAccentArgb(null);
    await tester.pumpAndSettle();
    expect(vm.effectiveSeedArgb, 0xFF123456);

    await vm.setThemeMode(ThemeMode.dark);
    await tester.pumpAndSettle();
    expect(app().themeMode, ThemeMode.dark);
    expect(app().darkTheme!.brightness, Brightness.dark);

    await vm.setReduceMotion(true);
    await tester.pumpAndSettle();
    expect(app().themeAnimationDuration, Duration.zero);
    final BuildContext dashContext = tester.element(
      find.byType(DashboardShell),
    );
    expect(MediaQuery.of(dashContext).disableAnimations, isTrue);

    await vm.setGlassRefractionPercent(60);
    await vm.setLiveGlassBackdrop(false);
    await tester.pumpAndSettle();
    final LiquidGlassConfig config = tester.widget<LiquidGlassConfig>(
      find.byType(LiquidGlassConfig),
    );
    expect(config.refractionScale, closeTo(0.6, 1e-9));
    expect(config.liveBackdrop, isFalse);
    expect(tester.takeException(), isNull);
  });
}
