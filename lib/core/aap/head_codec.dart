import 'dart:typed_data';

import '../storage/key_value_store.dart';
import 'proto_reader.dart';

/// Decoded head-tracking orientation/acceleration sample (scaled by 1000).
class HeadSample {
  const HeadSample({
    required this.o1,
    required this.o2,
    required this.o3,
    required this.ax,
    required this.ay,
  });

  final int o1;
  final int o2;
  final int o3;
  final int ax;
  final int ay;

  @override
  bool operator ==(Object other) =>
      other is HeadSample &&
      other.o1 == o1 &&
      other.o2 == o2 &&
      other.o3 == o3 &&
      other.ax == ax &&
      other.ay == ay;

  @override
  int get hashCode => Object.hash(o1, o2, o3, ax, ay);

  @override
  String toString() => 'HeadSample($o1,$o2,$o3,$ax,$ay)';
}

/// Persisted field-number mapping for 0x0017 protobuf fields.
class FieldMap {
  const FieldMap({
    required this.o1,
    required this.o2,
    required this.o3,
    required this.ax,
    required this.ay,
  });

  final int o1;
  final int o2;
  final int o3;
  final int ax;
  final int ay;

  String encode() => '$o1,$o2,$o3,$ax,$ay';

  /// Legacy `FieldMap.parse`: split on commas, trim, drop non-Int32 parts; a
  /// map is valid only when exactly five values remain.
  static FieldMap? parse(String s) {
    final List<int> parsed = <int>[];
    for (final String part in s.split(',')) {
      final int? value = _parseInt32(part.trim());
      if (value != null) {
        parsed.add(value);
      }
    }
    if (parsed.length != 5) {
      return null;
    }
    return FieldMap(
      o1: parsed[0],
      o2: parsed[1],
      o3: parsed[2],
      ax: parsed[3],
      ay: parsed[4],
    );
  }

  static int? _parseInt32(String s) {
    if (s.isEmpty || !_int32Pattern.hasMatch(s)) {
      return null;
    }
    final BigInt? value = BigInt.tryParse(s);
    if (value == null || value < _minInt32 || value > _maxInt32) {
      return null;
    }
    return value.toInt();
  }

  static final RegExp _int32Pattern = RegExp(r'^[+-]?[0-9]+$');
  static final BigInt _minInt32 = BigInt.from(-2147483648);
  static final BigInt _maxInt32 = BigInt.from(2147483647);

  @override
  bool operator ==(Object other) =>
      other is FieldMap &&
      other.o1 == o1 &&
      other.o2 == o2 &&
      other.o3 == o3 &&
      other.ax == ax &&
      other.ay == ay;

  @override
  int get hashCode => Object.hash(o1, o2, o3, ax, ay);

  @override
  String toString() => 'FieldMap(${encode()})';
}

/// Maps 0x0017 protobuf fields to [HeadSample].
///
/// Contract mirrors legacy `HeadCodec`
/// (`legacy/app/src/main/java/app/podsbridge/aap/HeadCodec.kt`).
class HeadCodec {
  HeadCodec(this._store);

  static const String storageKey = 'head_map';

  final KeyValueStore _store;

  FieldMap? loadMap() => FieldMap.parse(_store.getString(storageKey, ''));

  void saveMap(FieldMap map) => _store.putString(storageKey, map.encode());

  /// Field number -> numeric value, preserving first-seen order (duplicates:
  /// last value wins, position kept).
  static Map<int, double> numbers(List<ProtoField> fields) {
    final Map<int, double> out = <int, double>{};
    for (final ProtoField field in fields) {
      final double? mapped = switch (field.value) {
        ProtoVarint(:final int value) => value.toDouble(),
        ProtoFixed32(:final int value) => _fixed32AsNumber(value),
        ProtoFixed64(:final int value) => value.toDouble(),
        ProtoBytes() => null,
      };
      if (mapped != null) {
        out[field.number] = mapped;
      }
    }
    return out;
  }

  static double _fixed32AsNumber(int bits) {
    final ByteData data = ByteData(4)..setInt32(0, bits, Endian.little);
    final double asFloat = data.getFloat32(0, Endian.little);
    if (asFloat.isFinite && asFloat.abs() < 1e5) {
      return asFloat;
    }
    return bits.toDouble();
  }

  /// Decodes using the mapper persisted in [KeyValueStore].
  HeadSample? decode(List<ProtoField> fields) =>
      decodeWithMap(fields, loadMap());

  /// Decodes using an explicit [map] (may be null).
  HeadSample? decodeWithMap(List<ProtoField> fields, FieldMap? map) {
    final Map<int, double> n = numbers(fields);
    if (n.length < 3) {
      return null;
    }
    final List<int> keys = n.keys.toList(growable: false);

    double pick3(int mappedField, int index) {
      if (map != null) {
        final double? direct = n[mappedField];
        if (direct != null) {
          return direct;
        }
      }
      return n[keys[index]]!;
    }

    double pickOptional(int mappedField, int index) {
      if (map != null) {
        final double? direct = n[mappedField];
        if (direct != null) {
          return direct;
        }
      }
      if (index < keys.length) {
        return n[keys[index]]!;
      }
      return 0.0;
    }

    final double o1 = pick3(map?.o1 ?? 0, 0);
    final double o2 = pick3(map?.o2 ?? 0, 1);
    final double o3 = pick3(map?.o3 ?? 0, 2);
    final double ax = pickOptional(map?.ax ?? 0, 3);
    final double ay = pickOptional(map?.ay ?? 0, 4);
    return HeadSample(
      o1: _quantize(o1),
      o2: _quantize(o2),
      o3: _quantize(o3),
      ax: _quantize(ax),
      ay: _quantize(ay),
    );
  }

  /// Diagnostic string: `1=1240 2=-318 3=96 …`.
  static String describe(List<ProtoField> fields) {
    final List<String> parts = <String>[];
    for (final ProtoField field in fields) {
      final String value = switch (field.value) {
        ProtoVarint(value: final int v) => v.toString(),
        ProtoFixed32(value: final int v) => v.toString(),
        ProtoFixed64(value: final int v) => v.toString(),
        ProtoBytes(value: final Uint8List v) => '[${v.length}B]',
      };
      parts.add('${field.number}=$value');
    }
    return parts.join(' ');
  }

  /// Persists the current field-number order on first real frame.
  FieldMap? calibrate(List<ProtoField> fields) {
    final List<int> keys = numbers(fields).keys.toList(growable: false);
    if (keys.length < 3) {
      return null;
    }
    final FieldMap map = FieldMap(
      o1: keys[0],
      o2: keys[1],
      o3: keys[2],
      ax: keys.length > 3 ? keys[3] : keys[0],
      ay: keys.length > 4 ? keys[4] : keys[1],
    );
    saveMap(map);
    return map;
  }

  /// Scale by 1000, clamp to ±1e5, round half towards +infinity (Kotlin
  /// `roundToInt`), with NaN -> 0.
  static int _quantize(double v) {
    double clamped = v;
    if (clamped < -1e5) {
      clamped = -1e5;
    }
    if (clamped > 1e5) {
      clamped = 1e5;
    }
    if (clamped.isNaN) {
      return 0;
    }
    return (clamped * 1000.0 + 0.5).floor();
  }
}
