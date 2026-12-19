import 'dart:typed_data';

import '../core/media/audio_quality.dart';

/// Information about a bonded Bluetooth device.
/// Media stream volume state read from Android `AudioManager`.
class MusicVolumeInfo {
  const MusicVolumeInfo({
    required this.ok,
    required this.volume,
    required this.min,
    required this.max,
    required this.fixed,
  });

  static const MusicVolumeInfo fallback = MusicVolumeInfo(
    ok: false,
    volume: 0,
    min: 0,
    max: 15,
    fixed: false,
  );

  final bool ok;
  final int volume;
  final int min;
  final int max;
  final bool fixed;
}

class BondedDeviceInfo {
  const BondedDeviceInfo({
    required this.name,
    required this.address,
    required this.bonded,
  });

  final String name;
  final String address;
  final bool bonded;
}

/// Device / OS information surfaced in diagnostics and HyperOS guidance.
class DeviceInfo {
  const DeviceInfo({
    required this.manufacturer,
    required this.model,
    required this.androidRelease,
    required this.sdkInt,
    required this.securityPatch,
    required this.display,
    required this.isXiaomi,
    required this.isHyperOs,
    this.hyperOsVersion,
  });

  final String manufacturer;
  final String model;
  final String androidRelease;
  final int sdkInt;
  final String securityPatch;
  final String display;
  final bool isXiaomi;
  final bool isHyperOs;
  final String? hyperOsVersion;
}

class HyperOsStatus {
  const HyperOsStatus({
    required this.isXiaomi,
    required this.isHyperOs,
    required this.ignoringBatteryOptimizations,
    this.hyperOsVersion,
    this.autostartIntentAvailable = false,
  });

  final bool isXiaomi;
  final bool isHyperOs;
  final bool ignoringBatteryOptimizations;
  final String? hyperOsVersion;
  final bool autostartIntentAvailable;
}

class SelfCheckInfo {
  const SelfCheckInfo({
    required this.hiddenApi,
    required this.ctor6,
    required this.ctor8,
    required this.l2capMethod,
    required this.summary,
  });

  final bool hiddenApi;
  final bool ctor6;
  final bool ctor8;
  final bool l2capMethod;
  final String summary;
}

class FxProbeResult {
  const FxProbeResult({
    required this.ok,
    this.freqsHz = const <int>[],
    this.minMb = -1500,
    this.maxMb = 1500,
    this.error,
  });

  final bool ok;
  final List<int> freqsHz;
  final int minMb;
  final int maxMb;
  final String? error;
}

class FxApplyResult {
  const FxApplyResult({required this.sessions, this.globalAttached});

  final int sessions;
  final bool? globalAttached;
}

class LinkConnectResult {
  const LinkConnectResult({
    required this.ok,
    required this.transport,
    required this.verified,
    this.error,
  });

  final bool ok;

  /// One of: NONE, SHIZUKU, REFLECTION, BLE.
  final String transport;
  final bool verified;
  final String? error;
}

class GrantRuntimeResult {
  const GrantRuntimeResult({required this.failed, required this.stillMissing});

  final List<String> failed;
  final List<String> stillMissing;
}

class ServiceResult {
  const ServiceResult({required this.ok, this.error});

  final bool ok;
  final String? error;
}

class StandbyStartResult {
  const StandbyStartResult({
    required this.ok,
    this.error,
    this.address = '',
    this.systemConnected = false,
  });

  final bool ok;
  final String? error;
  final String address;
  final bool systemConnected;
}

/// Thin abstraction over the Android platform channel (`app.podsbridge/platform`
/// + event stream `app.podsbridge/events`). Implemented by
/// `AndroidPlatformService`; faked in tests.
abstract interface class PlatformService {
  Stream<Map<String, Object?>> get events;

  Future<Map<String, Object>> prefsGetAll();
  Future<void> prefsPut(String key, String kind, Object value);

  Future<DeviceInfo> deviceInfo();
  Future<Map<String, bool>> permissionsCheck(List<String> names);
  Future<Map<String, bool>> permissionsRequest(List<String> names);

  Future<List<BondedDeviceInfo>> bondedDevices();

  Future<LinkConnectResult> linkConnect(String address, int attempts);
  Future<void> linkSend(Uint8List bytes);
  Future<void> linkClose();
  Future<bool> linkIsConnected();
  Future<String> linkDiagnostics(String? address);
  Future<String> linkProbe();

  Future<SelfCheckInfo> selfCheck();
  Future<String> shizukuState();
  Future<bool> shizukuRequestPermission(int requestCode);
  Future<GrantRuntimeResult> shizukuGrantRuntime(List<String> permissions);
  Future<void> shizukuResetCapability();
  Future<String> privilegedProbe();
  Future<String> shizukuHardening();
  Future<void> shizukuWatch();

  Future<FxProbeResult> fxProbe();
  Future<FxApplyResult> fxApply({
    required bool enabled,
    required List<int> bands,
    required int minMb,
    required int maxMb,
    required int bass,
    required int virt,
  });

  Future<void> ringerStart(int seconds);
  Future<void> ringerStop();

  Future<void> bleStart();
  Future<void> bleStop();

  Future<void> mediaToggle();
  Future<void> mediaNext();
  Future<void> mediaPrev();

  Future<bool> audioDispatchMediaKey(String key);
  Future<bool> audioIsMusicActive();
  Future<int> audioGetMusicVolume();
  Future<int> audioGetMusicVolumeMax();
  Future<MusicVolumeInfo> audioGetMusicVolumeInfo();
  Future<void> audioSetMusicVolume(int volume);

  /// Reads the active playback/Bluetooth audio quality info. Never throws for
  /// missing permissions: returns an [AudioQualityInfo] with `ok=false` and a
  /// `reason` instead.
  Future<AudioQualityInfo> audioGetAudioQuality();

  /// Switches the Android launcher icon alias (`default`/`glass`/`wave`/`pods`).
  Future<bool> setAppIcon(String variant);

  Future<bool> callAccept();
  Future<bool> callEnd();
  Future<bool> telephonyStart();
  Future<bool> telephonyStop();

  Future<void> notifUpdate({
    required String title,
    required String text,
    required bool showActions,
  });

  Future<ServiceResult> serviceStartForeground();
  Future<ServiceResult> serviceStopForeground();
  Future<StandbyStartResult> serviceStartStandby();
  Future<ServiceResult> serviceStopStandby();

  Future<void> tileUpdate({required bool connected, String? subtitle});
  Future<bool> tileConsumePendingClick();

  Future<bool> openSettings(String target);
  Future<bool> isIgnoringBatteryOptimizations();
  Future<bool> requestIgnoreBatteryOptimizations();
  Future<HyperOsStatus> hyperOsStatus();
}
