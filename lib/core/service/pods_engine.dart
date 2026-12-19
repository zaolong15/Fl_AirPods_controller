import 'dart:async';

import '../aap/aap_protocol.dart';
import '../aap/head_codec.dart';
import '../audio/effects.dart';
import '../ble/ble_battery.dart';
import '../clock.dart';
import '../format/java_format.dart';
import '../gestures/gestures.dart';
import '../store/pods_state.dart';

/// Result of one `PodsLinkPort.connect` attempt.
///
/// Mirrors the observable fields of legacy `AapLink` after `connect(device)`.
class LinkConnectResult {
  const LinkConnectResult({
    required this.ok,
    required this.transport,
    required this.verified,
  });

  final bool ok;
  final Transport transport;
  final bool verified;

  @override
  bool operator ==(Object other) =>
      other is LinkConnectResult &&
      other.ok == ok &&
      other.transport == transport &&
      other.verified == verified;

  @override
  int get hashCode => Object.hash(ok, transport, verified);

  @override
  String toString() =>
      'LinkConnectResult(ok: $ok, transport: $transport, verified: $verified)';
}

/// One notification action button (legacy `NotificationCompat.Action`).
class NotificationAction {
  const NotificationAction({required this.mode});

  final NoiseMode mode;

  String get label => mode.label;
  int get code => mode.code;

  @override
  bool operator ==(Object other) =>
      other is NotificationAction && other.mode == mode;

  @override
  int get hashCode => mode.hashCode;

  @override
  String toString() => 'NotificationAction(${mode.name})';
}

/// Content snapshot passed to the platform notification builder.
///
/// Mirrors legacy `PodsService.buildNotif()`. The platform is responsible for
/// the small icon, ongoing/only-alert-once flags, channel `pods_status`,
/// notification id 1 and the content/action PendingIntents.
class NotificationContent {
  const NotificationContent({
    required this.title,
    required this.text,
    required this.showActions,
    required this.actions,
  });

  final String title;
  final String text;
  final bool showActions;
  final List<NotificationAction> actions;

  @override
  bool operator ==(Object other) {
    if (other is! NotificationContent ||
        other.title != title ||
        other.text != text ||
        other.showActions != showActions ||
        other.actions.length != actions.length) {
      return false;
    }
    for (int i = 0; i < actions.length; i++) {
      if (other.actions[i] != actions[i]) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
        title,
        text,
        showActions,
        Object.hashAll(actions),
      );

  @override
  String toString() => 'NotificationContent($title, $text, '
      'showActions: $showActions, actions: $actions)';
}

/// Media key sent to the platform's audio dispatcher.
///
/// The platform implementation dispatches the legacy `ACTION_DOWN` followed by
/// `ACTION_UP` pair for each call.
enum MediaKey { play, pause }

/// Full link port used by the service engine.
///
/// Extends the minimal [AapLinkPort] consumed by [PodsController]. The caller
/// wires the link's event/closed callbacks to [PodsServiceEngine.handle] and
/// [PodsServiceEngine.onLinkClosed].
abstract interface class PodsLinkPort implements AapLinkPort {
  Future<LinkConnectResult> connect(String address);
  void close();
  Future<String> diagnostics(String address);
  Future<String> probe();
}

/// Everything the service engine needs from Android.
///
/// Kept deliberately small and side-effect-only so the engine stays pure Dart
/// and fully testable.
abstract interface class PodsPlatformPorts {
  // Bluetooth / device.
  bool get hasAdapter;
  Future<String?> deviceName(String address);
  Future<bool> isSystemConnected(String address);
  Future<void> cancelDiscovery();
  void setAclListenerEnabled(bool enabled);
  void stopSelf();

  // Audio.
  bool get isMusicActive;
  Future<void> dispatchMediaKey(MediaKey key);
  int getMusicVolume();
  Future<void> setMusicVolume(int volume);

  // Telephony.
  bool get ringing;
  bool hasAnswerPhoneCallsPermission();
  bool hasReadPhoneStatePermission();
  Future<void> acceptRingingCall();
  Future<void> endCall();

  // Notification / BLE fallback.
  Future<void> updateNotification(NotificationContent content);
  Future<void> setBleScanning(bool enabled);

  // System effects wiring (Android broadcast receiver registration).
  void registerEffects();
  void unregisterEffects();

  // Shizuku / status.
  String shizukuStateLabel();
}

/// Pure-Dart behavior engine mirroring legacy `PodsService`.
///
/// Blocking legacy calls are expressed as `Future`s so callers can await them;
/// Android lifecycle entry points that only fire-and-forget platform updates
/// remain `void` to match the legacy callback signatures.
class PodsServiceEngine {
  PodsServiceEngine({
    required this.store,
    required this.controller,
    required this.gestures,
    required this.effects,
    required this.link,
    required this.platform,
    ClockMs? clock,
    Future<void> Function(int ms)? sleep,
  })  : _clock = clock ?? systemClockMs,
        _sleep = sleep ?? _defaultSleep;

  static Future<void> _defaultSleep(int ms) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  final PodsStore store;
  final PodsController controller;
  final Gestures gestures;
  final EffectsCore effects;
  final PodsLinkPort link;
  final PodsPlatformPorts platform;

  final ClockMs _clock;
  final Future<void> Function(int ms) _sleep;

  int? _duckedFrom;
  bool _pausedByUs = false;
  int _lastHeadMs = 0;
  bool _aclRegistered = false;
  bool _ringing = false;

  /// Whether the ACL broadcast receiver is currently registered.
  bool get aclRegistered => _aclRegistered;

  /// Whether ear detection paused playback that we started.
  bool get pausedByUs => _pausedByUs;

  /// Last call-state observed through [onCallStateChanged].
  bool get ringing => _ringing;

  /// Volume saved before conversation-awareness ducking, if any.
  int? get duckedFrom => _duckedFrom;

  /// Mirrors legacy `Service.onCreate`.
  ///
  /// The caller owns the link and wires its `onEvent`/`onClosed` callbacks to
  /// [handle] and [onLinkClosed]. Notification/foreground creation is driven by
  /// the platform host via [buildNotification].
  void onCreate() {
    controller.link = link;
    effects.register();
    platform.registerEffects();
    store.update(
        (PodsUi it) => it.copyWith(shizuku: platform.shizukuStateLabel()));
  }

  /// Mirrors the `ACTION_CONNECT` path (and ACL auto-connect).
  Future<void> connect(String? address, {int attempts = 1}) async {
    if (address == null || !platform.hasAdapter) {
      store.update((PodsUi it) => it.copyWith(status: '蓝牙不可用'));
      return;
    }
    if (store.state.connecting || link.isConnected) {
      return;
    }
    final String name;
    try {
      name = await platform.deviceName(address) ?? 'AirPods';
    } catch (e) {
      store.log('无效地址: ${_errorText(e)}');
      return;
    }
    store.update(
      (PodsUi it) => it.copyWith(
        connecting: true,
        status: '连接中…',
        deviceName: name,
        deviceAddress: address,
        shizuku: platform.shizukuStateLabel(),
      ),
    );
    await refreshNotif();
    try {
      await platform.cancelDiscovery();
    } catch (_) {
      // Legacy wraps cancelDiscovery in runCatching.
    }
    bool ok = false;
    Transport transport = Transport.none;
    bool verified = false;
    for (int n = 1; n <= attempts; n++) {
      if (n > 1) {
        await _sleep(2500);
      }
      final LinkConnectResult result = await link.connect(address);
      ok = result.ok;
      if (ok) {
        transport = result.transport;
        verified = result.verified;
        break;
      }
      store.log('第 $n/$attempts 次连接失败');
    }
    if (ok) {
      store.rememberDevice(name, address);
    } else {
      store.log('—— 设备与接口诊断 ——\n${await link.diagnostics(address)}');
    }
    store.update(
      (PodsUi it) => it.copyWith(
        connecting: false,
        connected: ok,
        transport: ok ? transport : Transport.none,
        transportDegraded: false,
        status: !ok
            ? 'AACP 连接失败（已切换到 BLE 电量兜底，详情见「诊断」页）'
            : (verified ? '已连接 · ${transport.label}' : '已连接但未确认：2.2s 内没有回包'),
      ),
    );
    await updateScan();
    await refreshNotif();
  }

  /// Mirrors the `ACTION_DISCONNECT` path.
  ///
  /// When standby is off the service stops itself; when standby is on the
  /// service stays alive and updates BLE scanning and the notification.
  void disconnect() {
    link.close();
    store.update(
      (PodsUi it) => it.copyWith(
        connected: false,
        connecting: false,
        status: '已断开',
        headTracking: false,
        head: null,
        headUpdatedAtMs: null,
        battery: const <Part, Battery>{},
        transport: Transport.none,
        transportDegraded: false,
      ),
    );
    if (!store.state.standby) {
      platform.stopSelf();
    } else {
      unawaited(updateScan());
      unawaited(refreshNotif());
    }
  }

  /// Mirrors the `ACTION_MODE` path.
  void handleMode(int code) {
    final NoiseMode? mode = NoiseMode.from(code);
    if (mode != null) {
      controller.setNoise(mode);
    }
  }

  /// Mirrors the `ACTION_STANDBY` path.
  Future<void> enterStandby() async {
    store.setting((PodsUi it) => it.copyWith(standby: true));
    if (!_aclRegistered) {
      _aclRegistered = true;
      platform.setAclListenerEnabled(true);
    }
    store.update(
      (PodsUi it) =>
          it.connected ? it : it.copyWith(status: '待命：AirPods 连上手机后自动接管'),
    );
    final String addr = store.state.deviceAddress;
    if (addr.isNotEmpty &&
        !store.state.connected &&
        await platform.isSystemConnected(addr)) {
      await connect(addr, attempts: 3);
    }
    await updateScan();
    await refreshNotif();
  }

  /// Mirrors the `ACTION_STOP_STANDBY` path.
  ///
  /// Legacy quirk preserved: it does not clear `connected`, `status`, battery
  /// or transport state. If a session was connected, those UI fields linger
  /// after the service stops.
  Future<void> stopStandby() async {
    store.setting((PodsUi it) => it.copyWith(standby: false));
    _unregisterAcl();
    link.close();
    await platform.setBleScanning(false);
    platform.stopSelf();
  }

  /// Mirrors `link.onClosed`.
  void onLinkClosed(String reason) {
    store.log('连接断开: $reason');
    restoreVolume();
    store.update(
      (PodsUi it) => it.copyWith(
        connected: false,
        connecting: false,
        status: '已断开：$reason',
        headTracking: false,
        head: null,
        headUpdatedAtMs: null,
        battery: const <Part, Battery>{},
        transport: Transport.none,
        transportDegraded: false,
      ),
    );
    unawaited(updateScan());
    unawaited(refreshNotif());
  }

  /// ACL receiver `ACTION_ACL_CONNECTED` handling.
  ///
  /// Only reacts when [address] matches the saved device address
  /// case-insensitively (and the saved address is non-empty).
  void onAclConnected(String address) {
    if (!_matchesSavedDevice(address)) {
      return;
    }
    store.log('检测到 AirPods 已连上手机，准备接管');
    unawaited(connect(address, attempts: 3));
  }

  /// ACL receiver `ACTION_ACL_DISCONNECTED` handling.
  ///
  /// When [address] is supplied it must match the saved device address
  /// case-insensitively; omitting it assumes the caller already matched.
  void onAclDisconnected([String? address]) {
    if (address != null && !_matchesSavedDevice(address)) {
      return;
    }
    store.log('AirPods 已与手机断开');
    link.close();
    store.update(
      (PodsUi it) => it.copyWith(
        connected: false,
        connecting: false,
        status: '待命：AirPods 连上手机后自动接管',
        headTracking: false,
        head: null,
        headUpdatedAtMs: null,
      ),
    );
    unawaited(updateScan());
    unawaited(refreshNotif());
  }

  bool _matchesSavedDevice(String address) {
    final String saved = store.state.deviceAddress;
    return saved.isNotEmpty && address.toLowerCase() == saved.toLowerCase();
  }

  void _unregisterAcl() {
    _aclRegistered = false;
    platform.setAclListenerEnabled(false);
  }

  /// Starts BLE scanning only while disconnected and BLE fallback is enabled.
  Future<void> updateScan() {
    final PodsUi s = store.state;
    return platform.setBleScanning(!s.connected && s.bleFallback);
  }

  /// Pushes the latest [buildNotification] content to the platform.
  Future<void> refreshNotif() =>
      platform.updateNotification(buildNotification());

  /// Mirrors `AapLink.onEvent` -> legacy `handle(e)`.
  Future<void> handle(AapEvent e) async {
    switch (e) {
      case Batt():
        store.update(
          (PodsUi it) => it.copyWith(
            battery: <Part, Battery>{...it.battery, ...e.parts},
          ),
        );
        await refreshNotif();
      case Noise():
        final NoiseMode? mode = e.mode;
        if (mode != null) {
          store.log('AirPods 确认噪声模式：${mode.label}');
        }
        store.update(
          (PodsUi it) => it.copyWith(noise: mode ?? it.noise),
        );
        await refreshNotif();
      case EarDet():
        store.update(
          (PodsUi it) => it.copyWith(ear: (e.primary, e.secondary)),
        );
        await onEar(e);
      case CaLevel():
        await onConversation(e.level);
      case CaEnabled():
        store.update((PodsUi it) => it.copyWith(convAware: e.on));
      case AdaptiveLvl():
        store.update((PodsUi it) => it.copyWith(adaptiveLevel: e.level));
      case Metadata():
        store.update((PodsUi it) => it.copyWith(meta: e.meta));
      case Head():
        store.update((PodsUi it) => it.copyWith(headRaw: e.raw));
        await onHead(e.sample);
      case HeadRaw():
        store.update((PodsUi it) => it.copyWith(headRaw: e.hex));
        if (store.state.head == null) {
          store.log('收到 0x0017 但未能解出字段，原帧已保存到「头部」页');
        }
      case Ctl():
        onCtl(e);
      case CustomEq():
        store.update(
          (PodsUi it) => it.copyWith(
            eqOn: e.on,
            eqLow: e.low,
            eqMid: e.mid,
            eqHigh: e.high,
          ),
        );
      case Other():
        store.log(
          '未识别包 op=0x${JavaFormat.intHex(e.opcode)} ${e.hex}',
        );
    }
  }

  /// Mirrors legacy `onCtl`: writes generic control acknowledgements back.
  void onCtl(Ctl e) {
    final int v = e.values.isNotEmpty ? e.values.first : 0;
    switch (e.id) {
      case AapCtl.CLICK_HOLD:
        store.update((PodsUi it) => it.copyWith(clickHold: v));
      case AapCtl.PPE_TOGGLE:
        store.update((PodsUi it) => it.copyWith(hearingProtect: v == 1));
      case AapCtl.PPE_CAP:
        store.update((PodsUi it) => it.copyWith(ppeCap: v));
      case AapCtl.HRM:
        store.update((PodsUi it) => it.copyWith(hrm: v == 1));
      case AapCtl.HEARING_ASSIST:
        store.update(
          (PodsUi st) => st.copyWith(
            assistAmp: e.values.isNotEmpty ? e.values[0] : st.assistAmp,
            assistTone: e.values.length > 1 ? e.values[1] : st.assistTone,
            assistBalance: e.values.length > 2 ? e.values[2] : st.assistBalance,
          ),
        );
      default:
        store.log(
          '控制回包 id=0x${JavaFormat.intHex(e.id, minWidth: 2)} '
          '${e.values.join(', ')}',
        );
    }
  }

  /// Mirrors legacy `onEar`: auto-pause/resume based on in-ear detection.
  Future<void> onEar(EarDet e) async {
    final PodsUi s = store.state;
    if (!s.autoPause) {
      return;
    }
    int inEar = 0;
    if (e.primary == Ear.inEar) {
      inEar++;
    }
    if (e.secondary == Ear.inEar) {
      inEar++;
    }
    final bool shouldPause = s.pauseOnAnyRemoval ? inEar < 2 : inEar == 0;
    if (shouldPause && platform.isMusicActive) {
      await platform.dispatchMediaKey(MediaKey.pause);
      _pausedByUs = true;
    } else if (!shouldPause && _pausedByUs) {
      await platform.dispatchMediaKey(MediaKey.play);
      _pausedByUs = false;
    }
  }

  /// Mirrors legacy `onConversation`: ducks music volume during speech and
  /// restores it afterwards.
  Future<void> onConversation(int level) async {
    if (!store.state.caDuck) {
      return;
    }
    if (level == 1 || level == 2) {
      if (_duckedFrom == null) {
        final int cur = platform.getMusicVolume();
        _duckedFrom = cur;
        final int quarter = (cur * 0.25).toInt();
        await platform.setMusicVolume(quarter < 1 ? 1 : quarter);
      }
    } else if (level == 3 || level >= 8) {
      restoreVolume();
    }
  }

  /// Restores the pre-duck music volume, if ducking is active.
  void restoreVolume() {
    final int? from = _duckedFrom;
    if (from != null) {
      unawaited(platform.setMusicVolume(from));
    }
    _duckedFrom = null;
  }

  /// Mirrors legacy `onHead`: throttled head-sample storage, gesture detection
  /// and gesture-triggered call actions.
  Future<void> onHead(HeadSample s) async {
    final int now = _clock();
    if (now - _lastHeadMs > 60) {
      _lastHeadMs = now;
      store.update(
        (PodsUi it) => it.copyWith(head: s, headUpdatedAtMs: now),
      );
    }
    final String? g = gestures.feed(s, now);
    if (g == null) {
      return;
    }
    store.log('识别到手势: ${g == 'nod' ? '点头' : '摇头'}');
    if (!_ringing || !store.state.gestureCalls) {
      return;
    }
    if (!platform.hasAnswerPhoneCallsPermission()) {
      return;
    }
    try {
      if (g == 'nod') {
        await platform.acceptRingingCall();
      } else {
        await platform.endCall();
      }
    } catch (e) {
      store.log('通话操作失败: ${_errorText(e)}');
    }
    controller.headTracking(false);
  }

  /// Mirrors the `TelephonyCallback.CallStateListener` callback.
  void onCallStateChanged(bool ringing) {
    _ringing = ringing;
    final PodsUi s = store.state;
    if (s.gestureCalls &&
        s.connected &&
        (gestures.nod != null || gestures.shake != null)) {
      controller.headTracking(ringing);
    }
  }

  /// Mirrors legacy `buildNotif()`.
  ///
  /// Legacy asymmetry preserved: the `swapLeftRight` setting applies to the
  /// battery map lookup, but the disconnected BLE fallback reads the original
  /// un-swapped `left`/`right` fields.
  NotificationContent buildNotification() {
    final PodsUi ui = store.state;
    final bool swap = ui.swapLeftRight;

    String pct(Part p) {
      final Part real = !swap
          ? p
          : switch (p) {
              Part.left => Part.right,
              Part.right => Part.left,
              Part.case_ => Part.case_,
            };
      int? v = ui.battery[real]?.level;
      if (v == null && !ui.connected) {
        final BleReading? b = ui.ble;
        if (b != null) {
          v = switch (p) {
            Part.left => b.left,
            Part.right => b.right,
            Part.case_ => b.caseBattery,
          };
        }
      }
      return v != null ? '$v%' : '--';
    }

    final bool hasBattery =
        ui.battery.isNotEmpty || (!ui.connected && ui.ble != null);
    final String text;
    if (ui.connected || hasBattery) {
      final String base =
          '左 ${pct(Part.left)}  右 ${pct(Part.right)}  盒 ${pct(Part.case_)}';
      if (ui.connected) {
        text = '$base · ${ui.noise?.label ?? '—'} · ${ui.transport.label}'
            '${ui.transportDegraded ? '（降级）' : ''}';
      } else {
        text = '$base · BLE';
      }
    } else {
      text = ui.status;
    }

    final List<NotificationAction> actions = ui.connected
        ? const <NotificationAction>[
            NotificationAction(mode: NoiseMode.anc),
            NotificationAction(mode: NoiseMode.transparency),
            NotificationAction(mode: NoiseMode.adaptive),
          ]
        : const <NotificationAction>[];
    return NotificationContent(
      title: ui.deviceName.isEmpty ? 'PodsBridge' : ui.deviceName,
      text: text,
      showActions: ui.connected,
      actions: actions,
    );
  }

  /// Mirrors legacy `ShizukuBridge.watch(onAlive)`.
  ///
  /// Legacy quirk preserved: it does not clear `transportDegraded`.
  void onShizukuAlive() {
    store.update(
      (PodsUi it) => it.copyWith(shizuku: platform.shizukuStateLabel()),
    );
  }

  /// Mirrors legacy `ShizukuBridge.watch(onDead)`.
  void onShizukuDead() {
    store.update(
      (PodsUi it) => it.copyWith(
        shizuku: '未安装或未运行',
        transportDegraded: it.connected && it.transport == Transport.shizuku,
      ),
    );
    store.log('Shizuku 服务已断开，特权通道失效；已连接会话降级运行');
  }

  /// Mirrors legacy `Service.onDestroy`.
  ///
  /// Call-listener unregistration stays with the platform adapter because the
  /// port exposes no telephony-listener lifecycle hook.
  void onDestroy() {
    restoreVolume();
    _unregisterAcl();
    unawaited(platform.setBleScanning(false));
    link.close();
    controller.link = null;
    effects.unregister();
    platform.unregisterEffects();
  }

  static String _errorText(Object error) {
    if (error is StateError) {
      return error.message;
    }
    if (error is ArgumentError) {
      return error.message?.toString() ?? '$error';
    }
    return '$error';
  }
}
