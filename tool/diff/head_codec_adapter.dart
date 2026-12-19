import 'package:podsbridge/core/aap/head_codec.dart';
import 'package:podsbridge/core/aap/proto_reader.dart';
import 'package:podsbridge/core/storage/key_value_store.dart';

import 'aap_json.dart';
import 'registry.dart';

/// Registers Dart adapters for M2 (HeadCodec) golden commands.
void registerHeadCodecAdapters(DiffAdapterRegistry registry) {
  registry.register('head.parseMap', _handleParseMap);
  registry.register('head.encodeMap', _handleEncodeMap);
  registry.register('head.numbers', _handleNumbers);
  registry.register('head.decode', _handleDecode);
  registry.register('head.describe', _handleDescribe);
  registry.register('head.calibrate', _handleCalibrate);
  registry.register('head.loadMap', _handleLoadMap);
}

JsonMap? _fieldMapToJson(FieldMap? map) {
  if (map == null) {
    return null;
  }
  return <String, Object?>{
    'o1': map.o1,
    'o2': map.o2,
    'o3': map.o3,
    'ax': map.ax,
    'ay': map.ay,
  };
}

FieldMap? _fieldMapFromJson(Object? raw) {
  if (raw == null) {
    return null;
  }
  if (raw is! Map<String, dynamic>) {
    throw const FormatException('map must be an object or null');
  }
  final Map<String, dynamic> map = raw;
  int req(String key) {
    final Object? value = map[key];
    if (value is! int) {
      throw FormatException('map.$key must be an int');
    }
    return value;
  }

  return FieldMap(
    o1: req('o1'),
    o2: req('o2'),
    o3: req('o3'),
    ax: req('ax'),
    ay: req('ay'),
  );
}

JsonMap _headSampleToJson(HeadSample sample) => <String, Object?>{
      'o1': sample.o1,
      'o2': sample.o2,
      'o3': sample.o3,
      'ax': sample.ax,
      'ay': sample.ay,
    };

JsonMap _handleParseMap(JsonMap input, JsonMap prefs) {
  final Object? text = input['text'];
  if (text is! String) {
    throw const FormatException('text must be a string');
  }
  return <String, Object?>{'map': _fieldMapToJson(FieldMap.parse(text))};
}

JsonMap _handleEncodeMap(JsonMap input, JsonMap prefs) {
  final FieldMap? map = _fieldMapFromJson(input['map']);
  if (map == null) {
    throw const FormatException('map must not be null');
  }
  return <String, Object?>{'text': map.encode()};
}

JsonMap _handleNumbers(JsonMap input, JsonMap prefs) {
  final List<ProtoField> fields = fieldsFromJson(input['fields']);
  final Map<int, double> numbers = HeadCodec.numbers(fields);
  return <String, Object?>{
    'entries': <Object?>[
      for (final MapEntry<int, double> entry in numbers.entries)
        <String, Object?>{
          'field': entry.key,
          'bits': bitsHex(entry.value),
        },
    ],
  };
}

JsonMap _handleDecode(JsonMap input, JsonMap prefs) {
  final List<ProtoField> fields = fieldsFromJson(input['fields']);
  final InMemoryKeyValueStore store = storeFromPrefs(prefs);
  final HeadCodec codec = HeadCodec(store);
  final HeadSample? sample = input.containsKey('map')
      ? codec.decodeWithMap(fields, _fieldMapFromJson(input['map']))
      : codec.decode(fields);
  return <String, Object?>{
    'sample': sample == null ? null : _headSampleToJson(sample),
  };
}

JsonMap _handleDescribe(JsonMap input, JsonMap prefs) {
  final List<ProtoField> fields = fieldsFromJson(input['fields']);
  return <String, Object?>{'text': HeadCodec.describe(fields)};
}

JsonMap _handleCalibrate(JsonMap input, JsonMap prefs) {
  final List<ProtoField> fields = fieldsFromJson(input['fields']);
  final InMemoryKeyValueStore store = storeFromPrefs(prefs);
  final HeadCodec codec = HeadCodec(store);
  final FieldMap? map = codec.calibrate(fields);
  return <String, Object?>{
    'map': _fieldMapToJson(map),
    'prefs': prefsSnapshot(store),
  };
}

JsonMap _handleLoadMap(JsonMap input, JsonMap prefs) {
  final InMemoryKeyValueStore store = storeFromPrefs(prefs);
  final HeadCodec codec = HeadCodec(store);
  return <String, Object?>{'map': _fieldMapToJson(codec.loadMap())};
}
