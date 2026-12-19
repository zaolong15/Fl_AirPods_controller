import 'dart:typed_data';

import 'package:podsbridge/core/ble/ble_battery.dart';

import 'aap_json.dart';
import 'registry.dart';

void registerBleAdapters(DiffAdapterRegistry registry) {
  registry.register('ble.scenario', handleBleScenario);
}

Map<String, Object?>? _bleSnapshot(BleReading? r) {
  if (r == null) {
    return null;
  }
  return <String, Object?>{
    'left': r.left,
    'right': r.right,
    'case': r.caseBattery,
    'chargeL': r.chargeL,
    'chargeR': r.chargeR,
    'chargeCase': r.chargeCase,
    'rssi': r.rssi,
  };
}

JsonMap handleBleScenario(JsonMap input, JsonMap prefs) {
  final bool hasFake = input['fake'] is Map<String, dynamic>;
  final Map<String, dynamic>? fake =
      hasFake ? input['fake']! as Map<String, dynamic> : null;
  bool failStart = fake != null && fake['startFails'] is bool
      ? fake['startFails']! as bool
      : false;
  bool failStop = fake != null && fake['stopFails'] is bool
      ? fake['stopFails']! as bool
      : false;
  bool active = false;
  bool cbActive = false;
  BleReading? ble;
  final List<String> logs = <String>[];
  final List<Object?> snapshots = <Object?>[];

  final Object? rawSteps = input['steps'];
  if (rawSteps is List<dynamic>) {
    for (final Object? rawStep in rawSteps) {
      final Map<String, dynamic> step = rawStep! as Map<String, dynamic>;
      final String op = step['op']! as String;
      switch (op) {
        case 'start':
          if (!cbActive) {
            if (failStart) {
              logs.add('BLE 扫描无法启动: fake scan start failure');
            } else {
              cbActive = true;
              active = true;
            }
          }
        case 'stop':
          if (cbActive) {
            if (!failStop) {
              active = false;
            }
            cbActive = false;
          }
        case 'result':
          if (cbActive) {
            final Object? rawData = step['data'];
            final Object? rawManufacturerId = step['manufacturerId'];
            final int manufacturerId =
                rawManufacturerId is num ? rawManufacturerId.toInt() : 0x004C;
            final Uint8List? data = rawData == null || manufacturerId != 0x004C
                ? null
                : bytesFromJson(rawData);
            final int rssi = step['rssi']! as int;
            final int nowMs = DateTime.now().millisecondsSinceEpoch;
            final BleReading? next = BleBatteryDecoder.decode(
              manufacturerData: data,
              rssi: rssi,
              nowMs: nowMs,
              previous: ble,
            );
            if (next != null) {
              ble = next;
            }
          }
        case 'failed':
          if (cbActive) {
            final int code = step['code']! as int;
            logs.add('BLE 扫描失败: $code');
            active = false;
          }
        case 'ageBle':
          final int delta = step['deltaMs']! as int;
          final BleReading? cur = ble;
          if (cur != null) {
            ble = cur.copyWith(
              seenAt: DateTime.now().millisecondsSinceEpoch - delta,
            );
          }
        case 'stopScanFail':
          failStop = step['on'] is bool ? step['on']! as bool : true;
        case 'startFail':
          failStart = step['on'] is bool ? step['on']! as bool : true;
        default:
          throw ArgumentError('unknown ble op: $op');
      }
      snapshots.add(_bleSnapshot(ble));
    }
  }
  return <String, Object?>{
    'snapshots': snapshots,
    'ble': _bleSnapshot(ble),
    'logs': logs,
    'scanActive': active,
  };
}
