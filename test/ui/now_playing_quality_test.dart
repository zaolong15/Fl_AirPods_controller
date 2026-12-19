import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/core/aap/aap_protocol.dart';
import 'package:podsbridge/core/media/audio_quality.dart';
import 'package:podsbridge/core/media/now_playing.dart';
import 'package:podsbridge/core/store/pods_state.dart';
import 'package:podsbridge/ui/screens/now_playing_screen.dart';
import 'package:podsbridge/ui/theme/app_theme.dart';
import 'package:podsbridge/ui/widgets/app_slider.dart';

import 'fake_app_view_model.dart';

const PodsUi _connected = PodsUi(
  connected: true,
  status: '已连接 · 反射',
  deviceName: 'AirPods Pro',
  deviceAddress: 'AA:BB:CC:DD:EE:FF',
  noise: NoiseMode.anc,
);

void main() {
  testWidgets('audio quality card shows measured codec, format and output', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(
      initialPods: _connected,
      listenerConnected: true,
      audioQuality: const AudioQualityInfo(
        ok: true,
        codec: 'AAC',
        sampleRateHz: 44100,
        bitsPerSample: 16,
        channelCount: 2,
        outputType: 'bluetooth_a2dp',
        outputName: 'AirPods Pro',
        source: 'bluetooth_codec',
      ),
      initialNowPlaying: NowPlaying(
        title: 'Song',
        artist: 'Artist',
        playing: false,
        positionMs: 65000,
        updatedAt: 0,
        durationMs: 125000,
        source: 'com.tencent.qqmusic',
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: NowPlayingScreen(viewModel: vm, onClose: () {}),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('音频音质'), findsOneWidget);
    expect(find.text('AAC'), findsOneWidget);
    expect(find.text('44.1 kHz · 16 bit · 立体声'), findsOneWidget);
    expect(
      find.textContaining('输出：AirPods Pro · 蓝牙 A2DP'),
      findsOneWidget,
    );
    expect(find.text('高品质'), findsNWidgets(2));
    expect(find.text('QQ 音乐'), findsOneWidget);
    expect(find.text('01:05'), findsOneWidget);
    expect(find.text('02:05'), findsOneWidget);
    expect(vm.calls, contains('refreshAudioQuality'));

    final int before = vm.callsStartingWith('refreshAudioQuality').length;
    await tester.tap(find.byTooltip('刷新音质信息'));
    await tester.pumpAndSettle();
    expect(vm.callsStartingWith('refreshAudioQuality').length, before + 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unknown quality shows honest unavailable state', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(
      initialPods: const PodsUi(),
      listenerConnected: true,
      initialNowPlaying: NowPlaying(title: 'Song', artist: 'Artist'),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: NowPlayingScreen(viewModel: vm, onClose: () {}),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('音质未检测'), findsNWidgets(2));
    expect(find.text('音质未知'), findsWidgets);
    expect(find.text('--:--'), findsOneWidget);
    expect(find.text('未连接 AirPods'), findsWidgets);
    expect(find.byType(AppSlider), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone layout renders all player sections without overflow', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final FakeAppViewModel vm = FakeAppViewModel(
      initialPods: _connected,
      listenerConnected: true,
      initialNowPlaying: NowPlaying(
        title: '很长的歌曲标题用于检查窄屏省略效果',
        artist: 'Artist',
        playing: true,
        positionMs: 0,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
        durationMs: 10000,
        source: 'com.unknown.player',
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: NowPlayingScreen(viewModel: vm, onClose: () {}),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('音频音质'), findsOneWidget);
    expect(find.text('com.unknown.player'), findsOneWidget);
    expect(find.byType(AppSlider), findsOneWidget);
    expect(tester.takeException(), isNull);

    vm.setNowPlaying(
      NowPlaying(title: 'Song', artist: 'Artist', playing: false),
      listenerConnected: true,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
