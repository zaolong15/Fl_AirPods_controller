import 'dart:typed_data';

/// Emulates the JVM formatting behaviors used by the legacy app
/// (`String.format` with `%.Nf`, `%+Nf`, `%0NX`, `%02X` and
/// `SimpleDateFormat("HH:mm:ss")` in local time).
abstract final class JavaFormat {
  /// Rounds to IEEE-754 binary32 (Kotlin/Java `Float`).
  static double toFloat32(double value) {
    final ByteData data = ByteData(4)..setFloat32(0, value, Endian.big);
    return data.getFloat32(0, Endian.big);
  }

  /// Java `String.format("%.${fractionDigits}f", value)` with HALF_UP
  /// rounding on the exact binary value, including `-0.00` for negative
  /// values that round to zero.
  static String fixed(double value, int fractionDigits) {
    if (value.isNaN) {
      return 'NaN';
    }
    if (value.isInfinite) {
      return value.isNegative ? '-Infinity' : 'Infinity';
    }
    if (fractionDigits < 0) {
      throw ArgumentError.value(fractionDigits, 'fractionDigits');
    }
    final ByteData data = ByteData(8)..setFloat64(0, value, Endian.big);
    final int bits = data.getInt64(0, Endian.big);
    final bool negative = (bits >>> 63) != 0;
    final int exponent = (bits >>> 52) & 0x7FF;
    final int fraction = bits & 0xFFFFFFFFFFFFF;
    final BigInt mantissa;
    final int e2;
    if (exponent == 0) {
      mantissa = BigInt.from(fraction);
      e2 = -1074;
    } else {
      mantissa = BigInt.from(fraction) + (BigInt.one << 52);
      e2 = exponent - 1023 - 52;
    }

    final BigInt tenPow = BigInt.from(10).pow(fractionDigits);
    BigInt scaled = mantissa * tenPow;
    if (e2 > 0) {
      scaled <<= e2;
      final BigInt rounded = (scaled * BigInt.two + BigInt.one) >> 1;
      return _render(rounded, fractionDigits, negative);
    }
    final BigInt denominator = BigInt.one << (-e2);
    final BigInt quotient = scaled ~/ denominator;
    final BigInt remainder = scaled % denominator;
    final BigInt rounded = remainder * BigInt.two >= denominator
        ? quotient + BigInt.one
        : quotient;
    return _render(rounded, fractionDigits, negative);
  }

  static String _render(BigInt magnitude, int fractionDigits, bool negative) {
    String digits = magnitude.toString();
    if (fractionDigits > 0) {
      digits = digits.padLeft(fractionDigits + 1, '0');
      final int split = digits.length - fractionDigits;
      digits = '${digits.substring(0, split)}.${digits.substring(split)}';
    }
    return negative ? '-$digits' : digits;
  }

  /// Java `String.format("%+.${fractionDigits}f", value)` for finite values.
  static String signedFixed(double value, int fractionDigits) {
    final String rendered = fixed(value, fractionDigits);
    if (value.isNaN || value.isInfinite) {
      return rendered;
    }
    return rendered.startsWith('-') ? rendered : '+$rendered';
  }

  /// Java `String.format("%0${minWidth}X", value)` where value is a signed
  /// 32-bit Int (negative values print as unsigned 32-bit, e.g. -1 ->
  /// `FFFFFFFF`).
  static String intHex(int value, {int minWidth = 4}) {
    final int unsigned = value & 0xFFFFFFFF;
    return unsigned.toRadixString(16).toUpperCase().padLeft(minWidth, '0');
  }

  /// Java `String.format("%02X", byte)` (8-bit unsigned).
  static String byteHex(int value) {
    return (value & 0xFF).toRadixString(16).toUpperCase().padLeft(2, '0');
  }

  /// `HH:mm:ss` in the DateTime's timezone (24-hour, ASCII digits).
  static String clockHms(DateTime time) {
    return '${_two(time.hour)}:${_two(time.minute)}:${_two(time.second)}';
  }

  /// `HH:mm` in the DateTime's timezone (24-hour, ASCII digits).
  static String clockHm(DateTime time) {
    return '${_two(time.hour)}:${_two(time.minute)}';
  }

  static String _two(int value) => value.toString().padLeft(2, '0');

  /// Kotlin `String.toIntOrNull()`: optional sign + ASCII digits, no
  /// surrounding whitespace, must fit in signed 32-bit.
  static int? parseIntOrNull(String s) {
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
}
