import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/core/media/now_playing.dart';
import 'package:podsbridge/ui/screens/now_playing_screen.dart';
import 'package:podsbridge/ui/theme/app_theme.dart';
import 'package:podsbridge/ui/widgets/app_slider.dart';

import 'fake_app_view_model.dart';

// 1x1 transparent PNG.
final Uint8List _tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

void main() {
  testWidgets('now playing uses blurred artwork backdrop and gradient fallback',
      (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(
      listenerConnected: true,
      initialNowPlaying: NowPlaying(
        title: 'Song',
        artist: 'Artist',
        artBytes: _tinyPng,
        playing: false,
        positionMs: 0,
        updatedAt: 0,
        durationMs: 1000,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: NowPlayingScreen(viewModel: vm, onClose: () {}),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ImageFiltered), findsOneWidget);
    expect(find.byType(Image), findsAtLeastNWidgets(2));
    expect(tester.takeException(), isNull);

    vm.setNowPlaying(
      NowPlaying(title: 'Song', artist: 'Artist', durationMs: 1000),
    );
    await tester.pumpAndSettle();
    // Without artwork the gradient fallback is used without an extra blur.
    expect(find.byType(ImageFiltered), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('now playing volume slider controls music volume', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(
      listenerConnected: true,
      musicVolume: 7,
      musicVolumeMax: 15,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: NowPlayingScreen(viewModel: vm, onClose: () {}),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AppSlider), findsOneWidget);
    expect(vm.calls, contains('refreshMusicVolume'));
    expect(find.byIcon(Icons.volume_down_rounded), findsOneWidget);

    await tester.drag(find.byType(Slider), const Offset(80, 0));
    await tester.pumpAndSettle();
    final List<String> volumeCalls = vm.callsStartingWith('setMusicVolume:');
    expect(volumeCalls, isNotEmpty);
    expect(vm.musicVolume, isNot(7));
    expect(vm.musicVolume, inInclusiveRange(0, 15));
    expect(tester.takeException(), isNull);
  });

  testWidgets('volume slider is disabled on fixed-volume devices', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(
      listenerConnected: true,
      musicVolume: 5,
      musicVolumeMax: 15,
      musicVolumeFixed: true,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: NowPlayingScreen(viewModel: vm, onClose: () {}),
      ),
    );
    await tester.pumpAndSettle();
    final AppSlider slider = tester.widget<AppSlider>(find.byType(AppSlider));
    expect(slider.enabled, isFalse);
    final Slider materialSlider = tester.widget<Slider>(find.byType(Slider));
    expect(materialSlider.onChanged, isNull);
    expect(find.byIcon(Icons.volume_off_rounded), findsOneWidget);
    await tester.drag(find.byType(Slider), const Offset(60, 0));
    await tester.pumpAndSettle();
    expect(vm.callsStartingWith('setMusicVolume:'), isEmpty);
  });
}
