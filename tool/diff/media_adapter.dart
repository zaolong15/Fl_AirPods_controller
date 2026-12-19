import 'dart:typed_data';

import 'package:podsbridge/core/media/now_playing.dart';

import 'registry.dart';

void registerMediaAdapters(DiffAdapterRegistry registry) {
  registry.register('media.eval', handleMediaEval);
  registry.register('media.scenario', handleMediaScenario);
}

int _parseSeed(Object? el) {
  if (el is int) {
    return el;
  }
  if (el is num) {
    return el.toInt();
  }
  if (el is String) {
    if (el.startsWith('#')) {
      final BigInt? hex = BigInt.tryParse(el.substring(1), radix: 16);
      if (hex == null) {
        throw FormatException('invalid seed: $el');
      }
      return hex.toSigned(64).toInt();
    }
    final BigInt? dec = BigInt.tryParse(el);
    if (dec == null) {
      throw FormatException('invalid seed: $el');
    }
    return dec.toSigned(64).toInt();
  }
  throw FormatException('invalid seed: $el');
}

NowPlaying _applyFields(NowPlaying base, Map<String, dynamic> fields) {
  NowPlaying np = base;
  if (fields['title'] is String) {
    np = np.copyWith(title: fields['title']! as String);
  }
  if (fields['artist'] is String) {
    np = np.copyWith(artist: fields['artist']! as String);
  }
  if (fields['hasArt'] is bool) {
    final bool hasArt = fields['hasArt']! as bool;
    np = np.copyWith(
      artBytes: hasArt ? Uint8List.fromList(<int>[1]) : null,
      clearArt: !hasArt,
    );
  }
  if (fields['playing'] is bool) {
    np = np.copyWith(playing: fields['playing']! as bool);
  }
  if (fields['positionMs'] is num) {
    np = np.copyWith(positionMs: (fields['positionMs']! as num).toInt());
  }
  if (fields['updatedAt'] is num) {
    np = np.copyWith(updatedAt: (fields['updatedAt']! as num).toInt());
  }
  if (fields['speed'] is num) {
    np = np.copyWith(speed: (fields['speed']! as num).toDouble());
  }
  if (fields['durationMs'] is num) {
    np = np.copyWith(durationMs: (fields['durationMs']! as num).toInt());
  }
  if (fields.containsKey('seed')) {
    final Object? seedEl = fields['seed'];
    if (seedEl == null) {
      np = np.copyWith(clearSeed: true);
    } else {
      np = np.copyWith(seedArgb: _parseSeed(seedEl));
    }
  }
  if (fields['source'] is String) {
    np = np.copyWith(source: fields['source']! as String);
  }
  return np;
}

String _speedBitsHex(double speed) {
  final ByteData data = ByteData(4)..setFloat32(0, speed, Endian.big);
  final int bits = data.getInt32(0, Endian.big) & 0xFFFFFFFF;
  return bits.toRadixString(16).padLeft(8, '0');
}

/// Java `Float.toString`-compatible shortest decimal that round-trips to the
/// same binary32 value, returned as a JSON number matching the legacy fixture.
num _speedJsonNumber(double speed) {
  if (speed == 0.0) {
    return speed.isNegative ? -0.0 : 0.0;
  }
  for (int p = 1; p <= 9; p++) {
    final String candidate = speed.toStringAsExponential(p - 1);
    final double parsed = double.parse(candidate);
    if (_sameFloat32(parsed, speed)) {
      return parsed;
    }
  }
  return speed;
}

bool _sameFloat32(double a, double b) {
  final ByteData da = ByteData(4)..setFloat32(0, a, Endian.big);
  final ByteData db = ByteData(4)..setFloat32(0, b, Endian.big);
  return da.getUint32(0, Endian.big) == db.getUint32(0, Endian.big);
}

Map<String, Object?> _stateToJson(NowPlaying np) => <String, Object?>{
      'title': np.title,
      'artist': np.artist,
      'hasArt': np.artBytes != null,
      'playing': np.playing,
      'positionMs': np.positionMs,
      'updatedAt': np.updatedAt,
      'speed': _speedJsonNumber(np.speed),
      'durationMs': np.durationMs,
      'seed': np.seedArgb,
      'source': np.source,
      'hasMedia': np.hasMedia,
    };

JsonMap handleMediaEval(JsonMap input, JsonMap prefs) {
  final Object? rawNp = input['nowPlaying'];
  final NowPlaying np = _applyFields(
    NowPlaying(),
    rawNp is Map<String, dynamic> ? rawNp : <String, dynamic>{},
  );
  final List<Object?> results = <Object?>[];
  final Object? rawQueries = input['queries'];
  if (rawQueries is List<dynamic>) {
    for (final Object? rawQuery in rawQueries) {
      final Map<String, dynamic> q = rawQuery! as Map<String, dynamic>;
      final String op = q['op']! as String;
      switch (op) {
        case 'positionAt':
          results.add(np.positionAt((q['now']! as num).toInt()));
        case 'hasMedia':
          results.add(np.hasMedia);
        default:
          throw ArgumentError('unknown media query: $op');
      }
    }
  }
  return <String, Object?>{
    'hasMedia': np.hasMedia,
    'results': results,
    'speedBits': _speedBitsHex(np.speed),
  };
}

JsonMap handleMediaScenario(JsonMap input, JsonMap prefs) {
  final MediaStore store = MediaStore();
  final List<Object?> results = <Object?>[];
  final Object? rawSteps = input['steps'];
  if (rawSteps is List<dynamic>) {
    for (final Object? rawStep in rawSteps) {
      final Map<String, dynamic> step = rawStep! as Map<String, dynamic>;
      final String op = step['op']! as String;
      switch (op) {
        case 'update':
          final Map<String, dynamic> fields =
              step['fields']! as Map<String, dynamic>;
          store.update((NowPlaying it) => _applyFields(it, fields));
        case 'clear':
          store.clear();
        case 'positionAt':
          results.add(store.state.positionAt((step['now']! as num).toInt()));
        case 'hasMedia':
          results.add(store.state.hasMedia);
        default:
          throw ArgumentError('unknown media step: $op');
      }
    }
  }
  final NowPlaying state = store.state;
  return <String, Object?>{
    'results': results,
    'state': _stateToJson(state),
    'speedBits': _speedBitsHex(state.speed),
  };
}
