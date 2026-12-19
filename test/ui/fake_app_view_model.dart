import 'package:podsbridge/core/aap/aap_protocol.dart';
import 'package:podsbridge/core/audio/effects.dart';
import 'package:podsbridge/core/gestures/gestures.dart';
import 'package:podsbridge/core/media/audio_quality.dart';
import 'package:podsbridge/core/media/now_playing.dart';
import 'package:podsbridge/core/storage/key_value_store.dart';
import 'package:podsbridge/core/store/pods_state.dart';
import 'package:flutter/material.dart';
import 'package:podsbridge/ui/app_view_model.dart';

/// Scriptable [AppViewModel] for widget tests.
///
/// Every action records a readable entry in [calls] (for example
/// `'setNoise:anc'`, `'rename:新名字'`, `'setAssist:55:60:70'`) so tests can
/// assert callbacks without a platform channel. Actions that would update
/// visible state in the real implementation also update [pods], [media] or
/// the effects snapshot here and call [emit].
class FakeAppViewModel extends AppViewModel {
  FakeAppViewModel({
    PodsUi? initialPods,
    NowPlaying? initialNowPlaying,
    bool listenerConnected = true,
    FxUi? initialFx,
    DeviceInfo? initialDeviceInfo,
    SelfCheckInfo? initialSelfCheck,
    List<BondedDeviceInfo>? initialBondedDevices,
    this.hasBluetoothPermission = true,
    this.isXiaomi = false,
    this.isHyperOs = false,
    this.hyperOsVersion,
    this.ignoringBatteryOptimizations = false,
    this.ringerActive = false,
    this.lastError,
    int? seedArgb,
    this.accentArgb,
    this.themeMode = ThemeMode.system,
    this.reduceMotion = false,
    this.appIconVariant = 'default',
    this.appIconResult = true,
    this.glassRefractionPercent = 100,
    this.liveGlassBackdrop = true,
    this.spatializerInfo = '可用：true　已开启：false　沉浸级别：0　头部追踪器：false',
    this.l2capCapabilityLabel = '未探测',
    this.nod,
    this.shake,
    this.learning,
    this.musicVolume = 7,
    this.musicVolumeMin = 0,
    this.musicVolumeMax = 15,
    this.musicVolumeFixed = false,
    AudioQualityInfo? audioQuality,
  })  : audioQuality = audioQuality ?? AudioQualityInfo.unknown,
        _initialSeedArgb = seedArgb,
        pods = PodsStore(store: InMemoryKeyValueStore()),
        media = MediaStore(),
        deviceInfo = initialDeviceInfo ?? defaultDeviceInfo,
        selfCheck = initialSelfCheck ?? defaultSelfCheck,
        bondedDevices = initialBondedDevices ?? const <BondedDeviceInfo>[],
        _fx = initialFx ?? defaultFx {
    pods.update((PodsUi _) => initialPods ?? const PodsUi());
    if (initialNowPlaying != null) {
      final NowPlaying nowPlaying = initialNowPlaying;
      media.update((NowPlaying _) => nowPlaying);
    }
    media.setListenerConnected(listenerConnected);
  }

  static const DeviceInfo defaultDeviceInfo = DeviceInfo(
    manufacturer: 'Xiaomi',
    model: 'Test Phone',
    androidRelease: '15',
    sdkInt: 35,
    securityPatch: '2025-01-01',
    display: 'TestDisplay',
  );

  static const SelfCheckInfo defaultSelfCheck = SelfCheckInfo(
    hiddenApi: true,
    ctor6: true,
    ctor8: true,
    l2capMethod: true,
  );

  static const FxUi defaultFx = FxUi(
    probed: true,
    enabled: false,
    freqsHz: <int>[60, 230, 910, 3600, 14000],
    minMb: -1500,
    maxMb: 1500,
    bands: <int>[0, 0, 0, 0, 0],
    bass: 0,
    virt: 0,
    sessions: 1,
    globalAttached: true,
    preset: '平直',
  );

  /// Recorded action names and arguments in call order.
  final List<String> calls = <String>[];

  @override
  final PodsStore pods;

  @override
  final MediaStore media;

  @override
  final DeviceInfo deviceInfo;

  @override
  final SelfCheckInfo selfCheck;

  @override
  final List<BondedDeviceInfo> bondedDevices;

  @override
  final bool isXiaomi;

  @override
  final bool isHyperOs;

  @override
  final String? hyperOsVersion;

  final int? _initialSeedArgb;

  @override
  int? get seedArgb => media.state.seedArgb ?? _initialSeedArgb;

  @override
  int? accentArgb;

  @override
  ThemeMode themeMode;

  @override
  bool reduceMotion;

  @override
  String appIconVariant;

  bool appIconResult;

  @override
  int glassRefractionPercent;

  @override
  bool liveGlassBackdrop;

  @override
  final String spatializerInfo;

  @override
  String l2capCapabilityLabel;

  @override
  bool hasBluetoothPermission;

  @override
  bool ignoringBatteryOptimizations;

  @override
  bool ringerActive;

  @override
  String? lastError;

  @override
  GestureProfile? nod;

  @override
  GestureProfile? shake;

  @override
  String? learning;

  @override
  int musicVolume;

  @override
  final int musicVolumeMin;

  @override
  final int musicVolumeMax;

  @override
  final bool musicVolumeFixed;

  @override
  AudioQualityInfo audioQuality;

  FxUi _fx;

  @override
  FxUi get fx => _fx;

  @override
  List<String> get presetNames => EffectsCore.presetNames;

  /// Notifies listeners and rebuilds the shell.
  void emit() {
    notifyListeners();
  }

  void resetCalls() {
    calls.clear();
  }

  List<String> callsStartingWith(String prefix) {
    return calls
        .where((String call) => call.startsWith(prefix))
        .toList(growable: false);
  }

  void setUi(PodsUi value) {
    pods.update((PodsUi _) => value);
    emit();
  }

  void setNowPlaying(NowPlaying value, {bool? listenerConnected}) {
    media.update((NowPlaying _) => value);
    if (listenerConnected != null) {
      media.setListenerConnected(listenerConnected);
    }
    emit();
  }

  void setFx(FxUi value) {
    _fx = value;
    emit();
  }

  void setLearning(String? kind) {
    learning = kind;
    emit();
  }

  // ---------------------------------------------------------------------------
  // Lifecycle and permissions
  // ---------------------------------------------------------------------------

  @override
  Future<void> initialize() {
    calls.add('initialize');
    return Future<void>.value();
  }

  @override
  Future<void> requestBluetoothPermissions() {
    calls.add('requestBluetoothPermissions');
    hasBluetoothPermission = true;
    emit();
    return Future<void>.value();
  }

  @override
  Future<void> requestNotificationPermissions() {
    calls.add('requestNotificationPermissions');
    return Future<void>.value();
  }

  @override
  Future<void> requestPhonePermissions() {
    calls.add('requestPhonePermissions');
    return Future<void>.value();
  }

  @override
  Future<void> refreshBondedDevices() {
    calls.add('refreshBondedDevices');
    return Future<void>.value();
  }

  // ---------------------------------------------------------------------------
  // Connection, ringer and device
  // ---------------------------------------------------------------------------

  @override
  Future<void> connectDevice(String address) {
    calls.add('connectDevice:$address');
    return Future<void>.value();
  }

  @override
  Future<void> disconnectDevice() {
    calls.add('disconnectDevice');
    return Future<void>.value();
  }

  @override
  Future<void> toggleRinger() {
    calls.add('toggleRinger');
    ringerActive = !ringerActive;
    emit();
    return Future<void>.value();
  }

  @override
  void setNoise(NoiseMode mode) {
    calls.add('setNoise:${mode.name}');
  }

  @override
  void setAdaptiveLevel(int level) {
    calls.add('setAdaptiveLevel:$level');
    pods.update((PodsUi it) => it.copyWith(adaptiveLevel: level));
    emit();
  }

  @override
  void setConvAware(bool on) {
    calls.add('setConvAware:$on');
    pods.update((PodsUi it) => it.copyWith(convAware: on));
    emit();
  }

  @override
  void setAssist(int amp, int tone, int balance) {
    calls.add('setAssist:$amp:$tone:$balance');
    pods.update(
      (PodsUi it) => it.copyWith(
        assistAmp: amp,
        assistTone: tone,
        assistBalance: balance,
      ),
    );
    emit();
  }

  @override
  void setClickHold(int index) {
    calls.add('setClickHold:$index');
    pods.update((PodsUi it) => it.copyWith(clickHold: index));
    emit();
  }

  @override
  void setHearingProtect(bool on) {
    calls.add('setHearingProtect:$on');
    pods.update((PodsUi it) => it.copyWith(hearingProtect: on));
    emit();
  }

  @override
  void setPpeCap(int level) {
    calls.add('setPpeCap:$level');
    pods.update((PodsUi it) => it.copyWith(ppeCap: level));
    emit();
  }

  @override
  void setHrm(bool on) {
    calls.add('setHrm:$on');
    pods.update((PodsUi it) => it.copyWith(hrm: on));
    emit();
  }

  void _applySetting(String call, PodsUi Function(PodsUi current) update) {
    calls.add(call);
    pods.setting(update);
    emit();
  }

  @override
  void setAutoPause(bool on) {
    _applySetting(
      'setAutoPause:$on',
      (PodsUi it) => it.copyWith(autoPause: on),
    );
  }

  @override
  void setPauseOnAnyRemoval(bool on) {
    _applySetting(
      'setPauseOnAnyRemoval:$on',
      (PodsUi it) => it.copyWith(pauseOnAnyRemoval: on),
    );
  }

  @override
  void setCaDuck(bool on) {
    _applySetting('setCaDuck:$on', (PodsUi it) => it.copyWith(caDuck: on));
  }

  @override
  void setSwapLeftRight(bool on) {
    _applySetting(
      'setSwapLeftRight:$on',
      (PodsUi it) => it.copyWith(swapLeftRight: on),
    );
  }

  @override
  Future<void> setStandby(bool on) {
    _applySetting('setStandby:$on', (PodsUi it) => it.copyWith(standby: on));
    return Future<void>.value();
  }

  @override
  void setBleFallback(bool on) {
    _applySetting(
      'setBleFallback:$on',
      (PodsUi it) => it.copyWith(bleFallback: on),
    );
  }

  @override
  Future<void> setGestureCalls(bool on) {
    _applySetting(
      'setGestureCalls:$on',
      (PodsUi it) => it.copyWith(gestureCalls: on),
    );
    if (on) {
      calls.add('requestPhonePermissions');
    }
    return Future<void>.value();
  }

  @override
  void rename(String name) {
    calls.add('rename:$name');
  }

  // ---------------------------------------------------------------------------
  // System audio effects and earbud EQ
  // ---------------------------------------------------------------------------

  @override
  void setFxEnabled(bool on) {
    calls.add('setFxEnabled:$on');
    _fx = _fx.copyWith(enabled: on);
    emit();
  }

  @override
  void setFxPreset(String name) {
    calls.add('setFxPreset:$name');
    _fx = _fx.copyWith(preset: name);
    emit();
  }

  @override
  void setFxBand(int index, int valueMb) {
    calls.add('setFxBand:$index:$valueMb');
    final List<int> bands = List<int>.of(_fx.bands);
    if (index >= 0 && index < bands.length) {
      bands[index] = valueMb;
    }
    _fx = _fx.copyWith(bands: bands, preset: '自定义');
    emit();
  }

  @override
  void setFxBass(int valueMb) {
    calls.add('setFxBass:$valueMb');
    _fx = _fx.copyWith(bass: valueMb);
    emit();
  }

  @override
  void setFxVirt(int valueMb) {
    calls.add('setFxVirt:$valueMb');
    _fx = _fx.copyWith(virt: valueMb);
    emit();
  }

  @override
  void setEq(bool on, int low, int mid, int high) {
    calls.add('setEq:$on:$low:$mid:$high');
    pods.update(
      (PodsUi it) => it.copyWith(
        eqOn: on,
        eqLow: low,
        eqMid: mid,
        eqHigh: high,
      ),
    );
    emit();
  }

  // ---------------------------------------------------------------------------
  // Head tracking, gestures and media
  // ---------------------------------------------------------------------------

  @override
  void setHeadTracking(bool on) {
    calls.add('setHeadTracking:$on');
    pods.update(
      (PodsUi it) => it.copyWith(
        headTracking: on,
        head: on ? null : it.head,
        headUpdatedAtMs: on ? null : it.headUpdatedAtMs,
      ),
    );
    emit();
  }

  @override
  void startGestureLearn(String kind) {
    calls.add('startGestureLearn:$kind');
    if (!pods.state.headTracking) {
      pods.update((PodsUi it) => it.copyWith(headTracking: true));
    }
    learning = kind;
    emit();
  }

  @override
  void clearGestures() {
    calls.add('clearGestures');
    nod = null;
    shake = null;
    emit();
  }

  @override
  void calibrateHeadMap() {
    calls.add('calibrateHeadMap');
  }

  @override
  void mediaToggle() {
    calls.add('mediaToggle');
  }

  @override
  void mediaNext() {
    calls.add('mediaNext');
  }

  @override
  void mediaPrev() {
    calls.add('mediaPrev');
  }

  @override
  Future<void> refreshMusicVolume() {
    calls.add('refreshMusicVolume');
    return Future<void>.value();
  }

  @override
  Future<void> setMusicVolume(int volume) {
    final int clamped = volume.clamp(musicVolumeMin, musicVolumeMax);
    calls.add('setMusicVolume:$clamped');
    musicVolume = clamped;
    emit();
    return Future<void>.value();
  }

  @override
  Future<void> refreshAudioQuality() {
    calls.add('refreshAudioQuality');
    return Future<void>.value();
  }

  // ---------------------------------------------------------------------------
  // Diagnostics and system integration
  // ---------------------------------------------------------------------------

  @override
  Future<void> requestShizukuPermission() {
    calls.add('requestShizukuPermission');
    return Future<void>.value();
  }

  @override
  Future<void> grantBluetoothViaShizuku() {
    calls.add('grantBluetoothViaShizuku');
    return Future<void>.value();
  }

  @override
  void resetShizukuCapability() {
    calls.add('resetShizukuCapability');
    l2capCapabilityLabel = '未探测';
    emit();
  }

  @override
  Future<String> buildDiagnosticReport() {
    final String report = 'PodsBridge 诊断报告\n'
        '${deviceInfo.summary}\n'
        '状态：${pods.state.status}\n\n'
        'FAKE_BLUETOOTH_PROBE\n\n'
        '${pods.state.logs.join('\n')}';
    return Future<String>.value(report);
  }

  @override
  Future<String> probeBluetooth() {
    calls.add('probeBluetooth');
    return Future<String>.value('FAKE_BLUETOOTH_PROBE');
  }

  @override
  Future<void> logProbeBluetooth() {
    calls.add('logProbeBluetooth');
    pods.log('FAKE_BLUETOOTH_PROBE');
    emit();
    return Future<void>.value();
  }

  @override
  Future<void> requestIgnoreBatteryOptimizations() {
    calls.add('requestIgnoreBatteryOptimizations');
    ignoringBatteryOptimizations = true;
    emit();
    return Future<void>.value();
  }

  @override
  Future<void> openNotificationListenerSettings() {
    calls.add('openNotificationListenerSettings');
    return Future<void>.value();
  }

  @override
  void openSoundSettings() {
    calls.add('openSoundSettings');
  }

  @override
  void openBluetoothSettings() {
    calls.add('openBluetoothSettings');
  }

  @override
  void openAutostartSettings() {
    calls.add('openAutostartSettings');
  }

  @override
  void openBatterySettings() {
    calls.add('openBatterySettings');
  }

  @override
  void openAppDetailsSettings() {
    calls.add('openAppDetailsSettings');
  }

  @override
  void clearLastError() {
    lastError = null;
    emit();
  }

  // ---------------------------------------------------------------------------
  // Personalization
  // ---------------------------------------------------------------------------

  @override
  Future<void> setAccentArgb(int? argb) {
    calls.add('setAccentArgb:${argb ?? 'follow'}');
    accentArgb = argb;
    emit();
    return Future<void>.value();
  }

  @override
  Future<void> setThemeMode(ThemeMode mode) {
    calls.add('setThemeMode:${mode.name}');
    themeMode = mode;
    emit();
    return Future<void>.value();
  }

  @override
  Future<void> setReduceMotion(bool on) {
    calls.add('setReduceMotion:$on');
    reduceMotion = on;
    emit();
    return Future<void>.value();
  }

  @override
  Future<bool> setAppIconVariant(String variant) {
    calls.add('setAppIconVariant:$variant');
    if (appIconResult) {
      appIconVariant = variant;
      emit();
    }
    return Future<bool>.value(appIconResult);
  }

  @override
  Future<void> setGlassRefractionPercent(int percent) {
    calls.add('setGlassRefractionPercent:$percent');
    glassRefractionPercent = percent.clamp(0, 150);
    emit();
    return Future<void>.value();
  }

  @override
  Future<void> setLiveGlassBackdrop(bool on) {
    calls.add('setLiveGlassBackdrop:$on');
    liveGlassBackdrop = on;
    emit();
    return Future<void>.value();
  }
}
