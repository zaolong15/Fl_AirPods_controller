import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/core/ble/ble_battery.dart';

Uint8List _packet({
  int d5 = 0,
  int b6 = 0,
  int b7 = 0,
  int d0 = 0x07,
  int length = 27,
}) {
  final Uint8List data = Uint8List(length);
  data[0] = d0;
  data[1] = 0x19;
  data[5] = d5;
  data[6] = b6;
  data[7] = b7;
  return data;
}

void main() {
  test('decodes both orientations and charge bits', () {
    // d[5] bit 0x20 clear -> flip = true (left = hi, charge bits swapped).
    final BleReading? flipped = BleBatteryDecoder.decode(
      manufacturerData: _packet(d5: 0x00, b6: 0x46, b7: 0xA3),
      rssi: -50,
      nowMs: 1000,
    );
    expect(flipped, isNotNull);
    expect(flipped!.left, 40);
    expect(flipped.right, 60);
    expect(flipped.caseBattery, 30);
    expect(flipped.chargeL, isTrue); // chg=0xA, bit 2
    expect(flipped.chargeR, isFalse); // bit 1
    expect(flipped.chargeCase, isFalse); // bit 4

    final BleReading? normal = BleBatteryDecoder.decode(
      manufacturerData: _packet(d5: 0x20, b6: 0x46, b7: 0x55),
      rssi: -60,
      nowMs: 2000,
    );
    expect(normal, isNotNull);
    expect(normal!.left, 60);
    expect(normal.right, 40);
    expect(normal.caseBattery, 50);
    expect(normal.chargeL, isTrue);
    expect(normal.chargeR, isFalse);
    expect(normal.chargeCase, isTrue);
  });

  test('rejects invalid packets, weak rssi and out-of-range levels', () {
    expect(
      BleBatteryDecoder.decode(
        manufacturerData: null,
        rssi: -40,
        nowMs: 0,
      ),
      isNull,
    );
    expect(
      BleBatteryDecoder.decode(
        manufacturerData: _packet(length: 26),
        rssi: -40,
        nowMs: 0,
      ),
      isNull,
    );
    expect(
      BleBatteryDecoder.decode(
        manufacturerData: _packet(d0: 0x08),
        rssi: -40,
        nowMs: 0,
      ),
      isNull,
    );
    expect(
      BleBatteryDecoder.decode(
        manufacturerData: _packet(),
        rssi: -76,
        nowMs: 0,
      ),
      isNull,
    );
    final BleReading? edge = BleBatteryDecoder.decode(
      manufacturerData: _packet(b6: 0xBB, b7: 0xBC),
      rssi: -75,
      nowMs: 0,
    );
    expect(edge, isNotNull);
    expect(edge!.left, null); // 11 -> null
    expect(edge.right, null);
    expect(edge.caseBattery, null); // 12 -> null
    expect(edge.rssi, -75);
  });

  test('4-second dedup only suppresses weaker or equal readings strictly', () {
    final BleReading old = BleReading(
      left: 10,
      right: 20,
      caseBattery: 30,
      chargeL: false,
      chargeR: false,
      chargeCase: false,
      rssi: -50,
      seenAt: 1000,
    );
    // Within 4 s and weaker -> ignored.
    expect(
      BleBatteryDecoder.decode(
        manufacturerData: _packet(),
        rssi: -60,
        nowMs: 2000,
        previous: old,
      ),
      isNull,
    );
    // Equal RSSI is accepted.
    expect(
      BleBatteryDecoder.decode(
        manufacturerData: _packet(),
        rssi: -50,
        nowMs: 2000,
        previous: old,
      ),
      isNotNull,
    );
    // Stronger RSSI is accepted.
    expect(
      BleBatteryDecoder.decode(
        manufacturerData: _packet(),
        rssi: -40,
        nowMs: 2000,
        previous: old,
      ),
      isNotNull,
    );
    // Exactly 4000 ms later: window expired -> weaker accepted.
    expect(
      BleBatteryDecoder.decode(
        manufacturerData: _packet(),
        rssi: -60,
        nowMs: 5000,
        previous: old,
      ),
      isNotNull,
    );
  });
}
