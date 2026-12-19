import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/core/format/java_format.dart';

void main() {
  group('JavaFormat.fixed (HALF_UP on exact binary value)', () {
    test('rounds common cases', () {
      expect(JavaFormat.fixed(0.0, 2), '0.00');
      expect(JavaFormat.fixed(-0.0, 2), '-0.00');
      expect(JavaFormat.fixed(1.5, 0), '2');
      expect(JavaFormat.fixed(-1.5, 0), '-2');
      expect(JavaFormat.fixed(2.5, 0), '3');
      expect(JavaFormat.fixed(0.125, 2), '0.13');
      expect(JavaFormat.fixed(-0.125, 2), '-0.13');
      expect(JavaFormat.fixed(1.005, 2), '1.00');
      expect(JavaFormat.fixed(-0.001, 2), '-0.00');
      expect(JavaFormat.fixed(9.999, 2), '10.00');
      expect(JavaFormat.fixed(double.nan, 2), 'NaN');
      expect(JavaFormat.fixed(double.infinity, 2), 'Infinity');
      expect(JavaFormat.fixed(double.negativeInfinity, 2), '-Infinity');
    });

    test('signedFixed adds plus for non-negative values', () {
      expect(JavaFormat.signedFixed(5.0, 1), '+5.0');
      expect(JavaFormat.signedFixed(0.0, 1), '+0.0');
      expect(JavaFormat.signedFixed(-5.0, 1), '-5.0');
      expect(JavaFormat.signedFixed(-0.0, 1), '-0.0');
      expect(JavaFormat.signedFixed(double.nan, 1), 'NaN');
    });

    test('Float32 rounding matters for legacy milli-unit divisions', () {
      expect(JavaFormat.fixed(JavaFormat.toFloat32(318 / 1000), 2), '0.32');
      expect(
        JavaFormat.fixed(JavaFormat.toFloat32(-1 / 1000), 2),
        '-0.00',
      );
      expect(
        JavaFormat.fixed(JavaFormat.toFloat32(125 / 1000), 2),
        '0.13',
      );
    });
  });

  group('hex and clock helpers', () {
    test('intHex and byteHex', () {
      expect(JavaFormat.intHex(-1), 'FFFFFFFF');
      expect(JavaFormat.intHex(9), '0009');
      expect(JavaFormat.intHex(0x63, minWidth: 2), '63');
      expect(JavaFormat.byteHex(-1), 'FF');
      expect(JavaFormat.byteHex(0), '00');
    });

    test('clock formatting', () {
      final DateTime time = DateTime(2026, 12, 19, 9, 5, 7);
      expect(JavaFormat.clockHms(time), '09:05:07');
      expect(JavaFormat.clockHm(time), '09:05');
      expect(JavaFormat.clockHm(DateTime(2026, 1, 1, 23, 59)), '23:59');
    });
  });
}
