import 'dart:typed_data';

/// BLE-broadcast battery reading (legacy `BleReading`).
class BleReading {
  const BleReading({
    required this.left,
    required this.right,
    required this.caseBattery,
    required this.chargeL,
    required this.chargeR,
    required this.chargeCase,
    required this.rssi,
    required this.seenAt,
  });

  final int? left;
  final int? right;
  final int? caseBattery;
  final bool chargeL;
  final bool chargeR;
  final bool chargeCase;
  final int rssi;
  final int seenAt;

  BleReading copyWith({int? seenAt, int? rssi}) => BleReading(
        left: left,
        right: right,
        caseBattery: caseBattery,
        chargeL: chargeL,
        chargeR: chargeR,
        chargeCase: chargeCase,
        rssi: rssi ?? this.rssi,
        seenAt: seenAt ?? this.seenAt,
      );

  @override
  bool operator ==(Object other) =>
      other is BleReading &&
      other.left == left &&
      other.right == right &&
      other.caseBattery == caseBattery &&
      other.chargeL == chargeL &&
      other.chargeR == chargeR &&
      other.chargeCase == chargeCase &&
      other.rssi == rssi &&
      other.seenAt == seenAt;

  @override
  int get hashCode => Object.hash(
        left,
        right,
        caseBattery,
        chargeL,
        chargeR,
        chargeCase,
        rssi,
        seenAt,
      );

  @override
  String toString() => 'BleReading(L=$left R=$right case=$caseBattery '
      'charge=($chargeL,$chargeR,$chargeCase) rssi=$rssi seenAt=$seenAt)';
}

/// Pure decoder for Apple BLE manufacturer data (company ID 0x004C, 27 bytes),
/// mirroring legacy `BleBattery.handle`.
abstract final class BleBatteryDecoder {
  static const int manufacturerId = 0x004C;
  static const int expectedLength = 27;
  static const int minRssi = -75;
  static const int dedupWindowMs = 4000;

  /// Returns the new reading, or `null` when the advertisement is ignored
  /// (invalid data, weak signal, or suppressed by the 4 s stronger-RSSI rule).
  static BleReading? decode({
    required Uint8List? manufacturerData,
    required int rssi,
    required int nowMs,
    BleReading? previous,
  }) {
    final Uint8List? d = manufacturerData;
    if (d == null) {
      return null;
    }
    if (d.length != expectedLength || d[0] != 0x07) {
      return null;
    }
    if (rssi < minRssi) {
      return null;
    }
    if (previous != null &&
        nowMs - previous.seenAt < dedupWindowMs &&
        previous.rssi > rssi) {
      return null;
    }
    final bool flip = (((d[5] & 0xFF) >> 4) & 0x02) == 0;
    final int b6 = d[6] & 0xFF;
    final int b7 = d[7] & 0xFF;
    final int hi = b6 >> 4;
    final int lo = b6 & 0x0F;
    final int chg = b7 >> 4;
    return BleReading(
      left: _level(flip ? hi : lo),
      right: _level(flip ? lo : hi),
      caseBattery: _level(b7 & 0x0F),
      chargeL: (chg & (flip ? 2 : 1)) != 0,
      chargeR: (chg & (flip ? 1 : 2)) != 0,
      chargeCase: (chg & 4) != 0,
      rssi: rssi,
      seenAt: nowMs,
    );
  }

  static int? _level(int n) => (n >= 0 && n <= 10) ? n * 10 : null;
}
