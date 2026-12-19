import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/core/media/now_playing.dart';

void main() {
  group('NowPlaying', () {
    test('hasMedia requires title or artwork', () {
      expect(NowPlaying().hasMedia, isFalse);
      expect(NowPlaying(artist: 'Only Artist').hasMedia, isFalse);
      expect(NowPlaying(title: 'Song').hasMedia, isTrue);
      expect(
        NowPlaying(artBytes: Uint8List.fromList(<int>[1])).hasMedia,
        isTrue,
      );
    });

    test('paused position is fixed and clamped', () {
      final NowPlaying np = NowPlaying(
        positionMs: 1234,
        updatedAt: 100,
        durationMs: 5000,
        playing: false,
      );
      expect(np.positionAt(999999), 1234);
      expect(
        NowPlaying(positionMs: 9000, durationMs: 5000).positionAt(0),
        5000,
      );
      expect(NowPlaying(positionMs: -5).positionAt(0), 0);
    });

    test('playing position interpolates with speed and clamps', () {
      final NowPlaying np = NowPlaying(
        positionMs: 1000,
        updatedAt: 10000,
        speed: 1.5,
        durationMs: 100000,
        playing: true,
      );
      expect(np.positionAt(8000), 1000); // now < updatedAt -> elapsed 0
      expect(np.positionAt(12000), 4000);
      expect(np.positionAt(1000000), 100000);
      expect(NowPlaying(playing: true, positionMs: 0).positionAt(5), 5);
    });

    test('uses Float32 precision for large elapsed values', () {
      // 2^24 + 1 is not representable in Float32 (rounds to 2^24).
      final NowPlaying np = NowPlaying(
        playing: true,
        positionMs: 0,
        updatedAt: 0,
        speed: 1.0,
        durationMs: 0,
      );
      expect(np.positionAt(16777217), 16777216);
    });
  });

  group('MediaStore', () {
    test('update, clear and listener notifications', () {
      final MediaStore store = MediaStore();
      int notified = 0;
      void listener() => notified++;
      store.addListener(listener);
      store.update((NowPlaying n) => n.copyWith(title: 'Hello', playing: true));
      expect(store.state.title, 'Hello');
      expect(store.state.playing, isTrue);
      expect(notified, 1);
      store.clear();
      expect(store.state.title, '');
      expect(store.state.hasMedia, isFalse);
      expect(notified, 2);
      store.setListenerConnected(true);
      expect(store.listenerConnected, isTrue);
      expect(notified, 3);
      store.setListenerConnected(true);
      expect(notified, 3);
      store.removeListener(listener);
    });
  });
}
