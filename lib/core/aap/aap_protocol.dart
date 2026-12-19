// Protocol constant names intentionally mirror the legacy Kotlin API.
// ignore_for_file: constant_identifier_names, non_constant_identifier_names
import 'dart:convert';
import 'dart:typed_data';

import 'head_codec.dart';
import 'proto_reader.dart';

/// Noise-control mode advertised by the earbuds.
enum NoiseMode {
  off(1, '关闭'),
  anc(2, '降噪'),
  transparency(3, '通透'),
  adaptive(4, '自适应');

  const NoiseMode(this.code, this.label);

  final int code;
  final String label;

  static NoiseMode? from(int code) {
    for (final NoiseMode mode in NoiseMode.values) {
      if (mode.code == code) {
        return mode;
      }
    }
    return null;
  }
}

enum Part { left, right, case_ }

enum Charge { unknown, charging, discharging, disconnected }

enum Ear { inEar, out, inCase, unknown }

/// Current AACP transport used by diagnostics and notifications.
enum Transport {
  none('未连接'),
  shizuku('Shizuku'),
  reflection('反射'),
  ble('BLE');

  const Transport(this.label);

  final String label;
}

class Battery {
  const Battery(this.level, this.charge);

  final int level;
  final Charge charge;

  @override
  bool operator ==(Object other) =>
      other is Battery && other.level == level && other.charge == charge;

  @override
  int get hashCode => Object.hash(level, charge);

  @override
  String toString() => 'Battery($level, ${charge.name})';
}

class Meta {
  const Meta({
    this.name,
    this.model,
    this.manufacturer,
    this.serial,
    this.firmware,
  });

  final String? name;
  final String? model;
  final String? manufacturer;
  final String? serial;
  final String? firmware;

  @override
  bool operator ==(Object other) =>
      other is Meta &&
      other.name == name &&
      other.model == model &&
      other.manufacturer == manufacturer &&
      other.serial == serial &&
      other.firmware == firmware;

  @override
  int get hashCode => Object.hash(name, model, manufacturer, serial, firmware);

  @override
  String toString() => 'Meta($name, $model, $manufacturer, $serial, $firmware)';
}

/// One parsed Apple Accessory Protocol frame.
///
/// Mirrors the legacy `AapEvent` sealed hierarchy
/// (`legacy/app/src/main/java/app/podsbridge/aap/Aap.kt`).
sealed class AapEvent {
  const AapEvent();
}

final class Batt extends AapEvent {
  const Batt(this.parts);

  final Map<Part, Battery> parts;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    if (other is! Batt || other.parts.length != parts.length) {
      return false;
    }
    for (final MapEntry<Part, Battery> entry in parts.entries) {
      if (other.parts[entry.key] != entry.value) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAllUnordered(
        parts.entries.map(
          (MapEntry<Part, Battery> entry) =>
              Object.hash(entry.key, entry.value),
        ),
      );

  @override
  String toString() => 'Batt($parts)';
}

final class Noise extends AapEvent {
  const Noise(this.mode, this.raw);

  final NoiseMode? mode;
  final int raw;

  @override
  bool operator ==(Object other) =>
      other is Noise && other.mode == mode && other.raw == raw;

  @override
  int get hashCode => Object.hash(mode, raw);

  @override
  String toString() => 'Noise(${mode?.name}, $raw)';
}

final class EarDet extends AapEvent {
  const EarDet(this.primary, this.secondary);

  final Ear primary;
  final Ear secondary;

  @override
  bool operator ==(Object other) =>
      other is EarDet &&
      other.primary == primary &&
      other.secondary == secondary;

  @override
  int get hashCode => Object.hash(primary, secondary);

  @override
  String toString() => 'EarDet(${primary.name}, ${secondary.name})';
}

final class CaLevel extends AapEvent {
  const CaLevel(this.level);

  final int level;

  @override
  bool operator ==(Object other) => other is CaLevel && other.level == level;

  @override
  int get hashCode => level.hashCode;

  @override
  String toString() => 'CaLevel($level)';
}

final class CaEnabled extends AapEvent {
  const CaEnabled(this.on);

  final bool on;

  @override
  bool operator ==(Object other) => other is CaEnabled && other.on == on;

  @override
  int get hashCode => on.hashCode;

  @override
  String toString() => 'CaEnabled($on)';
}

final class AdaptiveLvl extends AapEvent {
  const AdaptiveLvl(this.level);

  final int level;

  @override
  bool operator ==(Object other) =>
      other is AdaptiveLvl && other.level == level;

  @override
  int get hashCode => level.hashCode;

  @override
  String toString() => 'AdaptiveLvl($level)';
}

final class Metadata extends AapEvent {
  const Metadata(this.meta);

  final Meta meta;

  @override
  bool operator ==(Object other) => other is Metadata && other.meta == meta;

  @override
  int get hashCode => meta.hashCode;

  @override
  String toString() => 'Metadata($meta)';
}

final class Head extends AapEvent {
  const Head(this.sample, [this.raw = '']);

  final HeadSample sample;
  final String raw;

  @override
  bool operator ==(Object other) =>
      other is Head && other.sample == sample && other.raw == raw;

  @override
  int get hashCode => Object.hash(sample, raw);

  @override
  String toString() => 'Head($sample, $raw)';
}

/// A 0x0017 frame that could not be decoded, preserved verbatim for
/// diagnostics.
final class HeadRaw extends AapEvent {
  const HeadRaw(this.hex);

  final String hex;

  @override
  bool operator ==(Object other) => other is HeadRaw && other.hex == hex;

  @override
  int get hashCode => hex.hashCode;

  @override
  String toString() => 'HeadRaw($hex)';
}

/// Generic control reply: [id] is defined in [AapCtl]; [values] up to 4 bytes.
final class Ctl extends AapEvent {
  const Ctl(this.id, this.values);

  final int id;
  final List<int> values;

  @override
  bool operator ==(Object other) {
    if (other is! Ctl ||
        other.id != id ||
        other.values.length != values.length) {
      return false;
    }
    for (int i = 0; i < values.length; i++) {
      if (other.values[i] != values[i]) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(id, Object.hashAll(values));

  @override
  String toString() => 'Ctl($id, $values)';
}

final class CustomEq extends AapEvent {
  const CustomEq(this.on, this.low, this.mid, this.high);

  final bool on;
  final int low;
  final int mid;
  final int high;

  @override
  bool operator ==(Object other) =>
      other is CustomEq &&
      other.on == on &&
      other.low == low &&
      other.mid == mid &&
      other.high == high;

  @override
  int get hashCode => Object.hash(on, low, mid, high);

  @override
  String toString() => 'CustomEq($on, $low, $mid, $high)';
}

final class Other extends AapEvent {
  const Other(this.opcode, this.hex);

  final int opcode;
  final String hex;

  @override
  bool operator ==(Object other) =>
      other is Other && other.opcode == opcode && other.hex == hex;

  @override
  int get hashCode => Object.hash(opcode, hex);

  @override
  String toString() => 'Other($opcode, $hex)';
}

/// Apple Accessory Protocol (L2CAP PSM 0x1001).
///
/// Byte definitions follow LibrePods' AAP definitions (AirPods Pro 2 USB-C
/// firmware 7A305). Contract mirrors legacy `Aap.kt`.
class Aap {
  const Aap(this._headCodec);

  static const int PSM = 0x1001;

  static final Uint8List HANDSHAKE = _bytesFromHex(
    '00 00 04 00 01 00 02 00 00 00 00 00 00 00 00 00',
  );
  static final Uint8List ENABLE_FEATURES = _bytesFromHex(
    '04 00 04 00 4D 00 FF 00 00 00 00 00 00 00',
  );
  static final Uint8List REQUEST_NOTIFICATIONS = _bytesFromHex(
    '04 00 04 00 0F 00 FF FF FF FF',
  );
  static final Uint8List START_HEAD_TRACKING = _bytesFromHex(
    '04 00 04 00 17 00 00 00 10 00 10 00 08 A1 02 42 0B 08 0E 10 02 1A 05 01 '
    '40 9C 00 00',
  );
  static final Uint8List STOP_HEAD_TRACKING = _bytesFromHex(
    '04 00 04 00 17 00 00 00 10 00 11 00 08 7E 10 02 42 0B 08 4E 10 02 1A 05 01 '
    '00 00 00 00',
  );

  static const List<int> _knownOps = <int>[
    0x0001,
    0x0004,
    0x0006,
    0x0009,
    0x000D,
    0x000F,
    0x0017,
    0x001A,
    0x001D,
    0x0028,
    0x002E,
    0x004B,
    0x0063,
  ];

  static const List<int> _headStarts = <int>[6, 8, 10, 12];

  final HeadCodec _headCodec;

  static Uint8List _bytesFromHex(String s) {
    final List<String> tokens = s.trim().split(RegExp(r'\s+'));
    return Uint8List.fromList(
      <int>[for (final String token in tokens) int.parse(token, radix: 16)],
    );
  }

  static Uint8List _control(int id, int value) => Uint8List.fromList(<int>[
        4,
        0,
        4,
        0,
        9,
        0,
        id & 0xFF,
        value & 0xFF,
        0,
        0,
        0,
      ]);

  static Uint8List setNoiseMode(NoiseMode mode) => _control(0x0D, mode.code);

  static Uint8List setConversationAwareness(bool on) =>
      _control(0x28, on ? 1 : 2);

  static Uint8List setAdaptiveLevel(int level) =>
      _control(0x2E, _clamp100(level));

  /// Builds a rename frame. The UTF-8 payload is truncated to 200 bytes,
  /// which may split a multi-byte character, and the length byte is the
  /// truncated byte count mod 256.
  static Uint8List rename(String name) {
    final List<int> all = utf8.encode(name);
    final int end = all.length < 200 ? all.length : 200;
    final List<int> payload = all.sublist(0, end);
    return Uint8List.fromList(<int>[
      4,
      0,
      4,
      0,
      0x1A,
      0,
      1,
      payload.length & 0xFF,
      0,
      ...payload,
    ]);
  }

  /// Space-separated uppercase two-digit hex per byte.
  static String hex(List<int> b) => b
      .map((int byte) =>
          (byte & 0xFF).toRadixString(16).toUpperCase().padLeft(2, '0'))
      .join(' ');

  /// Lenient hex parser matching Kotlin `toIntOrNull(16)?.toByte()`:
  /// tokens outside signed Int32 range are rejected, others keep the low
  /// eight bits.
  static Uint8List unhex(String s) {
    final List<int> out = <int>[];
    for (final String token in s.trim().split(RegExp(r'\s+'))) {
      final int? value = _parseHexInt32(token);
      if (value != null) {
        out.add(value & 0xFF);
      }
    }
    return Uint8List.fromList(out);
  }

  static int? _parseHexInt32(String token) {
    if (!_hexToken.hasMatch(token)) {
      return null;
    }
    final bool negative = token.startsWith('-');
    final String digits =
        (negative || token.startsWith('+')) ? token.substring(1) : token;
    final BigInt magnitude = BigInt.parse(digits, radix: 16);
    final BigInt value = negative ? -magnitude : magnitude;
    if (value < _minInt32 || value > _maxInt32) {
      return null;
    }
    return value.toInt();
  }

  static final RegExp _hexToken = RegExp(r'^[+-]?[0-9a-fA-F]+$');
  static final BigInt _minInt32 = BigInt.from(-2147483648);
  static final BigInt _maxInt32 = BigInt.from(2147483647);

  /// Restores the field table of a 0x0017 frame from its hex text.
  static List<ProtoField>? parseHeadFields(String hexStr) {
    final Uint8List bytes = unhex(hexStr);
    for (final int start in _headStarts) {
      if (start >= bytes.length) {
        continue;
      }
      final List<ProtoField> fields = ProtoReader(bytes, pos: start).readAll();
      if (fields.length >= 3) {
        return fields;
      }
    }
    return null;
  }

  static int _clamp100(int value) {
    if (value < 0) {
      return 0;
    }
    if (value > 100) {
      return 100;
    }
    return value;
  }

  static Ear _ear(int value) => switch (value & 0xFF) {
        0 => Ear.inEar,
        1 => Ear.out,
        2 => Ear.inCase,
        _ => Ear.unknown,
      };

  /// Parses one frame, returning null for truncated or undecodable frames.
  AapEvent? parse(Uint8List b) {
    if (b.length < 6) {
      return null;
    }
    if (b[0] != 4 || b[1] != 0 || b[2] != 4 || b[3] != 0) {
      return Other(-1, hex(b));
    }
    final int opcode = b[4] | (b[5] << 8);
    return switch (opcode) {
      0x0004 => _parseBattery(b),
      0x0006 => b.length >= 8 ? EarDet(_ear(b[6]), _ear(b[7])) : null,
      0x0009 => _parseControl(b),
      0x004B => b.length >= 10 ? CaLevel(b[9]) : null,
      0x001D => _parseMeta(b),
      0x0017 => _parseHead(b),
      0x0063 => _parseCustomEq(b),
      _ => Other(
          opcode,
          hex(Uint8List.sublistView(b, 0, b.length < 32 ? b.length : 32)),
        ),
    };
  }

  /// Splits a buffer that may contain several concatenated frames.
  List<AapEvent> parseAll(Uint8List b) {
    if (b.length < 6) {
      return <AapEvent>[];
    }
    final List<AapEvent> out = <AapEvent>[];
    int start = 0;
    while (start + 6 <= b.length) {
      int next = -1;
      int i = start + 1;
      while (i + 5 < b.length) {
        if (_headerAt(b, i)) {
          next = i;
          break;
        }
        i++;
      }
      final int end = next < 0 ? b.length : next;
      final AapEvent? event = parse(Uint8List.sublistView(b, start, end));
      if (event != null) {
        out.add(event);
      }
      if (next < 0) {
        break;
      }
      start = next;
    }
    return out;
  }

  static bool _headerAt(Uint8List b, int i) =>
      i + 5 < b.length &&
      b[i] == 4 &&
      b[i + 1] == 0 &&
      b[i + 2] == 4 &&
      b[i + 3] == 0 &&
      _knownOps.contains(b[i + 4] | (b[i + 5] << 8));

  AapEvent? _parseControl(Uint8List b) {
    if (b.length < 8) {
      return null;
    }
    final int id = b[6];
    int at(int k) => 7 + k < b.length ? b[7 + k] : 0;
    final int v = at(0);
    return switch (id) {
      0x0D => Noise(NoiseMode.from(v), v),
      0x28 => CaEnabled(v == 1),
      0x2E => AdaptiveLvl(_clamp100(v)),
      0x16 || 0x30 || 0x37 || 0x38 => Ctl(id, <int>[v]),
      0x33 => Ctl(id, <int>[at(0), at(1), at(2), at(3)]),
      _ => Other(0x0009, hex(b)),
    };
  }

  AapEvent? _parseCustomEq(Uint8List b) {
    if (b.length < 13) {
      return null;
    }
    return CustomEq(
      b[9] == 2,
      _clamp100(b[10]),
      _clamp100(b[11]),
      _clamp100(b[12]),
    );
  }

  AapEvent? _parseBattery(Uint8List b) {
    if (b.length < 7) {
      return null;
    }
    final int count = b[6];
    final Map<Part, Battery> out = <Part, Battery>{};
    int i = 7;
    for (int n = 0; n < count; n++) {
      if (i + 4 >= b.length) {
        break;
      }
      final Part? part = switch (b[i]) {
        0x04 => Part.left,
        0x02 => Part.right,
        0x08 => Part.case_,
        _ => null,
      };
      final Charge charge = switch (b[i + 3]) {
        1 => Charge.charging,
        2 => Charge.discharging,
        4 => Charge.disconnected,
        _ => Charge.unknown,
      };
      if (part != null) {
        out[part] = Battery(_clamp100(b[i + 2]), charge);
      }
      i += 5;
    }
    return Batt(out);
  }

  AapEvent? _parseMeta(Uint8List b) {
    int i = 6;
    while (i < b.length) {
      int j = i;
      while (j < b.length && b[j] >= 0x20 && b[j] <= 0x7E) {
        j++;
      }
      if (j - i >= 4 && j < b.length && b[j] == 0) {
        final List<String> strs = <String>[];
        int k = i;
        while (k < b.length && strs.length < 5) {
          int e = k;
          while (e < b.length && b[e] != 0) {
            e++;
          }
          strs.add(
            utf8.decode(
              Uint8List.sublistView(b, k, e),
              allowMalformed: true,
            ),
          );
          k = e + 1;
        }
        String? at(int index) => index < strs.length ? strs[index] : null;
        return Metadata(
          Meta(
            name: at(0),
            model: at(1),
            manufacturer: at(2),
            serial: at(3),
            firmware: at(4),
          ),
        );
      }
      i = j > i ? j : i + 1;
    }
    return null;
  }

  AapEvent _parseHead(Uint8List b) {
    for (final int start in _headStarts) {
      if (start >= b.length) {
        continue;
      }
      final List<ProtoField> fields = ProtoReader(b, pos: start).readAll();
      if (fields.length < 3) {
        continue;
      }
      final HeadSample? sample = _headCodec.decode(fields);
      if (sample == null) {
        continue;
      }
      return Head(sample, HeadCodec.describe(fields));
    }
    return HeadRaw(hex(b));
  }
}

/// AAP control commands (opcode 0x0009) identifiers and frame builders.
///
/// Control packets are fixed 11 bytes: `04 00 04 00 09 00 <id> <v0..v3>`;
/// booleans are 0x01 for on and 0x02 for off.
abstract final class AapCtl {
  static const int NOISE = 0x0D;
  static const int RENAME = 0x1A;
  static const int CONV_AWARE = 0x28;
  static const int ADAPTIVE = 0x2E;

  /// Long-press stem action.
  static const int CLICK_HOLD = 0x16;

  /// Click/double-click/triple-click/long-press custom bitmask.
  static const int STEM_CONFIG = 0x39;

  /// Hearing assist: amplification / tone / balance / reserved byte.
  static const int HEARING_ASSIST = 0x33;

  /// Hearing protection toggle.
  static const int PPE_TOGGLE = 0x37;

  /// Hearing protection cap level.
  static const int PPE_CAP = 0x38;

  /// Heart-rate sensor toggle.
  static const int HRM = 0x30;

  static const List<String> CLICK_HOLD_LABELS = <String>['噪声控制', 'Siri'];

  static Uint8List pkt(int id, [List<int> values = const <int>[]]) {
    final Uint8List out = Uint8List(11)
      ..[0] = 4
      ..[1] = 0
      ..[2] = 4
      ..[3] = 0
      ..[4] = 0x09
      ..[5] = 0
      ..[6] = id & 0xFF;
    final int n = values.length < 4 ? values.length : 4;
    for (int i = 0; i < n; i++) {
      out[7 + i] = values[i] & 0xFF;
    }
    return out;
  }

  static Uint8List onOff(int id, bool on) => pkt(id, <int>[on ? 1 : 2]);

  /// Earbud-side custom equalizer (opcode 0x63): 13 bytes, state 2 = on.
  static Uint8List customEq(bool on, int low, int mid, int high) =>
      Uint8List.fromList(<int>[
        4,
        0,
        4,
        0,
        0x63,
        0,
        0x05,
        0,
        0x01,
        on ? 2 : 1,
        _clamp100(low),
        _clamp100(mid),
        _clamp100(high),
      ]);

  static int _clamp100(int value) {
    if (value < 0) {
      return 0;
    }
    if (value > 100) {
      return 100;
    }
    return value;
  }
}
