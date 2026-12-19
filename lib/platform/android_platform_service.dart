import 'dart:async';

import 'package:flutter/services.dart';

import '../core/media/audio_quality.dart';
import 'platform_service.dart';

/// [PlatformService] backed by the Kotlin host (`PodsBridgeHost`).
///
/// Channel contract documented in `android/PLATFORM_CHANNEL.md`.
class AndroidPlatformService implements PlatformService {
  AndroidPlatformService({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
  })  : _method =
            methodChannel ?? const MethodChannel('app.podsbridge/platform'),
        _eventChannel =
            eventChannel ?? const EventChannel('app.podsbridge/events') {
    _events = _eventChannel
        .receiveBroadcastStream()
        .map(_mapFromPlatform)
        .asBroadcastStream();
  }

  final MethodChannel _method;
  final EventChannel _eventChannel;
  late final Stream<Map<String, Object?>> _events;

  @override
  Stream<Map<String, Object?>> get events => _events;

  Map<String, Object?> _mapFromPlatform(Object? raw) {
    if (raw is Map<Object?, Object?>) {
      return <String, Object?>{
        for (final MapEntry<Object?, Object?> entry in raw.entries)
          entry.key.toString(): _deepConvert(entry.value),
      };
    }
    return <String, Object?>{};
  }

  Object? _deepConvert(Object? value) {
    if (value is Map<Object?, Object?>) {
      return <String, Object?>{
        for (final MapEntry<Object?, Object?> entry in value.entries)
          entry.key.toString(): _deepConvert(entry.value),
      };
    }
    if (value is List<Object?>) {
      return <Object?>[for (final Object? item in value) _deepConvert(item)];
    }
    return value;
  }

  Future<Object?> _invoke(String method, [Map<String, Object?>? args]) {
    return _method.invokeMethod<Object?>(
      method,
      args == null ? null : Map<String, Object?>.of(args),
    );
  }

  Map<String, Object?> _asMap(Object? raw) {
    if (raw is Map<Object?, Object?>) {
      return _mapFromPlatform(raw);
    }
    return <String, Object?>{};
  }

  List<Object?> _asList(Object? raw) {
    if (raw is List<Object?>) {
      return raw;
    }
    if (raw is List<dynamic>) {
      return List<Object?>.from(raw);
    }
    return const <Object?>[];
  }

  List<int> _intList(Object? raw) {
    if (raw is Uint8List) {
      return raw.toList(growable: false);
    }
    if (raw is List<dynamic>) {
      return <int>[
        for (final Object? item in raw)
          if (item is num) item.toInt(),
      ];
    }
    return const <int>[];
  }

  String _string(Object? raw, [String fallback = '']) =>
      raw is String ? raw : fallback;

  int _int(Object? raw, [int fallback = 0]) =>
      raw is num ? raw.toInt() : fallback;

  bool _bool(Object? raw, [bool fallback = false]) =>
      raw is bool ? raw : fallback;

  String? _optString(Object? raw) {
    if (raw is String) {
      final String trimmed = raw.trim();
      return trimmed.isEmpty ? null : trimmed;
    }
    return null;
  }

  int? _optInt(Object? raw) {
    if (raw is num) {
      final int value = raw.toInt();
      return value > 0 ? value : null;
    }
    return null;
  }

  @override
  Future<Map<String, Object>> prefsGetAll() async {
    final Map<String, Object?> result = _asMap(await _invoke('prefsGetAll'));
    final Map<String, Object?> values = _asMap(result['values']);
    final Map<String, Object> out = <String, Object>{};
    for (final MapEntry<String, Object?> entry in values.entries) {
      final Object? value = entry.value;
      if (value is bool) {
        out[entry.key] = value;
      } else if (value is int) {
        out[entry.key] = value;
      } else if (value is String) {
        out[entry.key] = value;
      } else if (value is num) {
        out[entry.key] = value.toInt();
      } else if (value != null) {
        out[entry.key] = value.toString();
      }
    }
    return out;
  }

  @override
  Future<void> prefsPut(String key, String kind, Object value) async {
    await _invoke('prefsPut', <String, Object?>{
      'key': key,
      'kind': kind,
      'value': value,
    });
  }

  @override
  Future<DeviceInfo> deviceInfo() async {
    final Map<String, Object?> m = _asMap(await _invoke('deviceInfo'));
    return DeviceInfo(
      manufacturer: _string(m['manufacturer'], '未知'),
      model: _string(m['model'], '未知'),
      androidRelease: _string(m['androidRelease']),
      sdkInt: _int(m['sdkInt']),
      securityPatch: _string(m['securityPatch']),
      display: _string(m['display']),
      isXiaomi: _bool(m['isXiaomi']),
      isHyperOs: _bool(m['isHyperOs']),
      hyperOsVersion:
          m['hyperOsVersion'] is String ? m['hyperOsVersion']! as String : null,
    );
  }

  @override
  Future<Map<String, bool>> permissionsCheck(List<String> names) async {
    final Map<String, Object?> result = _asMap(
      await _invoke('permissionsCheck', <String, Object?>{'names': names}),
    );
    final Map<String, Object?> granted = _asMap(result['granted']);
    return <String, bool>{
      for (final String name in names) name: _bool(granted[name]),
    };
  }

  @override
  Future<Map<String, bool>> permissionsRequest(List<String> names) async {
    final Completer<Map<String, bool>> completer =
        Completer<Map<String, bool>>();
    late final StreamSubscription<Map<String, Object?>> sub;
    final Timer timer = Timer(const Duration(seconds: 90), () {
      if (!completer.isCompleted) {
        sub.cancel();
        completer.complete(<String, bool>{
          for (final String name in names) name: false,
        });
      }
    });
    sub = _events.listen((Map<String, Object?> event) {
      if (event['type'] != 'permissionResult' || completer.isCompleted) {
        return;
      }
      final Map<String, Object?> granted = _asMap(event['granted']);
      final Map<String, bool> result = <String, bool>{
        for (final String name in names)
          name: granted.containsKey(name) ? _bool(granted[name]) : false,
      };
      timer.cancel();
      sub.cancel();
      completer.complete(result);
    });
    try {
      await _invoke('permissionsRequest', <String, Object?>{'names': names});
    } on PlatformException {
      timer.cancel();
      await sub.cancel();
      rethrow;
    }
    return completer.future;
  }

  @override
  Future<List<BondedDeviceInfo>> bondedDevices() async {
    final Map<String, Object?> result = _asMap(await _invoke('bondedDevices'));
    final List<BondedDeviceInfo> devices = <BondedDeviceInfo>[];
    for (final Object? raw in _asList(result['devices'])) {
      final Map<String, Object?> d = _asMap(raw);
      devices.add(
        BondedDeviceInfo(
          name: _string(d['name'], '未知设备'),
          address: _string(d['address']),
          bonded: _bool(d['bonded'], true),
        ),
      );
    }
    return devices;
  }

  @override
  Future<LinkConnectResult> linkConnect(String address, int attempts) async {
    final Map<String, Object?> m = _asMap(
      await _invoke('linkConnect', <String, Object?>{
        'address': address,
        'attempts': attempts,
      }),
    );
    return LinkConnectResult(
      ok: _bool(m['ok']),
      transport: _string(m['transport'], 'NONE'),
      verified: _bool(m['verified']),
      error: m['error'] is String ? m['error']! as String : null,
    );
  }

  @override
  Future<void> linkSend(Uint8List bytes) async {
    await _invoke('linkSend', <String, Object?>{'bytes': bytes.toList()});
  }

  @override
  Future<void> linkClose() async {
    await _invoke('linkClose');
  }

  @override
  Future<bool> linkIsConnected() async =>
      _bool(await _invoke('linkIsConnected'));

  @override
  Future<String> linkDiagnostics(String? address) async {
    final Map<String, Object?> m = _asMap(
      await _invoke('linkDiagnostics', <String, Object?>{
        if (address != null) 'address': address,
      }),
    );
    return _string(m['text']);
  }

  @override
  Future<String> linkProbe() async {
    final Map<String, Object?> m = _asMap(await _invoke('linkProbe'));
    return _string(m['text']);
  }

  @override
  Future<SelfCheckInfo> selfCheck() async {
    final Map<String, Object?> m = _asMap(await _invoke('selfCheck'));
    return SelfCheckInfo(
      hiddenApi: _bool(m['hiddenApi']),
      ctor6: _bool(m['ctor6']),
      ctor8: _bool(m['ctor8']),
      l2capMethod: _bool(m['l2capMethod']),
      summary: _string(m['summary']),
    );
  }

  @override
  Future<String> shizukuState() async {
    final Map<String, Object?> m = _asMap(await _invoke('shizukuState'));
    return _string(m['label'], '未安装或未运行');
  }

  @override
  Future<bool> shizukuRequestPermission(int requestCode) async {
    try {
      return _bool(
        await _invoke('shizukuRequestPermission', <String, Object?>{
          'requestCode': requestCode,
        }),
      );
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<GrantRuntimeResult> shizukuGrantRuntime(
    List<String> permissions,
  ) async {
    final Map<String, Object?> m = _asMap(
      await _invoke('shizukuGrantRuntime', <String, Object?>{
        'perms': permissions,
      }),
    );
    return GrantRuntimeResult(
      failed: <String>[
        for (final Object? p in _asList(m['failed']))
          if (p is String) p,
      ],
      stillMissing: <String>[
        for (final Object? p in _asList(m['stillMissing']))
          if (p is String) p,
      ],
    );
  }

  @override
  Future<void> shizukuResetCapability() async {
    await _invoke('shizukuResetCapability');
  }

  @override
  Future<String> privilegedProbe() async {
    final Map<String, Object?> m = _asMap(
      await _invoke('privilegedProbe'),
    );
    return _string(m['text']);
  }

  @override
  Future<String> shizukuHardening() async {
    final Map<String, Object?> m = _asMap(
      await _invoke('shizukuHardening'),
    );
    return _string(m['output']);
  }

  @override
  Future<void> shizukuWatch() async {
    await _invoke('shizukuWatch');
  }

  @override
  Future<FxProbeResult> fxProbe() async {
    final Map<String, Object?> m = _asMap(await _invoke('fxProbe'));
    return FxProbeResult(
      ok: _bool(m['ok']),
      freqsHz: _intList(m['freqsHz']),
      minMb: _int(m['minMb'], -1500),
      maxMb: _int(m['maxMb'], 1500),
      error: m['error'] is String ? m['error']! as String : null,
    );
  }

  @override
  Future<FxApplyResult> fxApply({
    required bool enabled,
    required List<int> bands,
    required int minMb,
    required int maxMb,
    required int bass,
    required int virt,
  }) async {
    final Map<String, Object?> m = _asMap(
      await _invoke('fxApply', <String, Object?>{
        'enabled': enabled,
        'bands': bands,
        'minMb': minMb,
        'maxMb': maxMb,
        'bass': bass,
        'virt': virt,
      }),
    );
    return FxApplyResult(
      sessions: _int(m['sessions']),
      globalAttached:
          m['globalAttached'] is bool ? m['globalAttached']! as bool : null,
    );
  }

  @override
  Future<void> ringerStart(int seconds) async {
    await _invoke('ringerStart', <String, Object?>{'seconds': seconds});
  }

  @override
  Future<void> ringerStop() async {
    await _invoke('ringerStop');
  }

  @override
  Future<void> bleStart() async {
    await _invoke('bleStart');
  }

  @override
  Future<void> bleStop() async {
    await _invoke('bleStop');
  }

  @override
  Future<void> mediaToggle() async {
    await _invoke('mediaToggle');
  }

  @override
  Future<void> mediaNext() async {
    await _invoke('mediaNext');
  }

  @override
  Future<void> mediaPrev() async {
    await _invoke('mediaPrev');
  }

  @override
  Future<bool> audioDispatchMediaKey(String key) async => _bool(
      await _invoke('audioDispatchMediaKey', <String, Object?>{'key': key}));

  @override
  Future<bool> audioIsMusicActive() async =>
      _bool(await _invoke('audioIsMusicActive'));

  @override
  Future<int> audioGetMusicVolume() async =>
      _int(await _invoke('audioGetMusicVolume'));

  @override
  Future<int> audioGetMusicVolumeMax() async =>
      _int(await _invoke('audioGetMusicVolumeMax'));

  @override
  Future<MusicVolumeInfo> audioGetMusicVolumeInfo() async {
    final Map<String, Object?> map = _asMap(
      await _invoke('audioGetMusicVolumeInfo'),
    );
    return MusicVolumeInfo(
      ok: _bool(map['ok']),
      volume: _int(map['volume']),
      min: _int(map['min']),
      max: _int(map['max'], 15),
      fixed: _bool(map['fixed']),
    );
  }

  @override
  Future<bool> setAppIcon(String variant) async =>
      _bool(await _invoke('setAppIcon', <String, Object?>{'variant': variant}));

  @override
  Future<void> audioSetMusicVolume(int volume) async {
    await _invoke('audioSetMusicVolume', <String, Object?>{'volume': volume});
  }

  @override
  Future<AudioQualityInfo> audioGetAudioQuality() async {
    final Map<String, Object?> m = _asMap(
      await _invoke('audioGetAudioQuality'),
    );
    return AudioQualityInfo(
      ok: _bool(m['ok']),
      codec: _optString(m['codec']),
      sampleRateHz: _optInt(m['sampleRateHz']),
      bitsPerSample: _optInt(m['bitsPerSample']),
      bitrateKbps: _optInt(m['bitrateKbps']),
      channelCount: _optInt(m['channelCount']),
      outputType: _optString(m['outputType']),
      outputName: _optString(m['outputName']),
      source: _optString(m['source']),
      reason: _optString(m['reason']),
    );
  }

  @override
  Future<bool> callAccept() async => _bool(await _invoke('callAccept'));

  @override
  Future<bool> callEnd() async => _bool(await _invoke('callEnd'));

  @override
  Future<bool> telephonyStart() async => _bool(await _invoke('telephonyStart'));

  @override
  Future<bool> telephonyStop() async => _bool(await _invoke('telephonyStop'));

  @override
  Future<void> notifUpdate({
    required String title,
    required String text,
    required bool showActions,
  }) async {
    await _invoke('notifUpdate', <String, Object?>{
      'title': title,
      'text': text,
      'showActions': showActions,
    });
  }

  ServiceResult _serviceResult(Map<String, Object?> m) => ServiceResult(
        ok: _bool(m['ok']),
        error: m['error'] is String ? m['error']! as String : null,
      );

  @override
  Future<ServiceResult> serviceStartForeground() async =>
      _serviceResult(_asMap(await _invoke('serviceStartForeground')));

  @override
  Future<ServiceResult> serviceStopForeground() async =>
      _serviceResult(_asMap(await _invoke('serviceStopForeground')));

  @override
  Future<StandbyStartResult> serviceStartStandby() async {
    final Map<String, Object?> m = _asMap(
      await _invoke('serviceStartStandby'),
    );
    return StandbyStartResult(
      ok: _bool(m['ok']),
      error: m['error'] is String ? m['error']! as String : null,
      address: _string(m['address']),
      systemConnected: _bool(m['systemConnected']),
    );
  }

  @override
  Future<ServiceResult> serviceStopStandby() async =>
      _serviceResult(_asMap(await _invoke('serviceStopStandby')));

  @override
  Future<void> tileUpdate({required bool connected, String? subtitle}) async {
    await _invoke('tileUpdate', <String, Object?>{
      'connected': connected,
      if (subtitle != null) 'subtitle': subtitle,
    });
  }

  @override
  Future<bool> tileConsumePendingClick() async =>
      _bool(await _invoke('tileConsumePendingClick'));

  Future<ServiceResult> _settingsResult(Future<Object?> call) async =>
      _serviceResult(_asMap(await call));

  @override
  Future<bool> openSettings(String target) async {
    final ServiceResult result = await _settingsResult(
      _invoke('openSettings', <String, Object?>{'target': target}),
    );
    return result.ok;
  }

  @override
  Future<bool> isIgnoringBatteryOptimizations() async =>
      _bool(await _invoke('isIgnoringBatteryOptimizations'));

  @override
  Future<bool> requestIgnoreBatteryOptimizations() async {
    final ServiceResult result = await _settingsResult(
      _invoke('requestIgnoreBatteryOptimizations'),
    );
    return result.ok;
  }

  @override
  Future<HyperOsStatus> hyperOsStatus() async {
    final Map<String, Object?> m = _asMap(await _invoke('hyperOsStatus'));
    return HyperOsStatus(
      isXiaomi: _bool(m['isXiaomi']),
      isHyperOs: _bool(m['isHyperOs']),
      ignoringBatteryOptimizations: _bool(m['ignoringBatteryOptimizations']),
      hyperOsVersion:
          m['hyperOsVersion'] is String ? m['hyperOsVersion']! as String : null,
      autostartIntentAvailable: _bool(m['autostartIntentAvailable']),
    );
  }
}
