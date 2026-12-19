import 'dart:typed_data';

import '../format/java_format.dart';

/// Current "now playing" media snapshot.
///
/// Pure-Dart counterpart of legacy `NowPlaying` (`media/MediaStore.kt`):
/// `artBytes` holds the downscaled cover image bytes (native side) and
/// `seedArgb` the palette seed color extracted from the cover (null when no
/// cover or extraction failed).
class NowPlaying {
  NowPlaying({
    this.title = '',
    this.artist = '',
    this.artBytes,
    this.playing = false,
    this.positionMs = 0,
    this.updatedAt = 0,
    double speed = 1.0,
    this.durationMs = 0,
    this.seedArgb,
    this.source = '',
  }) : speed = JavaFormat.toFloat32(speed);

  static const int _maxInt64 = 0x7FFFFFFFFFFFFFFF;

  final String title;
  final String artist;
  final Uint8List? artBytes;
  final bool playing;
  final int positionMs;
  final int updatedAt;
  final double speed;
  final int durationMs;
  final int? seedArgb;
  final String source;

  bool get hasMedia => title.isNotEmpty || artBytes != null;

  /// Playing: `positionMs + (elapsed * speed)` using Float32 arithmetic like
  /// Kotlin `Long * Float`, truncated towards zero. Paused: fixed position.
  /// Result is clamped to `[0, durationMs > 0 ? durationMs : Long.MAX_VALUE]`.
  int positionAt(int nowMs) {
    int raw;
    if (playing) {
      int elapsed = nowMs - updatedAt;
      if (elapsed < 0) {
        elapsed = 0;
      }
      final double elapsedF = JavaFormat.toFloat32(elapsed.toDouble());
      final double product = JavaFormat.toFloat32(elapsedF * speed);
      final int added = _floatToLong(product);
      raw = positionMs + added;
    } else {
      raw = positionMs;
    }
    final int upper = durationMs > 0 ? durationMs : _maxInt64;
    if (raw < 0) {
      return 0;
    }
    if (raw > upper) {
      return upper;
    }
    return raw;
  }

  /// Kotlin/Java `Float.toLong()`: truncate towards zero, NaN -> 0, overflow
  /// saturates to Long.MIN_VALUE / Long.MAX_VALUE.
  static int _floatToLong(double v) {
    if (v.isNaN) {
      return 0;
    }
    if (v >= 9223372036854775808.0) {
      return _maxInt64;
    }
    if (v <= -9223372036854775808.0) {
      return -_maxInt64 - 1;
    }
    return v.truncate();
  }

  NowPlaying copyWith({
    String? title,
    String? artist,
    Uint8List? artBytes,
    bool clearArt = false,
    bool? playing,
    int? positionMs,
    int? updatedAt,
    double? speed,
    int? durationMs,
    int? seedArgb,
    bool clearSeed = false,
    String? source,
  }) {
    return NowPlaying(
      title: title ?? this.title,
      artist: artist ?? this.artist,
      artBytes: clearArt ? null : (artBytes ?? this.artBytes),
      playing: playing ?? this.playing,
      positionMs: positionMs ?? this.positionMs,
      updatedAt: updatedAt ?? this.updatedAt,
      speed: speed ?? this.speed,
      durationMs: durationMs ?? this.durationMs,
      seedArgb: clearSeed ? null : (seedArgb ?? this.seedArgb),
      source: source ?? this.source,
    );
  }

  @override
  String toString() => 'NowPlaying($title / $artist, playing=$playing, '
      'positionMs=$positionMs, updatedAt=$updatedAt, speed=$speed, '
      'durationMs=$durationMs, seed=$seedArgb, source=$source)';
}

/// In-memory media store mirroring legacy `MediaStore` (`state`,
/// `listenerConnected`, `update`, `clear`) with plain listeners for the UI.
class MediaStore {
  NowPlaying _state = NowPlaying();
  bool _listenerConnected = false;
  final List<void Function()> _listeners = <void Function()>[];

  NowPlaying get state => _state;

  bool get listenerConnected => _listenerConnected;

  void addListener(void Function() listener) {
    _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }

  void _notify() {
    for (final void Function() listener
        in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  void update(NowPlaying Function(NowPlaying current) f) {
    _state = f(_state);
    _notify();
  }

  void clear() {
    _state = NowPlaying();
    _notify();
  }

  void setListenerConnected(bool connected) {
    if (_listenerConnected == connected) {
      return;
    }
    _listenerConnected = connected;
    _notify();
  }
}
