import 'dart:typed_data';

import 'package:podsbridge/core/aap/proto_reader.dart';

import 'registry.dart';

/// Registers Dart adapters for M1 (ProtoReader) golden commands.
void registerProtoAdapters(DiffAdapterRegistry registry) {
  registry.register('proto.readAll', handleProtoReadAll);
}

Map<String, Object?> handleProtoReadAll(JsonMap input, JsonMap prefs) {
  final Uint8List bytes = _bytesFromJson(input['bytes']);
  final Object? rawPos = input['pos'];
  final Object? rawEnd = input['end'];
  final int pos = rawPos is int ? rawPos : 0;
  final int end = rawEnd is int ? rawEnd : bytes.length;
  final List<ProtoField> fields = ProtoReader(
    bytes,
    pos: pos,
    end: end,
  ).readAll();
  return <String, Object?>{
    'fields': <Object?>[
      for (final ProtoField field in fields) _fieldToJson(field),
    ],
  };
}

Uint8List _bytesFromJson(Object? raw) {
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

Map<String, Object?> _fieldToJson(ProtoField field) {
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
