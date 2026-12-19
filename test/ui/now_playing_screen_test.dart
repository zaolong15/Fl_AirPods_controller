import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/core/media/now_playing.dart';
import 'package:podsbridge/ui/screens/now_playing_screen.dart';
import 'package:podsbridge/ui/theme/app_theme.dart';
import 'package:podsbridge/ui/widgets/artwork_box.dart';
import 'package:podsbridge/ui/widgets/progress_ring.dart';

import 'fake_app_view_model.dart';
import 'test_harness.dart';

Future<void> _pumpPlayer(
  WidgetTester tester,
  FakeAppViewModel vm, {
  VoidCallback? onClose,
  bool settleAfterPump = true,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      title: 'PodsBridge',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.fromSeed(vm.seedArgb, Brightness.light),
      home: NowPlayingScreen(
        viewModel: vm,
        onClose: onClose ?? () {},
      ),
    ),
  );
  if (settleAfterPump) {
    await settle(tester);
  } else {
    await tester.pump();
    expect(tester.takeException(), isNull);
  }
}

IconButton _iconButton(WidgetTester tester, IconData icon) {
  final Finder finder = find.ancestor(
    of: find.byIcon(icon),
    matching: find.byWidgetPredicate((Widget w) => w is IconButton),
  );
  return tester.widget<IconButton>(finder);
}

void main() {
  testWidgets('empty state uses legacy fallbacks and disables controls', (
    WidgetTester tester,
  ) async {
    int closeCount = 0;
    final FakeAppViewModel vm = FakeAppViewModel(
      listenerConnected: false,
      initialNowPlaying: NowPlaying(),
    );
    await _pumpPlayer(
      tester,
      vm,
      onClose: () {
        closeCount += 1;
      },
    );

    expect(find.text('未在播放'), findsOneWidget);
    expect(find.text('点封面去授予通知使用权'), findsOneWidget);
    final Iterable<Text> texts = tester.widgetList<Text>(find.byType(Text));
    expect(
      texts.any(
        (Text text) => RegExp(r'^\d{2}:\d{2}$').hasMatch(text.data ?? ''),
      ),
      isTrue,
    );

    expect(_iconButton(tester, Icons.skip_previous_rounded).onPressed, isNull);
    expect(_iconButton(tester, Icons.skip_next_rounded).onPressed, isNull);
    expect(_iconButton(tester, Icons.play_arrow_rounded).onPressed, isNull);
    expect(
      tester.widget<ProgressRing>(find.byType(ProgressRing)).progress,
      0.0,
    );

    final ArtworkBox artwork = tester.widget<ArtworkBox>(
      find.byType(ArtworkBox),
    );
    expect(artwork.onTap, isNotNull);
    await tapAndSettle(tester, find.byType(ArtworkBox));
    expect(vm.calls, contains('openNotificationListenerSettings'));

    await tapAndSettle(tester, find.byIcon(Icons.close_rounded));
    expect(closeCount, 1);
  });

  testWidgets('media metadata, progress and transport controls update', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(
      listenerConnected: true,
      initialNowPlaying: NowPlaying(
        title: '歌曲',
        artist: '',
        playing: false,
        positionMs: 1000,
        updatedAt: 0,
        durationMs: 4000,
      ),
    );
    await _pumpPlayer(tester, vm);

    expect(find.text('歌曲'), findsOneWidget);
    expect(find.text('当前没有媒体'), findsOneWidget);
    expect(
      tester.widget<ArtworkBox>(find.byType(ArtworkBox)).onTap,
      isNull,
    );
    expect(
      tester.widget<ProgressRing>(find.byType(ProgressRing)).progress,
      closeTo(0.25, 1e-9),
    );

    expect(
      _iconButton(tester, Icons.skip_previous_rounded).onPressed,
      isNotNull,
    );
    expect(_iconButton(tester, Icons.skip_next_rounded).onPressed, isNotNull);
    expect(_iconButton(tester, Icons.play_arrow_rounded).onPressed, isNotNull);

    await tapAndSettle(tester, find.byIcon(Icons.play_arrow_rounded));
    expect(vm.calls, contains('mediaToggle'));
    await tapAndSettle(tester, find.byIcon(Icons.skip_next_rounded));
    expect(vm.calls, contains('mediaNext'));
    await tapAndSettle(tester, find.byIcon(Icons.skip_previous_rounded));
    expect(vm.calls, contains('mediaPrev'));

    vm.setNowPlaying(
      NowPlaying(
        title: 'Song',
        artist: 'Artist',
        playing: false,
        positionMs: 2000,
        updatedAt: 0,
        durationMs: 4000,
      ),
      listenerConnected: true,
    );
    await settle(tester);
    expect(find.text('Song'), findsOneWidget);
    expect(find.text('Artist'), findsOneWidget);
    expect(
      tester.widget<ProgressRing>(find.byType(ProgressRing)).progress,
      closeTo(0.5, 1e-9),
    );
  });

  testWidgets('playing state runs a ticker that stops when paused', (
    WidgetTester tester,
  ) async {
    final FakeAppViewModel vm = FakeAppViewModel(
      listenerConnected: true,
      initialNowPlaying: NowPlaying(
        title: 'Song',
        artist: 'Artist',
        playing: true,
        positionMs: 0,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
        durationMs: 10000,
      ),
    );
    await _pumpPlayer(tester, vm, settleAfterPump: false);

    expect(find.text('Song'), findsOneWidget);
    expect(_iconButton(tester, Icons.pause_rounded).onPressed, isNotNull);
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);

    vm.setNowPlaying(
      NowPlaying(
        title: 'Song',
        artist: 'Artist',
        playing: false,
        positionMs: 600,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
        durationMs: 10000,
      ),
      listenerConnected: true,
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(_iconButton(tester, Icons.play_arrow_rounded).onPressed, isNotNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
