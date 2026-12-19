import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/core/audio/effects.dart';
import 'package:podsbridge/core/store/pods_state.dart';
import 'package:podsbridge/ui/widgets/app_slider.dart';
import 'package:podsbridge/ui/widgets/labeled_slider.dart';
import 'package:podsbridge/ui/widgets/mode_chip.dart';
import 'package:podsbridge/ui/widgets/toggle_row.dart';

import 'fake_app_view_model.dart';
import 'test_harness.dart';

const FxUi _fx = FxUi(
  probed: true,
  enabled: true,
  freqsHz: <int>[60, 230, 910, 3600, 14000],
  minMb: -1500,
  maxMb: 1500,
  bands: <int>[-1500, -100, 0, 50, 1500],
  bass: 500,
  virt: 250,
  sessions: 2,
  globalAttached: true,
  preset: '流行',
);

Future<void> _openEffects(
  WidgetTester tester,
  FakeAppViewModel vm,
) async {
  await pumpDashboardApp(tester, viewModel: vm);
  await tapAndSettle(tester, find.text('音效'));
}

void main() {
  testWidgets('effects tab shows formatted bands, presets and spatial status', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(
      initialPods: const PodsUi(connected: true, status: '已连接'),
      initialFx: _fx,
      spatializerInfo: '可用：true　已开启：true　沉浸级别：3　头部追踪器：true',
    );
    await _openEffects(tester, vm);

    expect(
      find.text('已挂载的播放器音频会话：2　全局会话：可用'),
      findsOneWidget,
    );
    expect(find.text('60 Hz：-15.0 dB'), findsOneWidget);
    expect(find.text('230 Hz：-1.0 dB'), findsOneWidget);
    expect(find.text('910 Hz：+0.0 dB'), findsOneWidget);
    expect(find.text('3.6 kHz：+0.5 dB'), findsOneWidget);
    expect(find.text('14.0 kHz：+15.0 dB'), findsOneWidget);
    expect(find.text('低音增强：50%'), findsOneWidget);
    expect(find.text('虚拟环绕：25%'), findsOneWidget);

    expect(find.byType(ModeChip), findsNWidgets(14));
    expect(
      tester.widget<ModeChip>(find.widgetWithText(ModeChip, '流行')).selected,
      isTrue,
    );

    expect(
      find.text('可用：true　已开启：true　沉浸级别：3　头部追踪器：true'),
      findsOneWidget,
    );
    final Finder soundSettings = find.text('打开系统声音设置');
    await scrollTo(tester, soundSettings);
    await tapAndSettle(tester, soundSettings);
    expect(vm.calls, contains('openSoundSettings'));

    vm.setFx(_fx.copyWith(globalAttached: false));
    await settle(tester);
    expect(
      find.text('已挂载的播放器音频会话：2　全局会话：被系统拒绝'),
      findsOneWidget,
    );
    vm.setFx(_fx.copyWith(globalAttached: null));
    await settle(tester);
    expect(
      find.text('已挂载的播放器音频会话：2　全局会话：未尝试'),
      findsOneWidget,
    );
  });

  testWidgets('enable toggle, presets and sliders report realtime commits', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(
      initialPods: const PodsUi(connected: true, status: '已连接'),
      initialFx: _fx,
    );
    await _openEffects(tester, vm);

    final Finder enableRow = find.widgetWithText(ToggleRow, '启用');
    await scrollTo(tester, enableRow);
    await tapAndSettle(tester, enableRow);
    expect(vm.calls, contains('setFxEnabled:false'));

    final Finder nightChip = find.widgetWithText(ModeChip, '夜间');
    await scrollTo(tester, nightChip);
    await tapAndSettle(tester, nightChip);
    expect(vm.calls, contains('setFxPreset:夜间'));

    final Finder firstBand = find.byType(AppSlider).at(0);
    await scrollTo(tester, firstBand);
    await tester.drag(firstBand, const Offset(80, 0));
    await settle(tester);
    expect(vm.callsStartingWith('setFxBand:0:'), isNotEmpty);

    final Finder bassSlider = find.byType(AppSlider).at(5);
    await scrollTo(tester, bassSlider);
    await tester.drag(bassSlider, const Offset(80, 0));
    await settle(tester);
    expect(vm.callsStartingWith('setFxBass:'), isNotEmpty);

    final Finder virtSlider = find.byType(AppSlider).at(6);
    await scrollTo(tester, virtSlider);
    await tester.drag(virtSlider, const Offset(80, 0));
    await settle(tester);
    expect(vm.callsStartingWith('setFxVirt:'), isNotEmpty);
  });

  testWidgets('earbud EQ switch is ungated while sliders require connection', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(
      initialPods: const PodsUi(connected: true, status: '已连接'),
    );
    await _openEffects(tester, vm);

    final Finder eqRow = find.widgetWithText(ToggleRow, '启用（写入耳机，对所有播放器生效）');
    await scrollTo(tester, eqRow);
    await tapAndSettle(tester, eqRow);
    expect(vm.calls, contains('setEq:true:50:50:50'));

    final Finder lowSlider = find.descendant(
      of: find.byWidgetPredicate(
        (Widget w) => w is LabeledSlider && w.label == '低频',
      ),
      matching: find.byType(Slider),
    );
    await scrollTo(tester, lowSlider);
    await tester.drag(lowSlider, const Offset(80, 0));
    await settle(tester);
    final List<String> eqCalls = vm.callsStartingWith('setEq:');
    expect(eqCalls.length, greaterThanOrEqualTo(2));
    final List<String> parts = eqCalls.last.split(':');
    expect(parts[1], 'true');
    expect(parts[2], isNot('50'));
    expect(parts[3], '50');
    expect(parts[4], '50');

    final FakeAppViewModel offlineVm = FakeAppViewModel(
      initialPods: const PodsUi(connected: false),
    );
    await _openEffects(tester, offlineVm);
    expect(
      tester
          .widget<LabeledSlider>(
            find.byWidgetPredicate(
              (Widget w) => w is LabeledSlider && w.label == '低频',
            ),
          )
          .enabled,
      isFalse,
    );
    expect(
      tester
          .widget<ToggleRow>(
            find.widgetWithText(ToggleRow, '启用（写入耳机，对所有播放器生效）'),
          )
          .enabled,
      isTrue,
    );
  });
}
