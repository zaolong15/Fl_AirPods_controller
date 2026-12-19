import 'package:flutter/material.dart';

import '../core/aap/aap_protocol.dart';
import '../core/audio/effects.dart';
import '../core/gestures/gestures.dart';
import '../core/media/audio_quality.dart';
import '../core/media/now_playing.dart';
import '../core/store/pods_state.dart';
import 'theme/app_theme.dart';

/// Device/OS information shown on the diagnostics page.
///
/// Mirrors the legacy string:
/// `"${MANUFACTURER} ${MODEL} · Android ${RELEASE}（API ${SDK_INT}）\n补丁 ${SECURITY_PATCH}\n${DISPLAY}"`.
@immutable
class DeviceInfo {
  const DeviceInfo({
    required this.manufacturer,
    required this.model,
    required this.androidRelease,
    required this.sdkInt,
    required this.securityPatch,
    required this.display,
  });

  final String manufacturer;
  final String model;
  final String androidRelease;
  final int sdkInt;
  final String securityPatch;
  final String display;

  String get summary =>
      '$manufacturer $model · Android $androidRelease（API $sdkInt）\n'
      '补丁 $securityPatch\n$display';
}

/// Startup reflection self-check results (legacy `SelfCheck.Result`).
@immutable
class SelfCheckInfo {
  const SelfCheckInfo({
    required this.hiddenApi,
    required this.ctor6,
    required this.ctor8,
    required this.l2capMethod,
  });

  final bool hiddenApi;
  final bool ctor6;
  final bool ctor8;
  final bool l2capMethod;

  /// Exact legacy summary string.
  String get summary => 'HiddenApiBypass ${hiddenApi ? '✓' : '✗'} · '
      '6 参构造器 ${ctor6 ? '✓' : '✗'} · '
      '8 参构造器 ${ctor8 ? '✓' : '✗'} · '
      'createL2capChannel ${l2capMethod ? '✓' : '✗'}';

  bool get allConstructorsMissing => !ctor6 && !ctor8;
}

/// One bonded Bluetooth device shown in the control tab's device picker.
///
/// Implementations should already substitute `"未知设备"` for a missing name
/// and sort AirPods matches first, matching legacy `bondedDevices()`.
@immutable
class BondedDeviceInfo {
  const BondedDeviceInfo({required this.name, required this.address});

  final String name;
  final String address;

  /// Name to display; falls back to `"未知设备"` for a blank name.
  String get displayName => name.isEmpty ? '未知设备' : name;

  @override
  bool operator ==(Object other) =>
      other is BondedDeviceInfo &&
      other.name == name &&
      other.address == address;

  @override
  int get hashCode => Object.hash(name, address);

  @override
  String toString() => 'BondedDeviceInfo($name, $address)';
}

/// Everything the redesigned Flutter UI needs from the application layer.
///
/// The concrete implementation is provided by the platform/wiring layer (it
/// owns the Android channels, stores and timers). The UI only depends on this
/// interface and listens to the view model as a [Listenable]:
///
/// ```dart
/// ListenableBuilder(
///   listenable: viewModel,
///   builder: (BuildContext context, Widget? child) => ...,
/// )
/// ```
///
/// ## Notification contract
///
/// Implementations **must** call [notifyListeners] whenever any exposed
/// getter may have changed — including changes that originate from
/// [PodsStore], [MediaStore], effects, gestures, permissions, the bonded-device
/// list, Shizuku/self-check state, ringer state, [lastError] or [seedArgb].
/// A convenient implementation subscribes to the core stores and forwards
/// their notifications.
///
/// ## Lifecycle
///
/// [DashboardShell] calls [initialize] once when it is mounted with a view
/// model. Implementations should make [initialize] idempotent and should also
/// tolerate being initialized by the host before the shell is built. The UI
/// renders the current getters immediately and rebuilds when the view model
/// notifies, so values may start at their default/loading state.
///
/// ## Units and formatting
///
/// Values come straight from the migrated core: head samples are scaled by
/// 1000, effect band levels are in millibels (mB), and media positions are
/// milliseconds. Formatting helpers used by the screens (`JavaFormat`, band
/// labels, legacy fallback strings) stay in the UI layer.
///
/// Unless documented otherwise, setter/action methods are safe to call with
/// the UI's current state; the UI itself disables controls that require an
/// active AAP connection. Methods returning [Future] are for operations that
/// await a platform prompt/result; the UI invokes them without blocking.
abstract class AppViewModel extends ChangeNotifier {
  // ---------------------------------------------------------------------------
  // State
  // ---------------------------------------------------------------------------

  /// Underlying pods state store; [ui] is a shortcut for `pods.state`.
  PodsStore get pods;

  /// Current pods/AAP/UI snapshot.
  PodsUi get ui => pods.state;

  /// Underlying media store; [nowPlaying] and [listenerReady] are shortcuts.
  MediaStore get media;

  /// Current media snapshot (title, artist, artwork bytes, position, seed...).
  NowPlaying get nowPlaying => media.state;

  /// Measured audio quality snapshot for the Now Playing page (codec, sample
  /// rate, bit depth, bitrate and output route when available).
  AudioQualityInfo get audioQuality;

  /// Re-queries the native audio-quality info and notifies listeners.
  Future<void> refreshAudioQuality();

  /// Whether the Android notification listener is connected.
  bool get listenerReady => media.listenerConnected;

  /// Current system-level audio effects snapshot.
  FxUi get fx;

  /// Ordered preset names for the system audio effects card (legacy
  /// `Effects.presetNames`, 14 entries).
  List<String> get presetNames;

  /// Learned nod gesture profile, or null when not learned yet.
  GestureProfile? get nod;

  /// Learned shake gesture profile, or null when not learned yet.
  GestureProfile? get shake;

  /// Kind currently being recorded (`"nod"` or `"shake"`), or null.
  String? get learning;

  /// Whether `BLUETOOTH_CONNECT` (and scan) permissions are granted.
  bool get hasBluetoothPermission;

  /// Whether the device is made by Xiaomi (MIUI / HyperOS).
  bool get isXiaomi;

  /// Whether the device runs Xiaomi HyperOS.
  bool get isHyperOs;

  /// HyperOS version string when known (for example `"3"` or `"4.0.1"`).
  String? get hyperOsVersion;

  /// Whether this app is already exempt from Android battery optimization.
  bool get ignoringBatteryOptimizations;

  /// Manufacturer/model/Android build information for diagnostics.
  DeviceInfo get deviceInfo;

  /// Startup reflection self-check result.
  SelfCheckInfo get selfCheck;

  /// Bonded Bluetooth devices (AirPods matches first).
  List<BondedDeviceInfo> get bondedDevices;

  /// Whether the locate-my-AirPods ringer is currently active.
  bool get ringerActive;

  /// Last user-facing error, if any; the shell shows it as a dismissible
  /// banner. Call [clearLastError] when dismissed.
  String? get lastError;

  /// Album-cover seed ARGB, or null to use [AppTheme.defaultSeedArgb].
  int? get seedArgb;

  /// Manual accent override ARGB; null means follow the album cover seed.
  int? get accentArgb;

  /// Effective theme seed (manual accent wins over the album-cover seed).
  int? get effectiveSeedArgb => accentArgb ?? seedArgb;

  /// Theme seed as a [Color], falling back to [AppTheme.defaultSeedArgb].
  Color get themeSeed =>
      Color(accentArgb ?? seedArgb ?? AppTheme.defaultSeedArgb);

  /// Persisted appearance mode (system / light / dark).
  ThemeMode get themeMode;

  /// Persisted "reduce motion" preference (disables glass spring motion).
  bool get reduceMotion;

  /// Selected launcher icon variant id: `default`, `glass`, `wave` or `pods`.
  String get appIconVariant;

  /// Sets a manual accent color, or `null` to follow the album artwork.
  Future<void> setAccentArgb(int? argb);

  /// Persists the appearance mode.
  Future<void> setThemeMode(ThemeMode mode);

  /// Persists the reduce-motion preference.
  Future<void> setReduceMotion(bool on);

  /// Glass refraction strength percentage (0..150, default 100).
  int get glassRefractionPercent;

  /// Whether live backdrop-refraction shader is allowed (false forces painted
  /// glass fallback everywhere).
  bool get liveGlassBackdrop;

  /// Persists the glass refraction strength percentage (clamped 0..150).
  Future<void> setGlassRefractionPercent(int percent);

  /// Persists the live backdrop-refraction switch.
  Future<void> setLiveGlassBackdrop(bool on);

  /// Switches the Android launcher icon variant; returns whether it applied.
  Future<bool> setAppIconVariant(String variant);

  /// Read-only Android spatializer status text:
  /// `"可用：…　已开启：…　沉浸级别：…　头部追踪器：…"` or
  /// `"读取失败：…"`.
  String get spatializerInfo;

  /// Shizuku L2CAP capability label (legacy
  /// `PrivilegedBluetooth.capabilityLabel()`): `"可用（已验证）"`,
  /// `"不可用（已回退）"` or `"未探测"`.
  String get l2capCapabilityLabel;

  // ---------------------------------------------------------------------------
  // Lifecycle and permissions
  // ---------------------------------------------------------------------------

  /// Loads persisted state, probes effects, refreshes permissions/self-check
  /// and bonded devices. Called once by [DashboardShell]; make it idempotent.
  Future<void> initialize();

  /// Requests `BLUETOOTH_CONNECT` and `BLUETOOTH_SCAN`. Resolves after the
  /// system prompt; updates [hasBluetoothPermission] and notifies.
  Future<void> requestBluetoothPermissions();

  /// Requests `POST_NOTIFICATIONS` (Android 13+). Resolves after the prompt.
  Future<void> requestNotificationPermissions();

  /// Requests `READ_PHONE_STATE` and `ANSWER_PHONE_CALLS` for gesture call
  /// control. Resolves after the prompt.
  Future<void> requestPhonePermissions();

  /// Refreshes the bonded Bluetooth device list; notifies when done.
  Future<void> refreshBondedDevices();

  // ---------------------------------------------------------------------------
  // Connection, ringer and device
  // ---------------------------------------------------------------------------

  /// Starts a connection attempt to [address]. Implementations may resolve the
  /// friendly name from [bondedDevices] when the service needs it.
  Future<void> connectDevice(String address);

  /// Disconnects the current AAP session (and stops standby when applicable).
  Future<void> disconnectDevice();

  /// Starts the 12-second locate ringer when inactive, otherwise stops it.
  /// Updates [ringerActive] and notifies.
  Future<void> toggleRinger();

  /// Requests noise mode [mode] on the earbuds. Mirrors legacy
  /// `PodsController.setNoise`: the AAP state only changes when the earbuds
  /// confirm.
  void setNoise(NoiseMode mode);

  /// Updates adaptive noise level (0..100) and sends the AAP command.
  void setAdaptiveLevel(int level);

  /// Enables/disables conversation awareness and sends the AAP command.
  void setConvAware(bool on);

  /// Sends hearing-assist amplification/tone/balance (each 0..100).
  void setAssist(int amp, int tone, int balance);

  /// Sets the long-press stem action index (0 = 噪声控制, 1 = Siri).
  void setClickHold(int index);

  /// Enables/disables hearing protection and sends the AAP command.
  void setHearingProtect(bool on);

  /// Sets the hearing-protection cap level (1, 2 or 3; 0 = unset).
  void setPpeCap(int level);

  /// Enables/disables the heart-rate sensor and sends the AAP command.
  void setHrm(bool on);

  /// Persists the "pause on removal" automation setting.
  void setAutoPause(bool on);

  /// Persists the "pause when any single earbud is removed" setting.
  void setPauseOnAnyRemoval(bool on);

  /// Persists the "duck media volume while speaking" setting.
  void setCaDuck(bool on);

  /// Persists the "swap left/right battery display" setting.
  void setSwapLeftRight(bool on);

  /// Persists the standby setting and starts/stops the standby service.
  /// UI state (`ui.standby`) should reflect the service result.
  Future<void> setStandby(bool on);

  /// Persists the BLE battery fallback setting.
  void setBleFallback(bool on);

  /// Persists the gesture-call setting; when enabling, requests phone
  /// permissions ([requestPhonePermissions]).
  Future<void> setGestureCalls(bool on);

  /// Sends a trimmed, non-blank new device name.
  void rename(String name);

  // ---------------------------------------------------------------------------
  // System audio effects and earbud EQ
  // ---------------------------------------------------------------------------

  /// Enables/disables system audio effects.
  void setFxEnabled(bool on);

  /// Applies a named preset from [presetNames].
  void setFxPreset(String name);

  /// Sets effect band [index] to [valueMb] in millibels (realtime drag).
  void setFxBand(int index, int valueMb);

  /// Sets bass boost strength in millibels (0..1000, realtime drag).
  void setFxBass(int valueMb);

  /// Sets virtual surround strength in millibels (0..1000, realtime drag).
  void setFxVirt(int valueMb);

  /// Sends the earbud-side three-band EQ (0..100 each) and updates state/logs.
  void setEq(bool on, int low, int mid, int high);

  // ---------------------------------------------------------------------------
  // Head tracking, gestures and media
  // ---------------------------------------------------------------------------

  /// Requests or stops the AirPods head-tracking data stream. Mirrors legacy
  /// `PodsController.headTracking` (no state change when disconnected).
  void setHeadTracking(bool on);

  /// Starts gesture recording for [kind] (`"nod"` or `"shake"`). If head
  /// tracking is not active, implementations first request head tracking (as
  /// the legacy UI did before calling `Gestures.startLearn`).
  void startGestureLearn(String kind);

  /// Clears learned nod/shake gesture profiles.
  void clearGestures();

  /// Calibrates the head field mapping from the current raw 0x0017 frame
  /// ([PodsUi.headRaw]) and writes the legacy success/failure log entry.
  void calibrateHeadMap();

  /// Dispatches the media play/pause key to the active media session.
  void mediaToggle();

  /// Dispatches the media next-track key.
  void mediaNext();

  /// Dispatches the media previous-track key.
  void mediaPrev();

  /// Current media stream volume index (`AudioManager.STREAM_MUSIC`).
  int get musicVolume;

  /// Minimum media stream volume index (usually 0).
  int get musicVolumeMin;

  /// Maximum media stream volume index (at least 1).
  int get musicVolumeMax;

  /// Whether the platform reports a fixed-volume device.
  bool get musicVolumeFixed;

  /// Re-reads the system media volume and notifies listeners.
  Future<void> refreshMusicVolume();

  /// Sets the system media stream volume (clamped to 0..[musicVolumeMax]).
  Future<void> setMusicVolume(int volume);

  // ---------------------------------------------------------------------------
  // Diagnostics and system integration
  // ---------------------------------------------------------------------------

  /// Requests Shizuku permission and updates [PodsUi.shizuku] and logs.
  Future<void> requestShizukuPermission();

  /// Tries to grant Bluetooth runtime permissions through Shizuku shell and
  /// logs the legacy result summary.
  Future<void> grantBluetoothViaShizuku();

  /// Resets the cached L2CAP capability probe and logs it.
  void resetShizukuCapability();

  /// Builds the full diagnostic report copied to the clipboard:
  /// device info, status, Bluetooth interface probe output and logs.
  Future<String> buildDiagnosticReport();

  /// Runs the Bluetooth interface probe and returns its text without logging.
  Future<String> probeBluetooth();

  /// Runs [probeBluetooth] and appends its output to the connection log.
  Future<void> logProbeBluetooth();

  /// Opens the system dialog/settings to exclude this app from battery
  /// optimization; updates [ignoringBatteryOptimizations] when done.
  Future<void> requestIgnoreBatteryOptimizations();

  /// Opens Android's notification-listener access settings.
  Future<void> openNotificationListenerSettings();

  /// Opens Android sound settings (for spatial audio).
  void openSoundSettings();

  /// Opens Android Bluetooth settings.
  void openBluetoothSettings();

  /// Opens the OEM autostart management screen.
  void openAutostartSettings();

  /// Opens the OEM battery optimization / battery saver screen.
  void openBatterySettings();

  /// Opens the system app-details screen for this application.
  void openAppDetailsSettings();

  /// Clears [lastError] and notifies.
  void clearLastError();
}
