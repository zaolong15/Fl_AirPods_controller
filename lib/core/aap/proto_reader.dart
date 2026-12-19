import 'dart:typed_data';

/// Value of a protobuf wire field, matching the legacy `ProtoReader.Value`.
sealed class ProtoValue {
  const ProtoValue();
}

final class ProtoVarint extends ProtoValue {
  const ProtoVarint(this.value);

  /// Signed 64-bit two's-complement value.
  final int value;
}

final class ProtoFixed32 extends ProtoValue {
  const ProtoFixed32(this.value);

  /// Signed 32-bit value.
  final int value;
}

final class ProtoFixed64 extends ProtoValue {
  const ProtoFixed64(this.value);

  /// Signed 64-bit value.
  final int value;
}

final class ProtoBytes extends ProtoValue {
  const ProtoBytes(this.value);

  final Uint8List value;
}

/// One decoded protobuf field: field number plus wire value.
class ProtoField {
  const ProtoField({required this.number, required this.value});

  final int number;
  final ProtoValue value;
}

/// Minimal protobuf wire-format reader.
///
/// Contract mirrors the legacy `ProtoReader`
/// (`legacy/app/src/main/java/app/podsbridge/aap/Proto.kt`):
/// malformed or truncated input stops parsing and returns the fields already
/// decoded. Varints are limited to 10 bytes; on the 10th byte only the lowest
/// bit reaches bit 63 (higher bits are discarded), and a set continuation bit
/// consumes that byte before failing. Field numbers are truncated to signed
/// 32-bit, and a non-positive number stops parsing.
class ProtoReader {
  ProtoReader(Uint8List bytes, {int pos = 0, int? end})
      : _bytes = bytes,
        _pos = pos,
        _end = end ?? bytes.length;

  static const int _maxInt32 = 2147483647;

  final Uint8List _bytes;
  int _pos;
  final int _end;

  List<ProtoField> readAll() {
    final List<ProtoField> out = <ProtoField>[];
    while (_pos < _end) {
      final int? key = _readVarint();
      if (key == null) {
        break;
      }
      final int number = (key >>> 3).toSigned(32);
      final int wire = key & 0x7;
      if (number <= 0) {
        break;
      }
      final ProtoValue? value = _readValue(wire);
      if (value == null) {
        break;
      }
      out.add(ProtoField(number: number, value: value));
    }
    return out;
  }

  ProtoValue? _readValue(int wire) {
    switch (wire) {
      case 0:
        final int? v = _readVarint();
        return v == null ? null : ProtoVarint(v);
      case 1:
        final int? v = _readFixed64();
        return v == null ? null : ProtoFixed64(v);
      case 2:
        final Uint8List? v = _readBytes();
        return v == null ? null : ProtoBytes(v);
      case 5:
        final int? v = _readFixed32();
        return v == null ? null : ProtoFixed32(v);
      default:
        return null;
    }
  }

  int? _readVarint() {
    int shift = 0;
    int result = 0;
    while (shift < 64) {
      if (_pos >= _end) {
        return null;
      }
      final int x = _bytes[_pos++] & 0xFF;
      result |= (x & 0x7F) << shift;
      if ((x & 0x80) == 0) {
        return result;
      }
      shift += 7;
    }
    return null;
  }

  int? _readFixed32() {
    if (_pos + 4 > _end) {
      return null;
    }
    final int b0 = _bytes[_pos] & 0xFF;
    final int b1 = _bytes[_pos + 1] & 0xFF;
    final int b2 = _bytes[_pos + 2] & 0xFF;
    final int b3 = _bytes[_pos + 3] & 0xFF;
    _pos += 4;
    return (b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)).toSigned(32);
  }

  int? _readFixed64() {
    if (_pos + 8 > _end) {
      return null;
    }
    int v = 0;
    for (int i = 7; i >= 0; i--) {
      v = (v << 8) | (_bytes[_pos + i] & 0xFF);
    }
    _pos += 8;
    return v;
  }

  Uint8List? _readBytes() {
    final int? len = _readVarint();
    if (len == null) {
      return null;
    }
    if (len < 0 || len > _maxInt32) {
      return null;
    }
    if (_pos + len > _end) {
      return null;
    }
    final Uint8List out = _bytes.sublist(_pos, _pos + len);
    _pos += len;
    return out;
  }
}
