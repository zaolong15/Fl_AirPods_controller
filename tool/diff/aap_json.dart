import 'dart:typed_data';

import 'package:podsbridge/core/aap/proto_reader.dart';
import 'package:podsbridge/core/storage/key_value_store.dart';

import 'registry.dart';

/// Shared JSON <-> Dart conversions for golden-case adapters.
Uint8List bytesFromJson(Object? raw) {
  if (raw is! List<dynamic>) {
    throw const FormatException('bytes must be a list');
  }
  final Uint8List out = Uint8List(raw.length);
  for (int i = 0; i < raw.length; i++) {
    final Object? item = raw[i];
    if (item is! int) {
      throw FormatException('bytes[$i] must be an int');
    }
    out[i] = item & 0xFF;
  }
  return out;
}

JsonMap fieldToJson(ProtoField field) {
  final Map<String, Object?> value = switch (field.value) {
    ProtoVarint(value: final int v) => <String, Object?>{
        'type': 'varint',
        'value': v.toString(),
      },
    ProtoFixed32(value: final int v) => <String, Object?>{
        'type': 'fixed32',
        'value': v,
      },
    ProtoFixed64(value: final int v) => <String, Object?>{
        'type': 'fixed64',
        'value': v.toString(),
      },
    ProtoBytes(value: final Uint8List v) => <String, Object?>{
        'type': 'bytes',
        'value': v.toList(),
      },
  };
  return <String, Object?>{'number': field.number, 'value': value};
}

int _jsonInt64(Object? raw) {
  if (raw is int) {
    return raw;
  }
  if (raw is String) {
    final BigInt? parsed = BigInt.tryParse(raw);
    if (parsed != null) {
      return parsed.toInt();
    }
  }
  throw FormatException('invalid 64-bit integer: $raw');
}

int _jsonInt32(Object? raw) {
  if (raw is int) {
    // Gson's asInt on an out-of-range JSON number narrows a long to Int32.
    return raw.toSigned(32);
  }
  if (raw is String) {
    final int? parsed = int.tryParse(raw);
    if (parsed != null) {
      return parsed.toSigned(32);
    }
  }
  throw FormatException('invalid 32-bit integer: $raw');
}

ProtoField fieldFromJson(Object? raw) {
  if (raw is! Map<String, dynamic>) {
    throw const FormatException('field must be an object');
  }
  final Object? numberRaw = raw['number'];
  if (numberRaw is! int) {
    throw const FormatException('field.number must be an int');
  }
  final Object? valueRaw = raw['value'];
  if (valueRaw is! Map<String, dynamic>) {
    throw const FormatException('field.value must be an object');
  }
  final Object? type = valueRaw['type'];
  final Object? payload = valueRaw['value'];
  final ProtoValue value = switch (type) {
    'varint' => ProtoVarint(_jsonInt64(payload)),
    'fixed32' => ProtoFixed32(_jsonInt32(payload)),
    'fixed64' => ProtoFixed64(_jsonInt64(payload)),
    'bytes' => ProtoBytes(bytesFromJson(payload)),
    _ => throw FormatException('unknown field value type: $type'),
  };
  return ProtoField(number: numberRaw, value: value);
}

List<ProtoField> fieldsFromJson(Object? raw) {
  if (raw is! List<dynamic>) {
    throw const FormatException('fields must be a list');
  }
  return <ProtoField>[for (final Object? item in raw) fieldFromJson(item)];
}

/// IEEE-754 big-endian hex bit pattern of [d], matching Kotlin
/// `Double.doubleToRawLongBits(d)` formatted as `%016x`.
String bitsHex(double d) {
  final ByteData data = ByteData(8)..setFloat64(0, d, Endian.big);
  final BigInt bits = BigInt.from(
    data.getInt64(0, Endian.big),
  ).toUnsigned(64);
  return bits.toRadixString(16).padLeft(16, '0');
}

InMemoryKeyValueStore storeFromPrefs(JsonMap prefs) {
  final InMemoryKeyValueStore store = InMemoryKeyValueStore();
  for (final MapEntry<String, Object?> entry in prefs.entries) {
    final Object? value = entry.value;
    if (value is bool) {
      store.putBool(entry.key, value);
    } else if (value is int) {
      store.putInt(entry.key, value);
    } else if (value is String) {
      store.putString(entry.key, value);
    }
  }
  return store;
}

JsonMap prefsSnapshot(InMemoryKeyValueStore store) =>
    Map<String, Object?>.from(store.snapshot());
