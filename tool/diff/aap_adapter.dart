import 'dart:typed_data';

import 'package:podsbridge/core/aap/aap_protocol.dart';
import 'package:podsbridge/core/aap/head_codec.dart';
import 'package:podsbridge/core/aap/proto_reader.dart';

import 'aap_json.dart';
import 'registry.dart';

/// Registers Dart adapters for M3 (AAP protocol) golden commands.
void registerAapAdapters(DiffAdapterRegistry registry) {
  registry.register('aap.constants', _handleConstants);
  registry.register('aap.command', _handleCommand);
  registry.register('aap.hex', _handleHex);
  registry.register('aap.unhex', _handleUnhex);
  registry.register('aap.parseHeadFields', _handleParseHeadFields);
  registry.register('aap.parse', _handleParse);
  registry.register('aap.parseAll', _handleParseAll);
}

String _requireString(JsonMap input, String key) {
  final Object? value = input[key];
  if (value is! String) {
    throw FormatException('$key must be a string');
  }
  return value;
}

bool _requireBool(JsonMap input, String key) {
  final Object? value = input[key];
  if (value is! bool) {
    throw FormatException('$key must be a bool');
  }
  return value;
}

int _requireInt(JsonMap input, String key) {
  final Object? value = input[key];
  if (value is! int) {
    throw FormatException('$key must be an int');
  }
  return value;
}

List<int> _requireIntList(JsonMap input, String key) {
  final Object? value = input[key];
  if (value is! List<dynamic>) {
    throw FormatException('$key must be a list');
  }
  final List<int> out = <int>[];
  for (final Object? item in value) {
    if (item is! int) {
      throw FormatException('$key must contain ints');
    }
    out.add(item);
  }
  return out;
}

NoiseMode _parseNoiseMode(String name) => switch (name) {
      'OFF' => NoiseMode.off,
      'ANC' => NoiseMode.anc,
      'TRANSPARENCY' => NoiseMode.transparency,
      'ADAPTIVE' => NoiseMode.adaptive,
      _ => throw FormatException('unknown noise mode: $name'),
    };

String? _noiseModeName(NoiseMode? mode) => switch (mode) {
      null => null,
      NoiseMode.off => 'OFF',
      NoiseMode.anc => 'ANC',
      NoiseMode.transparency => 'TRANSPARENCY',
      NoiseMode.adaptive => 'ADAPTIVE',
    };

String _partName(Part part) => switch (part) {
      Part.left => 'LEFT',
      Part.right => 'RIGHT',
      Part.case_ => 'CASE',
    };

String _chargeName(Charge charge) => switch (charge) {
      Charge.unknown => 'UNKNOWN',
      Charge.charging => 'CHARGING',
      Charge.discharging => 'DISCHARGING',
      Charge.disconnected => 'DISCONNECTED',
    };

String _earName(Ear ear) => switch (ear) {
      Ear.inEar => 'IN_EAR',
      Ear.out => 'OUT',
      Ear.inCase => 'IN_CASE',
      Ear.unknown => 'UNKNOWN',
    };

JsonMap _sampleToJson(HeadSample sample) => <String, Object?>{
      'o1': sample.o1,
      'o2': sample.o2,
      'o3': sample.o3,
      'ax': sample.ax,
      'ay': sample.ay,
    };

JsonMap _eventToJson(AapEvent event) => switch (event) {
      Batt(:final Map<Part, Battery> parts) => <String, Object?>{
          'type': 'Batt',
          'parts': <Object?>[
            for (final MapEntry<Part, Battery> entry in parts.entries)
              <Object?>[
                _partName(entry.key),
                <String, Object?>{
                  'level': entry.value.level,
                  'charge': _chargeName(entry.value.charge),
                },
              ],
          ],
        },
      Noise(:final NoiseMode? mode, :final int raw) => <String, Object?>{
          'type': 'Noise',
          'mode': _noiseModeName(mode),
          'raw': raw,
        },
      EarDet(:final Ear primary, :final Ear secondary) => <String, Object?>{
          'type': 'EarDet',
          'primary': _earName(primary),
          'secondary': _earName(secondary),
        },
      CaLevel(:final int level) => <String, Object?>{
          'type': 'CaLevel',
          'level': level,
        },
      CaEnabled(:final bool on) => <String, Object?>{
          'type': 'CaEnabled',
          'on': on,
        },
      AdaptiveLvl(:final int level) => <String, Object?>{
          'type': 'AdaptiveLvl',
          'level': level,
        },
      Metadata(:final Meta meta) => <String, Object?>{
          'type': 'Metadata',
          'meta': <String, Object?>{
            'name': meta.name,
            'model': meta.model,
            'manufacturer': meta.manufacturer,
            'serial': meta.serial,
            'firmware': meta.firmware,
          },
        },
      Head(:final HeadSample sample, :final String raw) => <String, Object?>{
          'type': 'Head',
          'sample': _sampleToJson(sample),
          'raw': raw,
        },
      HeadRaw(:final String hex) => <String, Object?>{
          'type': 'HeadRaw',
          'hex': hex,
        },
      Ctl(:final int id, :final List<int> values) => <String, Object?>{
          'type': 'Ctl',
          'id': id,
          'values': values,
        },
      CustomEq(
        :final bool on,
        :final int low,
        :final int mid,
        :final int high
      ) =>
        <String, Object?>{
          'type': 'CustomEq',
          'on': on,
          'low': low,
          'mid': mid,
          'high': high,
        },
      Other(:final int opcode, :final String hex) => <String, Object?>{
          'type': 'Other',
          'opcode': opcode,
          'hex': hex,
        },
    };

Aap _aapFromPrefs(JsonMap prefs) => Aap(HeadCodec(storeFromPrefs(prefs)));

JsonMap _handleConstants(JsonMap input, JsonMap prefs) => <String, Object?>{
      'PSM': Aap.PSM,
      'frames': <String, Object?>{
        'HANDSHAKE': Aap.hex(Aap.HANDSHAKE),
        'ENABLE_FEATURES': Aap.hex(Aap.ENABLE_FEATURES),
        'REQUEST_NOTIFICATIONS': Aap.hex(Aap.REQUEST_NOTIFICATIONS),
        'START_HEAD_TRACKING': Aap.hex(Aap.START_HEAD_TRACKING),
        'STOP_HEAD_TRACKING': Aap.hex(Aap.STOP_HEAD_TRACKING),
      },
      'noiseModes': <Object?>[
        for (final NoiseMode mode in NoiseMode.values)
          <String, Object?>{'code': mode.code, 'label': mode.label},
      ],
      'clickHoldLabels': AapCtl.CLICK_HOLD_LABELS,
      'ctlIds': <String, Object?>{
        'NOISE': AapCtl.NOISE,
        'RENAME': AapCtl.RENAME,
        'CONV_AWARE': AapCtl.CONV_AWARE,
        'ADAPTIVE': AapCtl.ADAPTIVE,
        'CLICK_HOLD': AapCtl.CLICK_HOLD,
        'STEM_CONFIG': AapCtl.STEM_CONFIG,
        'HEARING_ASSIST': AapCtl.HEARING_ASSIST,
        'PPE_TOGGLE': AapCtl.PPE_TOGGLE,
        'PPE_CAP': AapCtl.PPE_CAP,
        'HRM': AapCtl.HRM,
      },
    };

JsonMap _handleCommand(JsonMap input, JsonMap prefs) {
  final String kind = _requireString(input, 'kind');
  final Uint8List bytes;
  switch (kind) {
    case 'setNoiseMode':
      bytes = Aap.setNoiseMode(_parseNoiseMode(_requireString(input, 'mode')));
    case 'setConversationAwareness':
      bytes = Aap.setConversationAwareness(_requireBool(input, 'on'));
    case 'setAdaptiveLevel':
      bytes = Aap.setAdaptiveLevel(_requireInt(input, 'level'));
    case 'rename':
      bytes = Aap.rename(_requireString(input, 'name'));
    case 'ctlPkt':
      bytes = AapCtl.pkt(
        _requireInt(input, 'id'),
        _requireIntList(input, 'values'),
      );
    case 'ctlOnOff':
      bytes = AapCtl.onOff(_requireInt(input, 'id'), _requireBool(input, 'on'));
    case 'ctlCustomEq':
      bytes = AapCtl.customEq(
        _requireBool(input, 'on'),
        _requireInt(input, 'low'),
        _requireInt(input, 'mid'),
        _requireInt(input, 'high'),
      );
    default:
      throw FormatException('unknown aap.command kind: $kind');
  }
  return <String, Object?>{
    'bytes': bytes.toList(),
    'hex': Aap.hex(bytes),
  };
}

JsonMap _handleHex(JsonMap input, JsonMap prefs) {
  final Uint8List bytes = bytesFromJson(input['bytes']);
  return <String, Object?>{'text': Aap.hex(bytes)};
}

JsonMap _handleUnhex(JsonMap input, JsonMap prefs) {
  final String text = _requireString(input, 'text');
  return <String, Object?>{'bytes': Aap.unhex(text).toList()};
}

JsonMap _handleParseHeadFields(JsonMap input, JsonMap prefs) {
  final String text = _requireString(input, 'text');
  final List<ProtoField>? fields = Aap.parseHeadFields(text);
  return <String, Object?>{
    'fields': fields == null
        ? null
        : <Object?>[for (final ProtoField field in fields) fieldToJson(field)],
  };
}

JsonMap _handleParse(JsonMap input, JsonMap prefs) {
  final Uint8List bytes = bytesFromJson(input['bytes']);
  final AapEvent? event = _aapFromPrefs(prefs).parse(bytes);
  return <String, Object?>{
    'event': event == null ? null : _eventToJson(event),
  };
}

JsonMap _handleParseAll(JsonMap input, JsonMap prefs) {
  final Uint8List bytes = bytesFromJson(input['bytes']);
  final List<AapEvent> events = _aapFromPrefs(prefs).parseAll(bytes);
  return <String, Object?>{
    'events': <Object?>[
      for (final AapEvent event in events) _eventToJson(event)
    ],
  };
}
