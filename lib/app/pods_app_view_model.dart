import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart' show ThemeMode;

import '../core/aap/aap_protocol.dart';
import '../core/aap/head_codec.dart';
import '../core/aap/proto_reader.dart';
import '../core/audio/effects.dart';
import '../core/ble/ble_battery.dart';
import '../core/clock.dart';
import '../core/gestures/gestures.dart';
import '../core/media/audio_quality.dart';
import '../core/media/now_playing.dart';
import '../core/service/pods_engine.dart';
import '../core/storage/platform_key_value_store.dart';
import '../core/store/pods_state.dart';
import '../platform/platform_service.dart' as ps;
import '../ui/app_view_model.dart' as ui;
import 'platform_effects_backend.dart';

void _ignoreFuture(Future<dynamic> future) {
  unawaited(
    future.then<void>(
      (dynamic _) {},
      onError: (Object _, StackTrace __) {},
    ),
  );
}

Transport _transportFromName(String name) {
  switch (name) {
    case 'SHIZUKU':
      return Transport.shizuku;
    case 'REFLECTION':
      return Transport.reflection;
    case 'BLE':
      return Transport.ble;
    default:
      return Transport.none;
  }
}

/// Concrete [ui.AppViewModel] wiring the migrated pure-Dart cores to the
/// Android platform channel.
class PodsAppViewModel extends ui.AppViewModel {
  PodsAppViewModel(this._platform, {ClockMs? clock})
      : _nowMs = clock ?? systemClockMs {
    _prefs = PlatformBackedKeyValueStore(
      initialValues: const <String, Object>{},
      onPut: _handlePrefPut,
    );
    _pods = PodsStore(store: _prefs, clock: _nowMs);
    _media = MediaStore();
    _gestures = Gestures(store: _prefs, log: (String m) => _pods.log(m));
    _effectsBackend = PlatformEffectsBackend(_platform);
    _effects = EffectsCore(
      store: _prefs,
      log: (String m) => _pods.log(m),
      backend: _effectsBackend,
    );
    _aap = Aap(HeadCodec(_prefs));
    _link = _VmLink(_platform);
    _controller = PodsController(store: _pods, link: _link);
    _ports = _VmPlatformPorts(this);
    _engine = PodsServiceEngine(
      store: _pods,
      controller: _controller,
      gestures: _gestures,
      effects: _effects,
      link: _link,
      platform: _ports,
      clock: _nowMs,
    );
    _pods.addListener(_onCoreChanged);
    _media.addListener(_onCoreChanged);
    _eventsSub = _platform.events.listen(
      _onEvent,
      onError: (Object error, StackTrace _) {
        _pods.log('原生事件错误: $error');
      },
    );
  }

  final ps.PlatformService _platform;
  final ClockMs _nowMs;

  late final PlatformBackedKeyValueStore _prefs;
  late final PodsStore _pods;
  late final MediaStore _media;
  late final Gestures _gestures;
  late final PlatformEffectsBackend _effectsBackend;
  late final EffectsCore _effects;
  late final Aap _aap;
  late final _VmLink _link;
  late final PodsController _controller;
  late final _VmPlatformPorts _ports;
  late final PodsServiceEngine _engine;
  late final StreamSubscription<Map<String, Object?>> _eventsSub;

  bool _initStarted = false;
  bool _disposed = false;
  String? _lastError;
  String _shizukuLabel = '未检测';
  String? _lastShizukuState;
  bool _ringing = false;
  bool _musicActive = false;
  int _musicVolume = 0;
  int _musicVolumeMin = 0;
  int _musicVolumeMax = 15;
  bool _musicVolumeFixed = false;
  AudioQualityInfo _audioQuality = AudioQualityInfo.unknown;
  int? _accentArgb;
  ThemeMode _themeMode = ThemeMode.system;
  bool _reduceMotion = false;
  String _appIconVariant = 'default';
  int _glassRefractionPercent = 100;
  bool _liveGlassBackdrop = true;
  bool _personalizationLoaded = false;
  bool _ringerActive = false;
  Timer? _ringerTimer;
  Timer? _tileTimer;
  bool _aclEnabled = false;
  Future<ps.StandbyStartResult>? _standbyStartFuture;
  int _sdkInt = 0;
  bool _isXiaomi = false;
  bool _isHyperOs = false;
  String? _hyperOsVersion;
  bool _ignoringBatteryOptimizations = false;
  bool _autostartIntentAvailable = false;
  Map<String, bool> _permissions = <String, bool>{};
  List<ui.BondedDeviceInfo> _bondedDevices = <ui.BondedDeviceInfo>[];
  final Map<String, String> _bondedNames = <String, String>{};
  ui.DeviceInfo _deviceInfo = const ui.DeviceInfo(
    manufacturer: '',
    model: '',
    androidRelease: '',
    sdkInt: 0,
    securityPatch: '',
    display: '',
  );
  ui.SelfCheckInfo _selfCheck = const ui.SelfCheckInfo(
    hiddenApi: false,
    ctor6: false,
    ctor8: false,
    l2capMethod: false,
  );
  final String _spatializerInfo = '空间音频状态由 Android 系统控制，请前往系统声音设置查看';
  bool? _lastTileConnected;
  String? _lastTileSubtitle;

  static const String _permConnect = 'android.permission.BLUETOOTH_CONNECT';
  static const String _permScan = 'android.permission.BLUETOOTH_SCAN';
  static const String _permPostNotifications =
      'android.permission.POST_NOTIFICATIONS';
  static const String _permReadPhoneState =
      'android.permission.READ_PHONE_STATE';
  static const String _permAnswerCalls =
      'android.permission.ANSWER_PHONE_CALLS';

  // ---------------------------------------------------------------------------
  // State getters
  // ---------------------------------------------------------------------------

  @override
  PodsStore get pods => _pods;

  @override
  MediaStore get media => _media;

  @override
  FxUi get fx => _effects.ui;

  @override
  List<String> get presetNames => EffectsCore.presetNames;

  @override
  GestureProfile? get nod => _gestures.nod;

  @override
  GestureProfile? get shake => _gestures.shake;

  @override
  String? get learning => _gestures.learning;

  @override
  bool get hasBluetoothPermission {
    final bool connect = _permissions[_permConnect] == true;
    if (!connect) {
      return false;
    }
    return _sdkInt < 31 || _permissions[_permScan] == true;
  }

  bool get _hasAnswerCallPermission => _permissions[_permAnswerCalls] == true;

  bool get _hasReadPhoneStatePermission =>
      _permissions[_permReadPhoneState] == true;

  @override
  bool get isXiaomi => _isXiaomi;

  @override
  bool get isHyperOs => _isHyperOs;

  @override
  String? get hyperOsVersion => _hyperOsVersion;

  @override
  bool get ignoringBatteryOptimizations => _ignoringBatteryOptimizations;

  bool get autostartIntentAvailable => _autostartIntentAvailable;

  @override
  ui.DeviceInfo get deviceInfo => _deviceInfo;

  @override
  ui.SelfCheckInfo get selfCheck => _selfCheck;

  @override
  List<ui.BondedDeviceInfo> get bondedDevices => _bondedDevices;

  @override
  bool get ringerActive => _ringerActive;

  @override
  String? get lastError => _lastError;

  @override
  int? get seedArgb => _media.state.seedArgb;

  @override
  int? get accentArgb => _accentArgb;

  @override
  ThemeMode get themeMode => _themeMode;

  @override
  bool get reduceMotion => _reduceMotion;

  @override
  String get appIconVariant => _appIconVariant;

  static String _hexFromArgb(int argb) {
    final int rgb = argb & 0x00FFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  static int? _argbFromHex(String raw) {
    String text = raw.trim();
    if (text.startsWith('#')) text = text.substring(1);
    if (text.length == 6) text = 'FF$text';
    if (!RegExp(r'^[0-9a-fA-F]{8}$').hasMatch(text)) return null;
    return int.parse(text, radix: 16) & 0xFFFFFFFF;
  }

  void _loadPersonalization() {
    // Accent is persisted as `#RRGGBB` string: unsigned ARGB ints exceed
    // Kotlin's signed Int and would be narrowed by the platform prefs bridge.
    int? accent = _argbFromHex(_prefs.getString('accent_hex', ''));
    if (accent == null) {
      final int legacy = _prefs.getInt('accent_argb', 0);
      if (legacy != 0) accent = legacy & 0xFFFFFFFF;
    }
    _accentArgb = accent;
    _themeMode = switch (_prefs.getString('theme_mode', 'system')) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    _reduceMotion = _prefs.getBool('reduce_motion', false);
    _appIconVariant = _prefs.getString('app_icon', 'default');
    _glassRefractionPercent =
        _prefs.getInt('glass_refraction', 100).clamp(0, 150);
    _liveGlassBackdrop = _prefs.getBool('glass_live', true);
    _personalizationLoaded = true;
  }

  @override
  int get glassRefractionPercent => _glassRefractionPercent;

  @override
  bool get liveGlassBackdrop => _liveGlassBackdrop;

  @override
  Future<void> setAccentArgb(int? argb) async {
    final int? normalized =
        argb == null ? null : (0xFF000000 | (argb & 0x00FFFFFF));
    _accentArgb = normalized;
    _prefs.putString(
      'accent_hex',
      normalized == null ? '' : _hexFromArgb(normalized),
    );
    if (!_disposed) notifyListeners();
  }

  @override
  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    _prefs.putString(
      'theme_mode',
      switch (mode) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
      },
    );
    if (!_disposed) notifyListeners();
  }

  @override
  Future<void> setReduceMotion(bool on) async {
    _reduceMotion = on;
    _prefs.putBool('reduce_motion', on);
    if (!_disposed) notifyListeners();
  }

  @override
  Future<void> setGlassRefractionPercent(int percent) async {
    _glassRefractionPercent = percent.clamp(0, 150);
    _prefs.putInt('glass_refraction', _glassRefractionPercent);
    if (!_disposed) notifyListeners();
  }

  @override
  Future<void> setLiveGlassBackdrop(bool on) async {
    _liveGlassBackdrop = on;
    _prefs.putBool('glass_live', on);
    if (!_disposed) notifyListeners();
  }

  @override
  Future<bool> setAppIconVariant(String variant) async {
    final String safe =
        const <String>{'default', 'glass', 'wave', 'pods'}.contains(variant)
            ? variant
            : 'default';
    bool ok = false;
    try {
      ok = await _platform.setAppIcon(safe);
    } on Object catch (error) {
      _setError('切换应用图标失败：$error');
    }
    if (!ok) {
      if (_lastError == null) _setError('切换应用图标失败');
      if (!_disposed) notifyListeners();
      return false;
    }
    _appIconVariant = safe;
    _prefs.putString('app_icon', safe);
    if (!_disposed) notifyListeners();
    return true;
  }

  @override
  String get spatializerInfo => _spatializerInfo;

  @override
  String get l2capCapabilityLabel {
    final int cached = _prefs.getInt('shizuku_l2cap', -1);
    if (cached == 1) {
      return '可用（已验证）';
    }
    if (cached == 0) {
      return '不可用（已回退）';
    }
    return '未探测';
  }

  // ---------------------------------------------------------------------------
  // Lifecycle and permissions
  // ---------------------------------------------------------------------------

  /// Loads persisted personalisation before the first frame (called from
  /// `main()` so the saved accent/theme applies without a flash).
  Future<void> preloadPersonalization() async {
    if (_personalizationLoaded) return;
    try {
      final Map<String, Object> values = await _platform.prefsGetAll();
      _prefs.loadValues(values);
      _loadPersonalization();
    } on Object {
      // Non-fatal: defaults stay.
    }
  }

  @override
  Future<void> initialize() async {
    if (_initStarted) {
      return;
    }
    _initStarted = true;
    try {
      final Map<String, Object> values = await _platform.prefsGetAll();
      _prefs.loadValues(values);
      if (!_personalizationLoaded) _loadPersonalization();
      _pods.load();
      _gestures.load();
      _effects.load();

      final ps.DeviceInfo info = await _platform.deviceInfo();
      _sdkInt = info.sdkInt;
      _isXiaomi = info.isXiaomi;
      _isHyperOs = info.isHyperOs;
      _hyperOsVersion = info.hyperOsVersion;
      _deviceInfo = ui.DeviceInfo(
        manufacturer: info.manufacturer,
        model: info.model,
        androidRelease: info.androidRelease,
        sdkInt: info.sdkInt,
        securityPatch: info.securityPatch,
        display: info.display,
      );

      await _refreshPermissions();
      final ps.SelfCheckInfo check = await _platform.selfCheck();
      _selfCheck = ui.SelfCheckInfo(
        hiddenApi: check.hiddenApi,
        ctor6: check.ctor6,
        ctor8: check.ctor8,
        l2capMethod: check.l2capMethod,
      );
      await _refreshHyperOsStatus(notify: false);
      _shizukuLabel = await _platform.shizukuState();

      final ps.FxProbeResult probe = await _platform.fxProbe();
      _effectsBackend.setProbeResult(
        probe.ok
            ? ProbeOutcome.success(
                EffectSpec(
                  freqsHz: probe.freqsHz,
                  minMb: probe.minMb,
                  maxMb: probe.maxMb,
                ),
              )
            : ProbeOutcome.failure(probe.error ?? '均衡器不可用'),
      );
      _engine.onCreate();
      await _platform.shizukuWatch();
      await _platform.telephonyStart();
      await _refreshAudio();
      await refreshAudioQuality();
      await refreshBondedDevices();
      _ignoreFuture(_platform.serviceStartForeground());
      if (await _platform.tileConsumePendingClick()) {
        _controller.cycleNoise();
        _scheduleTileRefresh();
      }
      await _syncPrefsFromNative();
      if (_sdkInt >= 33 && _permissions[_permPostNotifications] != true) {
        Future<void>.delayed(const Duration(milliseconds: 600), () {
          if (!_disposed &&
              _sdkInt >= 33 &&
              _permissions[_permPostNotifications] != true) {
            unawaited(requestNotificationPermissions());
          }
        });
      }
      _syncTile(force: true);
    } on Object catch (error) {
      _setError('初始化失败：$error');
    }
    if (!_disposed) {
      notifyListeners();
    }
  }

  Future<void> _refreshPermissions() async {
    final List<String> names = <String>[
      _permConnect,
      _permScan,
      if (_sdkInt >= 33) _permPostNotifications,
      _permReadPhoneState,
      _permAnswerCalls,
    ];
    try {
      _permissions = await _platform.permissionsCheck(names);
    } on Object {
      // Keep previous cache on platform failure.
    }
  }

  Future<void> _hardenStandbyWithShizuku() async {
    if (_shizukuLabel != '已授权') {
      return;
    }
    try {
      final String output = await _platform.shizukuHardening();
      if (output.isNotEmpty) {
        _pods.log('Shizuku 待命加固：$output');
      }
    } on Object catch (error) {
      _pods.log('Shizuku 待命加固失败：$error');
    }
  }

  Future<void> _refreshHyperOsStatus({bool notify = true}) async {
    try {
      final ps.HyperOsStatus status = await _platform.hyperOsStatus();
      _isXiaomi = status.isXiaomi || _isXiaomi;
      _isHyperOs = status.isHyperOs || _isHyperOs;
      _hyperOsVersion = status.hyperOsVersion ?? _hyperOsVersion;
      _ignoringBatteryOptimizations = status.ignoringBatteryOptimizations;
      _autostartIntentAvailable = status.autostartIntentAvailable;
      if (notify && !_disposed) {
        notifyListeners();
      }
    } on Object {
      // Non-fatal: keep defaults.
    }
  }

  Future<void> _refreshAudio() async {
    try {
      _musicActive = await _platform.audioIsMusicActive();
      final ps.MusicVolumeInfo info = await _platform.audioGetMusicVolumeInfo();
      if (info.ok) {
        _applyVolumeInfo(info);
      } else {
        _musicVolume = await _platform.audioGetMusicVolume();
        _musicVolumeMax = await _platform.audioGetMusicVolumeMax();
      }
    } on Object {
      // Non-fatal.
    }
  }

  @override
  Future<void> requestBluetoothPermissions() async {
    try {
      final Map<String, bool> granted = await _platform.permissionsRequest(
        <String>[_permConnect, _permScan],
      );
      _permissions = <String, bool>{..._permissions, ...granted};
      if (hasBluetoothPermission) {
        await refreshBondedDevices();
        _ignoreFuture(_platform.serviceStartForeground());
      }
    } on Object catch (error) {
      _setError('请求蓝牙权限失败：$error');
    }
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  Future<void> requestNotificationPermissions() async {
    if (_sdkInt >= 33) {
      try {
        final Map<String, bool> granted = await _platform.permissionsRequest(
          <String>[_permPostNotifications],
        );
        _permissions = <String, bool>{..._permissions, ...granted};
      } on Object catch (error) {
        _setError('请求通知权限失败：$error');
      }
    }
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  Future<void> requestPhonePermissions() async {
    try {
      final Map<String, bool> granted = await _platform.permissionsRequest(
        <String>[_permReadPhoneState, _permAnswerCalls],
      );
      _permissions = <String, bool>{..._permissions, ...granted};
      if (_hasReadPhoneStatePermission) {
        await _platform.telephonyStart();
      }
    } on Object catch (error) {
      _setError('请求电话权限失败：$error');
    }
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  Future<void> refreshBondedDevices() async {
    try {
      final List<ps.BondedDeviceInfo> devices = await _platform.bondedDevices();
      _bondedDevices = <ui.BondedDeviceInfo>[
        for (final ps.BondedDeviceInfo device in devices)
          ui.BondedDeviceInfo(name: device.name, address: device.address),
      ];
      for (final ps.BondedDeviceInfo device in devices) {
        _bondedNames[device.address] = device.name;
      }
    } on Object {
      _bondedDevices = <ui.BondedDeviceInfo>[];
    }
    if (!_disposed) {
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // Connection, ringer, device
  // ---------------------------------------------------------------------------

  @override
  Future<void> connectDevice(String address) async {
    await initialize();
    await refreshBondedDevices();
    await _engine.connect(address, attempts: 1);
    await _syncPrefsFromNative();
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  Future<void> disconnectDevice() async {
    _engine.disconnect();
    await _syncPrefsFromNative();
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  Future<void> toggleRinger() async {
    if (_ringerActive) {
      _ringerTimer?.cancel();
      _ringerTimer = null;
      _ringerActive = false;
      try {
        await _platform.ringerStop();
      } on Object catch (error) {
        _setError('停止响铃失败：$error');
      }
    } else {
      try {
        await _platform.ringerStart(12);
        _ringerActive = true;
        _ringerTimer?.cancel();
        _ringerTimer = Timer(const Duration(seconds: 12), () {
          _ringerActive = false;
          if (!_disposed) {
            notifyListeners();
          }
        });
      } on Object catch (error) {
        _setError('开始响铃失败：$error');
      }
    }
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void setNoise(NoiseMode mode) => _controller.setNoise(mode);

  @override
  void setAdaptiveLevel(int level) => _controller.setAdaptiveLevel(level);

  @override
  void setConvAware(bool on) => _controller.setConvAware(on);

  @override
  void setAssist(int amp, int tone, int balance) =>
      _controller.setAssist(amp, tone, balance);

  @override
  void setClickHold(int index) => _controller.setClickHold(index);

  @override
  void setHearingProtect(bool on) => _controller.setHearingProtect(on);

  @override
  void setPpeCap(int level) => _controller.setPpeCap(level);

  @override
  void setHrm(bool on) => _controller.setHrm(on);

  @override
  void setAutoPause(bool on) =>
      _pods.setting((PodsUi it) => it.copyWith(autoPause: on));

  @override
  void setPauseOnAnyRemoval(bool on) =>
      _pods.setting((PodsUi it) => it.copyWith(pauseOnAnyRemoval: on));

  @override
  void setCaDuck(bool on) =>
      _pods.setting((PodsUi it) => it.copyWith(caDuck: on));

  @override
  void setSwapLeftRight(bool on) =>
      _pods.setting((PodsUi it) => it.copyWith(swapLeftRight: on));

  @override
  Future<void> setStandby(bool on) async {
    await initialize();
    if (on) {
      await _engine.enterStandby();
      await _hardenStandbyWithShizuku();
    } else {
      await _engine.stopStandby();
    }
    await _syncPrefsFromNative();
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void setBleFallback(bool on) {
    _pods.setting((PodsUi it) => it.copyWith(bleFallback: on));
    unawaited(_engine.updateScan());
  }

  @override
  Future<void> setGestureCalls(bool on) async {
    _pods.setting((PodsUi it) => it.copyWith(gestureCalls: on));
    if (on) {
      await requestPhonePermissions();
    }
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void rename(String name) => _controller.rename(name);

  // ---------------------------------------------------------------------------
  // System audio effects and earbud EQ
  // ---------------------------------------------------------------------------

  @override
  void setFxEnabled(bool on) {
    _effects.setEnabled(on);
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void setFxPreset(String name) {
    _effects.setPreset(name);
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void setFxBand(int index, int valueMb) {
    _effects.setBand(index, valueMb);
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void setFxBass(int valueMb) {
    _effects.setBass(valueMb);
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void setFxVirt(int valueMb) {
    _effects.setVirt(valueMb);
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void setEq(bool on, int low, int mid, int high) =>
      _controller.setEq(on, low, mid, high);

  // ---------------------------------------------------------------------------
  // Head tracking, gestures and media
  // ---------------------------------------------------------------------------

  @override
  void setHeadTracking(bool on) => _controller.headTracking(on);

  @override
  void startGestureLearn(String kind) {
    if (!_pods.state.headTracking) {
      _controller.headTracking(true);
    }
    _gestures.startLearn(kind, _nowMs());
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void clearGestures() {
    _gestures.clear();
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void calibrateHeadMap() {
    final List<ProtoField>? fields = Aap.parseHeadFields(_pods.state.headRaw);
    final FieldMap? map =
        fields == null ? null : HeadCodec(_prefs).calibrate(fields);
    _pods.log(
      map == null
          ? '字段校准失败：这一帧解不出 3 个以上数值字段'
          : '已固化头部字段映射 ${map.encode()}（o1,o2,o3,ax,ay）',
    );
  }

  @override
  void mediaToggle() => _ignoreFuture(_platform.mediaToggle());

  @override
  void mediaNext() => _ignoreFuture(_platform.mediaNext());

  @override
  void mediaPrev() => _ignoreFuture(_platform.mediaPrev());

  // ---------------------------------------------------------------------------
  // Diagnostics and system integration
  // ---------------------------------------------------------------------------

  @override
  Future<void> requestShizukuPermission() async {
    bool ok = false;
    try {
      ok = await _platform.shizukuRequestPermission(1001);
    } on Object {
      ok = false;
    }
    _shizukuLabel = await _platform.shizukuState();
    _pods.update((PodsUi it) => it.copyWith(shizuku: _shizukuLabel));
    _pods.log(ok ? 'Shizuku 授权成功' : 'Shizuku 授权未通过');
    if (ok && _pods.state.standby) {
      await _hardenStandbyWithShizuku();
    }
    await _syncPrefsFromNative();
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  int get musicVolume => _musicVolume.clamp(musicVolumeMin, musicVolumeMax);

  @override
  int get musicVolumeMin => _musicVolumeMin;

  @override
  int get musicVolumeMax => _musicVolumeMax < 1 ? 1 : _musicVolumeMax;

  @override
  bool get musicVolumeFixed => _musicVolumeFixed;

  @override
  AudioQualityInfo get audioQuality => _audioQuality;

  @override
  Future<void> refreshAudioQuality() async {
    try {
      final AudioQualityInfo info = await _platform.audioGetAudioQuality();
      if (_disposed) return;
      _audioQuality = info;
      notifyListeners();
    } on Object catch (error) {
      if (_disposed) return;
      _audioQuality = AudioQualityInfo(
        ok: false,
        reason: '读取音质信息失败：$error',
      );
      notifyListeners();
    }
  }

  void _applyVolumeInfo(ps.MusicVolumeInfo info) {
    if (!info.ok) return;
    _musicVolumeMin = info.min;
    _musicVolumeMax = info.max < 1 ? 1 : info.max;
    if (_musicVolumeMin > _musicVolumeMax) _musicVolumeMin = _musicVolumeMax;
    _musicVolumeFixed = info.fixed;
    _musicVolume = info.volume.clamp(_musicVolumeMin, _musicVolumeMax);
  }

  @override
  Future<void> refreshMusicVolume() async {
    try {
      _applyVolumeInfo(await _platform.audioGetMusicVolumeInfo());
      if (!_disposed) notifyListeners();
    } on Object {
      // Non-fatal: keep cached values.
    }
  }

  @override
  Future<void> setMusicVolume(int volume) async {
    final int min = musicVolumeMin;
    final int max = musicVolumeMax;
    final int clamped = volume.clamp(min, max);
    _musicVolume = clamped;
    if (!_disposed) notifyListeners();
    try {
      if (!_musicVolumeFixed) {
        await _platform.audioSetMusicVolume(clamped);
      }
      // Readback is the source of truth (fixed volume, DND/OEM rejection or
      // a routed max change can differ from the requested index).
      _applyVolumeInfo(await _platform.audioGetMusicVolumeInfo());
      if (!_disposed) notifyListeners();
    } on Object {
      try {
        _applyVolumeInfo(await _platform.audioGetMusicVolumeInfo());
        if (!_disposed) notifyListeners();
      } on Object {
        // Keep the optimistic value.
      }
    }
  }

  @override
  Future<void> grantBluetoothViaShizuku() async {
    try {
      final ps.GrantRuntimeResult result = await _platform
          .shizukuGrantRuntime(<String>[_permConnect, _permScan]);
      final String missing =
          result.stillMissing.isEmpty ? '无' : result.stillMissing.join(', ');
      _pods.log(
        '静默授权：命令失败 ${result.failed.length} 项，回查仍缺 $missing',
      );
      _shizukuLabel = await _platform.shizukuState();
      _pods.update((PodsUi it) => it.copyWith(shizuku: _shizukuLabel));
      await _refreshPermissions();
      if (hasBluetoothPermission) {
        await refreshBondedDevices();
      }
    } on Object catch (error) {
      _setError('Shizuku 静默授权失败：$error');
    }
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void resetShizukuCapability() {
    _prefs.putInt('shizuku_l2cap', -1);
    _ignoreFuture(_platform.shizukuResetCapability());
    _pods.log('已重置 Shizuku 通道探测缓存，下次连接会重新尝试');
  }

  @override
  Future<String> buildDiagnosticReport() async {
    final String probe = await probeBluetooth();
    final String info = _deviceInfo.summary;
    return 'PodsBridge 诊断报告\n$info\n状态：${_pods.state.status}\n\n'
        '$probe\n\n${_pods.state.logs.join('\n')}';
  }

  @override
  Future<String> probeBluetooth() async {
    try {
      return await _platform.linkProbe();
    } on Object catch (error) {
      return '探测失败：$error';
    }
  }

  @override
  Future<void> logProbeBluetooth() async {
    final String text = await probeBluetooth();
    _pods.log(text);
  }

  @override
  Future<void> requestIgnoreBatteryOptimizations() async {
    bool ok = false;
    try {
      ok = await _platform.requestIgnoreBatteryOptimizations();
    } on Object catch (error) {
      _setError('请求忽略电池优化失败：$error');
    }
    await _refreshHyperOsStatus(notify: false);
    if (!ok) {
      _setError('未能打开电池优化设置，请手动在应用信息中设置「无限制」');
    }
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  Future<void> openNotificationListenerSettings() =>
      _openSettings('notificationListener');

  @override
  void openSoundSettings() => _ignoreFuture(_openSettings('sound'));

  @override
  void openBluetoothSettings() => _ignoreFuture(_openSettings('bluetooth'));

  @override
  void openAutostartSettings() => _ignoreFuture(_openSettings('autostart'));

  @override
  void openBatterySettings() =>
      _ignoreFuture(_openSettings('batteryOptimization'));

  @override
  void openAppDetailsSettings() => _ignoreFuture(_openSettings('appDetails'));

  Future<void> _openSettings(String target) async {
    try {
      final bool ok = await _platform.openSettings(target);
      if (!ok) {
        _setError('无法打开系统设置页（$target）');
      }
    } on Object catch (error) {
      _setError('打开系统设置失败：$error');
    }
  }

  @override
  void clearLastError() {
    if (_lastError == null) {
      return;
    }
    _lastError = null;
    if (!_disposed) {
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // Internal helpers
  // ---------------------------------------------------------------------------

  void _handlePrefPut(String key, Object value) {
    final String kind = value is bool
        ? 'bool'
        : value is int
            ? 'int'
            : 'string';
    _ignoreFuture(_platform.prefsPut(key, kind, value));
  }

  Future<void> _syncPrefsFromNative() async {
    try {
      final Map<String, Object> values = await _platform.prefsGetAll();
      _prefs.loadValues(values);
    } on Object {
      // Non-fatal.
    }
  }

  String? _bondedNameFor(String address) {
    final String lower = address.toLowerCase();
    for (final MapEntry<String, String> entry in _bondedNames.entries) {
      if (entry.key.toLowerCase() == lower) {
        return entry.value;
      }
    }
    return null;
  }

  void _setError(String message) {
    _lastError = message;
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _onCoreChanged() {
    _syncTile();
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _syncTile({bool force = false}) {
    final PodsUi state = _pods.state;
    final String subtitle =
        state.connected ? (state.noise?.label ?? '已连接') : '未连接';
    if (!force &&
        _lastTileConnected == state.connected &&
        _lastTileSubtitle == subtitle) {
      return;
    }
    _lastTileConnected = state.connected;
    _lastTileSubtitle = subtitle;
    _ignoreFuture(
      _platform.tileUpdate(connected: state.connected, subtitle: subtitle),
    );
  }

  void _scheduleTileRefresh() {
    _tileTimer?.cancel();
    _tileTimer = Timer(const Duration(milliseconds: 400), () {
      _syncTile(force: true);
    });
  }

  Future<void> _eventQueue = Future<void>.value();

  void _onEvent(Map<String, Object?> event) {
    _eventQueue = _eventQueue
        .then<void>((void _) => _handleEvent(event))
        .catchError((Object error) {
      _pods.log('处理原生事件失败: $error');
    });
  }

  Future<void> _handleEvent(Map<String, Object?> event) async {
    if (_disposed) {
      return;
    }
    final String type = event['type'] is String ? event['type']! as String : '';
    try {
      switch (type) {
        case 'nativeLog':
          final Object? raw = event['message'];
          if (raw is String && raw.isNotEmpty) {
            final bool duplicated =
                RegExp(r'^第 \d+/\d+ 次连接失败$').hasMatch(raw) ||
                    raw.startsWith('—— 设备与接口诊断 ——');
            if (!duplicated) {
              _pods.log(raw);
            }
          }
        case 'linkEvent':
          final Uint8List bytes = _toBytes(event['bytes']);
          if (bytes.isNotEmpty) {
            final List<AapEvent> events = _aap.parseAll(bytes);
            for (final AapEvent aapEvent in events) {
              if (aapEvent is EarDet) {
                try {
                  _musicActive = await _platform.audioIsMusicActive();
                } on Object {
                  _musicActive = false;
                }
              } else if (aapEvent is CaLevel) {
                try {
                  _musicVolume = await _platform.audioGetMusicVolume();
                } on Object {
                  // Keep cached volume.
                }
              }
              await _engine.handle(aapEvent);
            }
          }
        case 'linkClosed':
          final String reason =
              event['reason'] is String ? event['reason']! as String : '';
          _link.setConnection(
            connected: false,
            transport: Transport.none,
            verified: false,
          );
          _engine.onLinkClosed(reason);
        case 'linkConnection':
          _link.setConnection(
            connected: event['connected'] == true,
            transport: _transportFromName(
              event['transport'] is String ? event['transport']! as String : '',
            ),
            verified: event['verified'] == true,
          );
        case 'fxSessions':
          final int sessions = event['sessions'] is num
              ? (event['sessions']! as num).toInt()
              : 0;
          final Object? attachedRaw = event['globalAttached'];
          _effects.syncNativeSessions(
            sessions,
            globalAttached: attachedRaw is bool ? attachedRaw : null,
          );
          if (!_disposed) {
            notifyListeners();
          }
        case 'bleResult':
          final Uint8List data = _toBytes(event['data']);
          final int rssi =
              event['rssi'] is num ? (event['rssi']! as num).toInt() : -127;
          final int nowMs = event['seenAtMs'] is num
              ? (event['seenAtMs']! as num).toInt()
              : _nowMs();
          final BleReading? reading = BleBatteryDecoder.decode(
            manufacturerData: data,
            rssi: rssi,
            nowMs: nowMs,
            previous: _pods.state.ble,
          );
          if (reading != null) {
            _pods.update((PodsUi it) => it.copyWith(ble: reading));
          }
        case 'bleScanFailed':
          final int code =
              event['code'] is num ? (event['code']! as num).toInt() : 0;
          _pods.log('BLE 扫描失败: $code');
        case 'mediaListenerConnected':
          _media.setListenerConnected(event['connected'] == true);
        case 'mediaMetadata':
          _handleMediaMetadata(event);
        case 'mediaState':
          final bool playing = event['playing'] == true;
          final int positionMs = event['positionMs'] is num
              ? (event['positionMs']! as num).toInt()
              : 0;
          final int updatedAtMs = event['updatedAtMs'] is num
              ? (event['updatedAtMs']! as num).toInt()
              : _nowMs();
          final double speed =
              event['speed'] is num ? (event['speed']! as num).toDouble() : 1.0;
          _media.update(
            (NowPlaying np) => np.copyWith(
              playing: playing,
              positionMs: positionMs,
              updatedAt: updatedAtMs,
              speed: speed,
            ),
          );
          _musicActive = playing;
          _ignoreFuture(refreshAudioQuality());
        case 'mediaCleared':
          _media.clear();
          _ignoreFuture(refreshAudioQuality());
        case 'audioQuality':
          _ignoreFuture(refreshAudioQuality());
        case 'shizukuState':
          final String state =
              event['state'] is String ? event['state']! as String : '';
          final String label =
              event['label'] is String ? event['label']! as String : '未安装或未运行';
          _shizukuLabel = label;
          final String? previous = _lastShizukuState;
          _lastShizukuState = state;
          if (state == 'NO_SERVICE') {
            if (previous != null && previous != 'NO_SERVICE') {
              _engine.onShizukuDead();
            } else {
              _pods.update((PodsUi it) => it.copyWith(shizuku: label));
            }
          } else {
            _engine.onShizukuAlive();
          }
        case 'callState':
          _ringing = event['ringing'] == true;
          _engine.onCallStateChanged(_ringing);
          if (!_disposed) {
            notifyListeners();
          }
        case 'notificationAction':
          final int modeCode = event['modeCode'] is num
              ? (event['modeCode']! as num).toInt()
              : 0;
          _engine.handleMode(modeCode);
        case 'tileClick':
          _controller.cycleNoise();
          _scheduleTileRefresh();
        case 'permissionResult':
          final Object? rawGranted = event['granted'];
          if (rawGranted is Map<Object?, Object?>) {
            final Map<String, bool> merged = <String, bool>{..._permissions};
            for (final MapEntry<Object?, Object?> entry in rawGranted.entries) {
              if (entry.value is bool) {
                merged[entry.key.toString()] = entry.value! as bool;
              }
            }
            _permissions = merged;
            if (hasBluetoothPermission) {
              await refreshBondedDevices();
              _ignoreFuture(_platform.serviceStartForeground());
              _ignoreFuture(refreshAudioQuality());
            }
            if (_hasReadPhoneStatePermission) {
              await _platform.telephonyStart();
            }
            if (!_disposed) {
              notifyListeners();
            }
          }
        case 'standbyEvent':
          final String kind =
              event['kind'] is String ? event['kind']! as String : '';
          final String address =
              event['address'] is String ? event['address']! as String : '';
          if (address.isNotEmpty && event['name'] is String) {
            _bondedNames[address] = event['name']! as String;
          }
          if (kind == 'aclConnected') {
            _engine.onAclConnected(address);
          } else if (kind == 'aclDisconnected') {
            _engine.onAclDisconnected(address);
          }
      }
    } on Object catch (error) {
      _pods.log('处理原生事件失败($type): $error');
    }
  }

  void _handleMediaMetadata(Map<String, Object?> event) {
    final String title =
        event['title'] is String ? event['title']! as String : '';
    final String artist =
        event['artist'] is String ? event['artist']! as String : '';
    final int durationMs =
        event['durationMs'] is num ? (event['durationMs']! as num).toInt() : 0;
    final String source =
        event['source'] is String ? event['source']! as String : '';
    final Object? artRaw = event['artPngBytes'];
    final Uint8List? artBytes = artRaw == null ? null : _toBytes(artRaw);
    final Object? seedRaw = event['seedArgb'];
    final int? seed = seedRaw is num ? seedRaw.toInt() : null;
    _media.update(
      (NowPlaying np) => np.copyWith(
        title: title,
        artist: artist,
        durationMs: durationMs,
        source: source,
        artBytes: artBytes,
        clearArt: artBytes == null,
        seedArgb: seed,
        clearSeed: seed == null,
      ),
    );
    _ignoreFuture(refreshAudioQuality());
  }

  Uint8List _toBytes(Object? raw) {
    if (raw is Uint8List) {
      return raw;
    }
    if (raw is List<dynamic>) {
      final Uint8List out = Uint8List(raw.length);
      for (int i = 0; i < raw.length; i++) {
        final Object? item = raw[i];
        out[i] = item is num ? item.toInt() & 0xFF : 0;
      }
      return out;
    }
    return Uint8List(0);
  }

  @override
  void dispose() {
    _disposed = true;
    _eventsSub.cancel();
    _ringerTimer?.cancel();
    _tileTimer?.cancel();
    _pods.removeListener(_onCoreChanged);
    _media.removeListener(_onCoreChanged);
    super.dispose();
  }
}

class _VmLink implements PodsLinkPort {
  _VmLink(this._platform);

  final ps.PlatformService _platform;

  bool _connected = false;
  Transport _transport = Transport.none;
  bool _verified = false;

  @override
  bool get isConnected => _connected;

  @override
  Transport get transport => _transport;

  @override
  bool get verified => _verified;

  void setConnection({
    required bool connected,
    required Transport transport,
    required bool verified,
  }) {
    _connected = connected;
    _transport = transport;
    _verified = verified;
  }

  @override
  Future<LinkConnectResult> connect(String address) async {
    final ps.LinkConnectResult result = await _platform.linkConnect(
      address,
      1,
    );
    final Transport transport =
        result.ok ? _transportFromName(result.transport) : Transport.none;
    setConnection(
      connected: result.ok,
      transport: transport,
      verified: result.verified,
    );
    return LinkConnectResult(
      ok: result.ok,
      transport: transport,
      verified: result.verified,
    );
  }

  @override
  void close() {
    setConnection(
      connected: false,
      transport: Transport.none,
      verified: false,
    );
    _ignoreFuture(_platform.linkClose());
  }

  @override
  void send(Uint8List bytes) {
    _ignoreFuture(_platform.linkSend(bytes));
  }

  @override
  Future<String> diagnostics(String address) =>
      _platform.linkDiagnostics(address);

  @override
  Future<String> probe() => _platform.linkProbe();
}

class _VmPlatformPorts implements PodsPlatformPorts {
  _VmPlatformPorts(this._vm);

  final PodsAppViewModel _vm;

  @override
  bool get hasAdapter => true;

  @override
  Future<String?> deviceName(String address) async =>
      _vm._bondedNameFor(address);

  @override
  Future<bool> isSystemConnected(String address) async {
    final Future<ps.StandbyStartResult>? pending = _vm._standbyStartFuture;
    if (pending == null) {
      return false;
    }
    try {
      final ps.StandbyStartResult result = await pending;
      return result.ok &&
          result.address.isNotEmpty &&
          result.address.toLowerCase() == address.toLowerCase() &&
          result.systemConnected;
    } on Object {
      return false;
    }
  }

  @override
  Future<void> cancelDiscovery() async {}

  @override
  void setAclListenerEnabled(bool enabled) {
    if (enabled) {
      _vm._aclEnabled = true;
      final Future<ps.StandbyStartResult> future =
          _vm._platform.serviceStartStandby();
      _vm._standbyStartFuture = future;
      _ignoreFuture(future);
    } else if (_vm._aclEnabled) {
      _vm._aclEnabled = false;
      _vm._standbyStartFuture = null;
      _ignoreFuture(_vm._platform.serviceStopStandby());
    }
  }

  @override
  void stopSelf() {
    _ignoreFuture(_vm._platform.serviceStopForeground());
  }

  @override
  bool get isMusicActive => _vm._musicActive;

  @override
  Future<void> dispatchMediaKey(MediaKey key) async {
    await _vm._platform.audioDispatchMediaKey(
      key == MediaKey.pause ? 'pause' : 'play',
    );
  }

  @override
  int getMusicVolume() => _vm.musicVolume;

  @override
  Future<void> setMusicVolume(int volume) async {
    await _vm.setMusicVolume(volume);
  }

  @override
  bool get ringing => _vm._ringing;

  @override
  bool hasAnswerPhoneCallsPermission() => _vm._hasAnswerCallPermission;

  @override
  bool hasReadPhoneStatePermission() => _vm._hasReadPhoneStatePermission;

  @override
  Future<void> acceptRingingCall() async {
    await _vm._platform.callAccept();
  }

  @override
  Future<void> endCall() async {
    await _vm._platform.callEnd();
  }

  @override
  Future<void> updateNotification(NotificationContent content) async {
    await _vm._platform.notifUpdate(
      title: content.title,
      text: content.text,
      showActions: content.showActions,
    );
    _vm._syncTile();
  }

  @override
  Future<void> setBleScanning(bool enabled) async {
    if (enabled) {
      await _vm._platform.bleStart();
    } else {
      await _vm._platform.bleStop();
    }
  }

  @override
  void registerEffects() {
    // Native audio-effect sessions are driven by PlatformEffectsBackend.
  }

  @override
  void unregisterEffects() {}

  @override
  String shizukuStateLabel() => _vm._shizukuLabel;
}
