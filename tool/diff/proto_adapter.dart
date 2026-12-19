import 'dart:typed_data';

import 'package:podsbridge/core/aap/proto_reader.dart';

import 'aap_json.dart';
import 'registry.dart';

/// Registers Dart adapters for M1 (ProtoReader) golden commands.
void registerProtoAdapters(DiffAdapterRegistry registry) {
  registry.register('proto.readAll', handleProtoReadAll);
}

JsonMap handleProtoReadAll(JsonMap input, JsonMap prefs) {
  final Uint8List bytes = bytesFromJson(input['bytes']);
  final Object? rawPos = input['pos'];
  final Object? rawEnd = input['end'];
  final int pos = rawPos is int ? rawPos : 0;
  final int end = rawEnd is int ? rawEnd : bytes.length;
  final List<ProtoField> fields =
      ProtoReader(bytes, pos: pos, end: end).readAll();
  return <String, Object?>{
    'fields': <Object?>[
      for (final ProtoField field in fields) fieldToJson(field),
    ],
  };
}
