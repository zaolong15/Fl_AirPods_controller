import 'dart:typed_data';

import '../aap/aap_protocol.dart';
import '../aap/head_codec.dart';
import '../ble/ble_battery.dart';
import '../clock.dart';
import '../format/java_format.dart';
import '../storage/key_value_store.dart';

const Object _unset = Object();

/// Immutable snapshot of app state, mirroring legacy `PodsUi`.
class PodsUi {
  const PodsUi({
    this.connected = false,
    this.connecting = false,
    this.status = '未连接',
    this.deviceName = '',
    this.deviceAddress = '',
    this.battery = const <Part, Battery>{},
    this.ear = (Ear.unknown, Ear.unknown),
    this.noise,
    this.convAware,
    this.adaptiveLevel = 50,
    this.eqOn = false,
    this.eqLow = 50,
    this.eqMid = 50,
    this.eqHigh = 50,
    this.clickHold = 0,
    this.hearingProtect = false,
    this.ppeCap = 0,
    this.hrm = false,
    this.assistAmp = 50,
    this.assistTone = 50,
    this.assistBalance = 50,
    this.meta,
    this.head,
    this.headUpdatedAtMs,
    this.headTracking = false,
    this.headRaw = '',
    this.logs = const <String>[],
    this.ble,
    this.shizuku = '未检测',
    this.transport = Transport.none,
    this.transportDegraded = false,
    this.autoPause = true,
    this.pauseOnAnyRemoval = false,
    this.caDuck = true,
    this.swapLeftRight = false,
    this.standby = false,
    this.bleFallback = true,
    this.gestureCalls = false,
  });

  final bool connected;
  final bool connecting;
  final String status;
  final String deviceName;
  final String deviceAddress;
  final Map<Part, Battery> battery;
  final (Ear, Ear) ear;
  final NoiseMode? noise;
  final bool? convAware;
  final int adaptiveLevel;
  final bool eqOn;
  final int eqLow;
  final int eqMid;
  final int eqHigh;
  final int clickHold;
  final bool hearingProtect;
  final int ppeCap;
  final bool hrm;
  final int assistAmp;
  final int assistTone;
  final int assistBalance;
  final Meta? meta;
  final HeadSample? head;
  final int? headUpdatedAtMs;
  final bool headTracking;
  final String headRaw;
  final List<String> logs;
  final BleReading? ble;
  final String shizuku;
  final Transport transport;
  final bool transportDegraded;
  final bool autoPause;
  final bool pauseOnAnyRemoval;
  final bool caDuck;
  final bool swapLeftRight;
  final bool standby;
  final bool bleFallback;
  final bool gestureCalls;

  PodsUi copyWith({
    bool? connected,
    bool? connecting,
    String? status,
    String? deviceName,
    String? deviceAddress,
    Map<Part, Battery>? battery,
    (Ear, Ear)? ear,
    Object? noise = _unset,
    Object? convAware = _unset,
    int? adaptiveLevel,
    bool? eqOn,
    int? eqLow,
    int? eqMid,
    int? eqHigh,
    int? clickHold,
    bool? hearingProtect,
    int? ppeCap,
    bool? hrm,
    int? assistAmp,
    int? assistTone,
    int? assistBalance,
    Object? meta = _unset,
    Object? head = _unset,
    Object? headUpdatedAtMs = _unset,
    bool? headTracking,
    String? headRaw,
    List<String>? logs,
    Object? ble = _unset,
    String? shizuku,
    Transport? transport,
    bool? transportDegraded,
    bool? autoPause,
    bool? pauseOnAnyRemoval,
    bool? caDuck,
    bool? swapLeftRight,
    bool? standby,
    bool? bleFallback,
    bool? gestureCalls,
  }) {
    return PodsUi(
      connected: connected ?? this.connected,
      connecting: connecting ?? this.connecting,
      status: status ?? this.status,
      deviceName: deviceName ?? this.deviceName,
      deviceAddress: deviceAddress ?? this.deviceAddress,
      battery: battery ?? this.battery,
      ear: ear ?? this.ear,
      noise: identical(noise, _unset) ? this.noise : noise as NoiseMode?,
      convAware:
          identical(convAware, _unset) ? this.convAware : convAware as bool?,
      adaptiveLevel: adaptiveLevel ?? this.adaptiveLevel,
      eqOn: eqOn ?? this.eqOn,
      eqLow: eqLow ?? this.eqLow,
      eqMid: eqMid ?? this.eqMid,
      eqHigh: eqHigh ?? this.eqHigh,
      clickHold: clickHold ?? this.clickHold,
      hearingProtect: hearingProtect ?? this.hearingProtect,
      ppeCap: ppeCap ?? this.ppeCap,
      hrm: hrm ?? this.hrm,
      assistAmp: assistAmp ?? this.assistAmp,
      assistTone: assistTone ?? this.assistTone,
      assistBalance: assistBalance ?? this.assistBalance,
      meta: identical(meta, _unset) ? this.meta : meta as Meta?,
      head: identical(head, _unset) ? this.head : head as HeadSample?,
      headUpdatedAtMs: identical(headUpdatedAtMs, _unset)
          ? this.headUpdatedAtMs
          : headUpdatedAtMs as int?,
      headTracking: headTracking ?? this.headTracking,
      headRaw: headRaw ?? this.headRaw,
      logs: logs ?? this.logs,
      ble: identical(ble, _unset) ? this.ble : ble as BleReading?,
      shizuku: shizuku ?? this.shizuku,
      transport: transport ?? this.transport,
      transportDegraded: transportDegraded ?? this.transportDegraded,
      autoPause: autoPause ?? this.autoPause,
      pauseOnAnyRemoval: pauseOnAnyRemoval ?? this.pauseOnAnyRemoval,
      caDuck: caDuck ?? this.caDuck,
      swapLeftRight: swapLeftRight ?? this.swapLeftRight,
      standby: standby ?? this.standby,
      bleFallback: bleFallback ?? this.bleFallback,
      gestureCalls: gestureCalls ?? this.gestureCalls,
    );
  }
}

/// Observable app store mirroring legacy `PodsStore`.
class PodsStore {
  PodsStore({required KeyValueStore store, ClockMs? clock})
      : _store = store,
        _nowMs = clock ?? systemClockMs;

  final KeyValueStore _store;
  final ClockMs _nowMs;
  final List<void Function()> _listeners = <void Function()>[];
  PodsUi _state = const PodsUi();

  PodsUi get state => _state;

  void addListener(void Function() listener) => _listeners.add(listener);

  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _notify() {
    for (final void Function() listener in List<void Function()>.of(
      _listeners,
    )) {
      listener();
    }
  }

  /// Runtime state update (not persisted).
  void update(PodsUi Function(PodsUi current) f) {
    _state = f(_state);
    _notify();
  }

  /// Settings update: also persists all seven settings booleans.
  void setting(PodsUi Function(PodsUi current) f) {
    update(f);
    final PodsUi s = _state;
    _store.putBool('autoPause', s.autoPause);
    _store.putBool('pauseAny', s.pauseOnAnyRemoval);
    _store.putBool('caDuck', s.caDuck);
    _store.putBool('swapLR', s.swapLeftRight);
    _store.putBool('standby', s.standby);
    _store.putBool('bleFallback', s.bleFallback);
    _store.putBool('gestureCalls', s.gestureCalls);
  }

  void load() {
    update(
      (PodsUi it) => it.copyWith(
        autoPause: _store.getBool('autoPause', true),
        pauseOnAnyRemoval: _store.getBool('pauseAny', false),
        caDuck: _store.getBool('caDuck', true),
        swapLeftRight: _store.getBool('swapLR', false),
        standby: _store.getBool('standby', false),
        bleFallback: _store.getBool('bleFallback', true),
        gestureCalls: _store.getBool('gestureCalls', false),
        deviceAddress: _store.getString('addr', ''),
        deviceName: _store.getString('name', ''),
      ),
    );
  }

  void rememberDevice(String name, String addr) {
    _store.putString('addr', addr);
    _store.putString('name', name);
  }

  void log(String msg) {
    final String t = JavaFormat.clockHms(
      DateTime.fromMillisecondsSinceEpoch(_nowMs()),
    );
    final List<String> next = <String>[..._state.logs, '[$t] $msg'];
    final List<String> trimmed =
        next.length > 300 ? next.sublist(next.length - 300) : next;
    _state = _state.copyWith(logs: trimmed);
    _notify();
  }
}

/// Minimal link port used by `PodsController` (legacy `AapLink`).
abstract interface class AapLinkPort {
  bool get isConnected;
  Transport get transport;
  bool get verified;
  void send(Uint8List bytes);
}

/// Commands bridge between UI and the AAP link, mirroring legacy
/// `PodsController`.
class PodsController {
  PodsController({required this.store, this.link});

  final PodsStore store;
  AapLinkPort? link;

  void setNoise(NoiseMode m) {
    final AapLinkPort? active = link;
    if (active == null || !active.isConnected) {
      store.log('未发送降噪指令：AAP 控制通道未连接');
      return;
    }
    store.log('请求切换降噪模式：${m.label}（等待 AirPods 确认）');
    active.send(Aap.setNoiseMode(m));
  }

  void cycleNoise() {
    const List<NoiseMode> order = <NoiseMode>[
      NoiseMode.anc,
      NoiseMode.transparency,
      NoiseMode.adaptive,
      NoiseMode.off,
    ];
    final NoiseMode? cur = store.state.noise;
    final int index = cur == null ? -1 : order.indexOf(cur);
    final int next = (index + 1) % order.length;
    setNoise(order[next]);
  }

  void setAdaptiveLevel(int v) {
    link?.send(Aap.setAdaptiveLevel(v));
    store.update((PodsUi it) => it.copyWith(adaptiveLevel: v));
  }

  void setConvAware(bool on) {
    link?.send(Aap.setConversationAwareness(on));
    store.update((PodsUi it) => it.copyWith(convAware: on));
  }

  void rename(String name) {
    final String trimmed = name.trim();
    if (name.trim().isNotEmpty) {
      link?.send(Aap.rename(trimmed));
    }
  }

  void setEq(bool on, int low, int mid, int high) {
    link?.send(AapCtl.customEq(on, low, mid, high));
    store.update(
      (PodsUi it) =>
          it.copyWith(eqOn: on, eqLow: low, eqMid: mid, eqHigh: high),
    );
    store.log('耳机端 EQ：${on ? '开' : '关'} L$low M$mid H$high');
  }

  void setClickHold(int index) {
    link?.send(AapCtl.pkt(AapCtl.CLICK_HOLD, <int>[index]));
    store.update((PodsUi it) => it.copyWith(clickHold: index));
    final String label = index >= 0 && index < AapCtl.CLICK_HOLD_LABELS.length
        ? AapCtl.CLICK_HOLD_LABELS[index]
        : '未知($index)';
    store.log('长按柄：$label');
  }

  void setHearingProtect(bool on) {
    link?.send(AapCtl.onOff(AapCtl.PPE_TOGGLE, on));
    store.update((PodsUi it) => it.copyWith(hearingProtect: on));
    store.log('听力保护：${on ? '开' : '关'}');
  }

  void setPpeCap(int level) {
    link?.send(AapCtl.pkt(AapCtl.PPE_CAP, <int>[level]));
    store.update((PodsUi it) => it.copyWith(ppeCap: level));
  }

  void setHrm(bool on) {
    link?.send(AapCtl.onOff(AapCtl.HRM, on));
    store.update((PodsUi it) => it.copyWith(hrm: on));
    store.log('心率传感：${on ? '已请求开启，等待数据流' : '已请求关闭'}');
  }

  void setAssist(int amp, int tone, int balance) {
    link?.send(
      AapCtl.pkt(AapCtl.HEARING_ASSIST, <int>[amp, tone, balance, 0]),
    );
    store.update(
      (PodsUi it) => it.copyWith(
        assistAmp: amp,
        assistTone: tone,
        assistBalance: balance,
      ),
    );
  }

  void headTracking(bool on) {
    final AapLinkPort? active = link;
    if (active == null || !active.isConnected) {
      store.log('未发送头部跟踪指令：AAP 控制通道未连接');
      return;
    }
    active.send(on ? Aap.START_HEAD_TRACKING : Aap.STOP_HEAD_TRACKING);
    store.log(
      on ? '已请求头部数据流，等待 AirPods 传感器回包' : '已请求停止头部数据流',
    );
    store.update(
      (PodsUi it) => it.copyWith(
        headTracking: on,
        head: on ? null : it.head,
        headUpdatedAtMs: on ? null : it.headUpdatedAtMs,
      ),
    );
  }
}
