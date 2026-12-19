import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/core/aap/aap_protocol.dart';
import 'package:podsbridge/core/aap/head_codec.dart';
import 'package:podsbridge/core/audio/effects.dart';
import 'package:podsbridge/core/ble/ble_battery.dart';
import 'package:podsbridge/core/gestures/gestures.dart';
import 'package:podsbridge/core/service/pods_engine.dart';
import 'package:podsbridge/core/storage/key_value_store.dart';
import 'package:podsbridge/core/store/pods_state.dart';

const LinkConnectResult _failResult = LinkConnectResult(
  ok: false,
  transport: Transport.none,
  verified: false,
);

class _FakeLink implements PodsLinkPort {
  @override
  bool isConnected = false;

  @override
  Transport transport = Transport.none;

  @override
  bool verified = false;

  Future<LinkConnectResult> Function(String address)? onConnect;
  LinkConnectResult defaultResult = _failResult;

  int connectCalls = 0;
  final List<String> connectAddresses = <String>[];
  int closeCalls = 0;
  final List<Uint8List> sent = <Uint8List>[];
  int diagnosticsCalls = 0;
  String? diagnosticsAddress;
  String diagnosticsResult = 'DIAG';
  String probeResult = 'PROBE';

  @override
  Future<LinkConnectResult> connect(String address) async {
    connectCalls++;
    connectAddresses.add(address);
    final LinkConnectResult result =
        onConnect != null ? await onConnect!(address) : defaultResult;
    if (result.ok) {
      isConnected = true;
      transport = result.transport;
      verified = result.verified;
    }
    return result;
  }

  @override
  void close() {
    closeCalls++;
    isConnected = false;
  }

  @override
  Future<String> diagnostics(String address) async {
    diagnosticsCalls++;
    diagnosticsAddress = address;
    return diagnosticsResult;
  }

  @override
  Future<String> probe() async => probeResult;

  @override
  void send(Uint8List bytes) => sent.add(bytes);
}

class _FakePlatform implements PodsPlatformPorts {
  @override
  bool hasAdapter = true;
  String? deviceNameValue = 'Test Pods';
  Object? deviceNameError;
  final List<String> deviceNameAddresses = <String>[];
  bool systemConnected = false;
  final List<String> systemConnectedAddresses = <String>[];
  Object? cancelError;
  int cancelCalls = 0;
  final List<bool> aclCalls = <bool>[];
  int stopSelfCalls = 0;

  @override
  bool isMusicActive = true;
  final List<MediaKey> mediaKeys = <MediaKey>[];
  int musicVolume = 8;
  int getVolumeCalls = 0;
  final List<int> setVolumes = <int>[];

  @override
  bool ringing = false;
  bool answerPermission = true;
  bool readPhonePermission = true;
  Object? acceptError;
  Object? endError;
  int acceptCalls = 0;
  int endCalls = 0;

  final List<NotificationContent> notifications = <NotificationContent>[];
  final List<bool> bleScanCalls = <bool>[];
  int registerEffectsCalls = 0;
  int unregisterEffectsCalls = 0;
  String shizukuLabel = '已授权';

  @override
  Future<String?> deviceName(String address) async {
    deviceNameAddresses.add(address);
    if (deviceNameError != null) {
      throw deviceNameError!;
    }
    return deviceNameValue;
  }

  @override
  Future<bool> isSystemConnected(String address) async {
    systemConnectedAddresses.add(address);
    return systemConnected;
  }

  @override
  Future<void> cancelDiscovery() async {
    cancelCalls++;
    if (cancelError != null) {
      throw cancelError!;
    }
  }

  @override
  void setAclListenerEnabled(bool enabled) => aclCalls.add(enabled);

  @override
  void stopSelf() => stopSelfCalls++;

  @override
  Future<void> dispatchMediaKey(MediaKey key) async => mediaKeys.add(key);

  @override
  int getMusicVolume() {
    getVolumeCalls++;
    return musicVolume;
  }

  @override
  Future<void> setMusicVolume(int volume) async {
    setVolumes.add(volume);
    musicVolume = volume;
  }

  @override
  bool hasAnswerPhoneCallsPermission() => answerPermission;

  @override
  bool hasReadPhoneStatePermission() => readPhonePermission;

  @override
  Future<void> acceptRingingCall() async {
    acceptCalls++;
    if (acceptError != null) {
      throw acceptError!;
    }
  }

  @override
  Future<void> endCall() async {
    endCalls++;
    if (endError != null) {
      throw endError!;
    }
  }

  @override
  Future<void> updateNotification(NotificationContent content) async {
    notifications.add(content);
  }

  @override
  Future<void> setBleScanning(bool enabled) async {
    bleScanCalls.add(enabled);
  }

  @override
  void registerEffects() => registerEffectsCalls++;

  @override
  void unregisterEffects() => unregisterEffectsCalls++;

  @override
  String shizukuStateLabel() => shizukuLabel;
}

class _FakeEffectsBackend implements EffectsBackend {
  int probeCalls = 0;
  final List<int> attached = <int>[];
  final List<int> released = <int>[];
  final List<String> calls = <String>[];

  @override
  ProbeOutcome probe() {
    probeCalls++;
    return const ProbeOutcome.success(
      EffectSpec(
        freqsHz: <int>[60, 230, 910, 3600, 14000],
        minMb: -1500,
        maxMb: 1500,
      ),
    );
  }

  @override
  EffectChainSupport attach(int session) {
    attached.add(session);
    return const EffectChainSupport(eq: true, bass: false, virt: false);
  }

  @override
  void release(int session) {
    released.add(session);
  }

  @override
  bool get bassStrengthSupported => false;

  @override
  bool get virtStrengthSupported => false;

  @override
  int get equalizerBandCount => 5;

  @override
  void eqSetEnabled(int session, bool enabled) =>
      calls.add('eq:$session:$enabled');

  @override
  void eqSetBandLevel(int session, int band, int level) =>
      calls.add('band:$session:$band:$level');

  @override
  void bassSetStrength(int session, int strength) {}

  @override
  void bassSetEnabled(int session, bool enabled) {}

  @override
  void virtSetStrength(int session, int strength) {}

  @override
  void virtSetEnabled(int session, bool enabled) {}
}

class _Env {
  _Env({bool runOnCreate = true, int startNow = 100000}) : now = startNow {
    prefs = InMemoryKeyValueStore();
    store = PodsStore(store: prefs, clock: () => now);
    link = _FakeLink();
    controller = PodsController(store: store);
    gestures = Gestures(store: prefs, log: store.log);
    backend = _FakeEffectsBackend();
    effects = EffectsCore(store: prefs, log: store.log, backend: backend);
    platform = _FakePlatform();
    sleepDelays = <int>[];
    engine = PodsServiceEngine(
      store: store,
      controller: controller,
      gestures: gestures,
      effects: effects,
      link: link,
      platform: platform,
      clock: () => now,
      sleep: (int ms) async {
        sleepDelays.add(ms);
        now += ms;
      },
    );
    if (runOnCreate) {
      engine.onCreate();
    }
  }

  int now;
  late final InMemoryKeyValueStore prefs;
  late final PodsStore store;
  late final _FakeLink link;
  late final PodsController controller;
  late final Gestures gestures;
  late final _FakeEffectsBackend backend;
  late final EffectsCore effects;
  late final _FakePlatform platform;
  late final List<int> sleepDelays;
  late final PodsServiceEngine engine;

  Future<void> pump() async {
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
  }
}

List<String> _logMessages(PodsStore store) => store.state.logs.map((String l) {
      final int i = l.indexOf('] ');
      return i >= 0 ? l.substring(i + 2) : l;
    }).toList();

const HeadSample _s1 = HeadSample(o1: 0, o2: 1, o3: 2, ax: 3, ay: 4);
const HeadSample _s2 = HeadSample(o1: 10, o2: 5, o3: 6, ax: 7, ay: 8);
const HeadSample _s3 = HeadSample(o1: 0, o2: 9, o3: 9, ax: 9, ay: 9);
const HeadSample _s4 = HeadSample(o1: 10, o2: 11, o3: 12, ax: 13, ay: 14);

void main() {
  group('lifecycle', () {
    test('onCreate wires controller link, registers effects, sets shizuku', () {
      final _Env env = _Env(runOnCreate: false);
      expect(env.controller.link, isNull);
      expect(env.platform.registerEffectsCalls, 0);
      expect(env.effects.ui.probed, isFalse);
      env.platform.shizukuLabel = '已授权';

      env.engine.onCreate();

      expect(env.controller.link, same(env.link));
      expect(env.platform.registerEffectsCalls, 1);
      expect(env.backend.probeCalls, 1);
      expect(env.effects.ui.probed, isTrue);
      expect(env.store.state.shizuku, '已授权');
      expect(env.platform.notifications, isEmpty);
    });

    test('onDestroy cleans up link, ACL, BLE, volume, effects', () async {
      final _Env env = _Env();
      env.platform.musicVolume = 8;
      await env.engine.onConversation(1);
      expect(env.platform.setVolumes, <int>[2]);
      env.effects.setEnabled(true);
      expect(env.effects.ui.sessions, 1);
      env.link.isConnected = true;
      final int notifBefore = env.platform.notifications.length;

      env.engine.onDestroy();

      expect(env.platform.setVolumes, <int>[2, 8]);
      expect(env.engine.duckedFrom, isNull);
      expect(env.platform.aclCalls, <bool>[false]);
      expect(env.platform.bleScanCalls, <bool>[false]);
      expect(env.link.closeCalls, 1);
      expect(env.link.isConnected, isFalse);
      expect(env.controller.link, isNull);
      expect(env.backend.released, <int>[0]);
      expect(env.effects.ui.sessions, 0);
      expect(env.platform.unregisterEffectsCalls, 1);
      expect(env.platform.notifications.length, notifBefore);
    });

    test('onDestroy without active ducking does not touch music volume', () {
      final _Env env = _Env();
      env.engine.onDestroy();
      expect(env.platform.setVolumes, isEmpty);
    });
  });

  group('connect', () {
    test('success remembers device, updates state and notifications', () async {
      final _Env env = _Env();
      env.platform.deviceNameValue = 'My Pods';
      env.link.onConnect = (String address) async => const LinkConnectResult(
            ok: true,
            transport: Transport.shizuku,
            verified: true,
          );
      const String addr = 'AA:BB:CC:DD:EE:FF';

      await env.engine.connect(addr);

      expect(env.link.connectAddresses, <String>[addr]);
      expect(env.platform.cancelCalls, 1);
      expect(env.platform.deviceNameAddresses, <String>[addr]);
      expect(env.sleepDelays, isEmpty);
      expect(env.prefs.getString('addr', ''), addr);
      expect(env.prefs.getString('name', ''), 'My Pods');
      final PodsUi s = env.store.state;
      expect(s.connected, isTrue);
      expect(s.connecting, isFalse);
      expect(s.status, '已连接 · Shizuku');
      expect(s.transport, Transport.shizuku);
      expect(s.transportDegraded, isFalse);
      expect(s.deviceName, 'My Pods');
      expect(s.deviceAddress, addr);
      expect(env.platform.bleScanCalls, <bool>[false]);
      expect(env.platform.notifications, hasLength(2));
      expect(env.platform.notifications.first.text, '连接中…');
      expect(env.platform.notifications.first.showActions, isFalse);
      expect(
        env.platform.notifications.last.text,
        '左 --  右 --  盒 -- · — · Shizuku',
      );
      expect(env.platform.notifications.last.showActions, isTrue);
      expect(
        env.platform.notifications.last.actions
            .map((NotificationAction a) => a.label)
            .toList(),
        <String>['降噪', '通透', '自适应'],
      );
      expect(
        env.platform.notifications.last.actions
            .map((NotificationAction a) => a.code)
            .toList(),
        <int>[2, 3, 4],
      );
    });

    test(
        'deviceName null falls back to AirPods; cancelDiscovery error is swallowed',
        () async {
      final _Env env = _Env();
      env.platform.deviceNameValue = null;
      env.platform.cancelError = StateError('denied');
      env.link.onConnect = (String address) async => const LinkConnectResult(
            ok: true,
            transport: Transport.reflection,
            verified: true,
          );

      await env.engine.connect('11:22:33:44:55:66');

      expect(env.store.state.deviceName, 'AirPods');
      expect(env.prefs.getString('name', ''), 'AirPods');
      expect(env.store.state.status, '已连接 · 反射');
      expect(env.store.state.connected, isTrue);
    });

    test('unverified connection reports timeout status', () async {
      final _Env env = _Env();
      env.platform.deviceNameValue = 'Pods';
      env.link.onConnect = (String address) async => const LinkConnectResult(
            ok: true,
            transport: Transport.reflection,
            verified: false,
          );

      await env.engine.connect('AA:BB');

      final PodsUi s = env.store.state;
      expect(s.connected, isTrue);
      expect(s.status, '已连接但未确认：2.2s 内没有回包');
      expect(s.transport, Transport.reflection);
      expect(s.transportDegraded, isFalse);
    });

    test('failure logs each attempt and diagnostics', () async {
      final _Env env = _Env();
      env.platform.deviceNameValue = 'Pods';
      env.link.defaultResult = _failResult;
      env.link.diagnosticsResult = '诊断内容';

      await env.engine.connect('AA:BB', attempts: 3);

      expect(env.link.connectCalls, 3);
      expect(env.sleepDelays, <int>[2500, 2500]);
      expect(env.platform.cancelCalls, 1);
      expect(env.link.diagnosticsCalls, 1);
      expect(env.link.diagnosticsAddress, 'AA:BB');
      expect(env.prefs.getString('addr', ''), '');
      expect(
        _logMessages(env.store),
        <String>[
          '第 1/3 次连接失败',
          '第 2/3 次连接失败',
          '第 3/3 次连接失败',
          '—— 设备与接口诊断 ——\n诊断内容',
        ],
      );
      final PodsUi s = env.store.state;
      expect(s.connected, isFalse);
      expect(s.connecting, isFalse);
      expect(s.transport, Transport.none);
      expect(
        s.status,
        'AACP 连接失败（已切换到 BLE 电量兜底，详情见「诊断」页）',
      );
      expect(env.platform.bleScanCalls, <bool>[true]);
      expect(env.platform.notifications, hasLength(2));
      expect(env.platform.notifications.last.text, s.status);
      expect(env.platform.notifications.last.showActions, isFalse);
    });

    test('retry succeeds on third attempt after two sleeps', () async {
      final _Env env = _Env();
      env.link.onConnect = (String address) async {
        if (env.link.connectCalls < 3) {
          return _failResult;
        }
        return const LinkConnectResult(
          ok: true,
          transport: Transport.shizuku,
          verified: true,
        );
      };

      await env.engine.connect('AA:BB', attempts: 3);

      expect(env.link.connectCalls, 3);
      expect(env.sleepDelays, <int>[2500, 2500]);
      expect(
        _logMessages(env.store),
        <String>['第 1/3 次连接失败', '第 2/3 次连接失败'],
      );
      expect(env.prefs.getString('addr', ''), 'AA:BB');
      expect(env.store.state.connected, isTrue);
      expect(env.store.state.status, '已连接 · Shizuku');
      expect(env.link.diagnosticsCalls, 0);
    });

    test('null address or missing adapter sets bluetooth unavailable',
        () async {
      final _Env env = _Env();
      env.store.update((PodsUi it) => it.copyWith(status: '旧状态'));

      await env.engine.connect(null);
      expect(env.store.state.status, '蓝牙不可用');
      expect(env.platform.deviceNameAddresses, isEmpty);

      env.platform.hasAdapter = false;
      await env.engine.connect('AA:BB');
      expect(env.store.state.status, '蓝牙不可用');
      expect(env.platform.deviceNameAddresses, isEmpty);
      expect(env.link.connectCalls, 0);
    });

    test('guards when already connected or connecting', () async {
      final _Env env = _Env();
      env.link.isConnected = true;
      env.store.update((PodsUi it) => it.copyWith(status: '已连接 · Shizuku'));

      await env.engine.connect('AA:BB');
      expect(env.platform.deviceNameAddresses, isEmpty);
      expect(env.store.state.status, '已连接 · Shizuku');

      final _Env env2 = _Env();
      env2.store.update(
        (PodsUi it) => it.copyWith(connecting: true, status: '连接中…'),
      );
      await env2.engine.connect('AA:BB');
      expect(env2.platform.deviceNameAddresses, isEmpty);
      expect(env2.store.state.status, '连接中…');
      expect(env2.link.connectCalls, 0);
    });

    test('invalid address logs and leaves state unchanged', () async {
      final _Env env = _Env();
      env.platform.deviceNameError = StateError('bad address');

      await env.engine.connect('not-a-mac');

      expect(_logMessages(env.store), <String>['无效地址: bad address']);
      expect(env.store.state.status, '未连接');
      expect(env.store.state.connecting, isFalse);
      expect(env.link.connectCalls, 0);
      expect(env.platform.notifications, isEmpty);
    });
  });

  group('disconnect / mode', () {
    test('disconnect while not in standby stops self without scan or notif',
        () {
      final _Env env = _Env();
      env.link.isConnected = true;
      env.store.update(
        (PodsUi it) => it.copyWith(
          connected: true,
          status: '已连接 · Shizuku',
          deviceName: 'Pods',
          noise: NoiseMode.anc,
          head: _s1,
          headUpdatedAtMs: 123,
          headTracking: true,
          battery: const <Part, Battery>{
            Part.left: Battery(50, Charge.charging),
          },
          transport: Transport.shizuku,
          transportDegraded: true,
        ),
      );

      env.engine.disconnect();

      expect(env.link.closeCalls, 1);
      expect(env.link.isConnected, isFalse);
      expect(env.platform.stopSelfCalls, 1);
      expect(env.platform.bleScanCalls, isEmpty);
      expect(env.platform.notifications, isEmpty);
      final PodsUi s = env.store.state;
      expect(s.connected, isFalse);
      expect(s.connecting, isFalse);
      expect(s.status, '已断开');
      expect(s.headTracking, isFalse);
      expect(s.head, isNull);
      expect(s.headUpdatedAtMs, isNull);
      expect(s.battery, isEmpty);
      expect(s.transport, Transport.none);
      expect(s.transportDegraded, isFalse);
      expect(s.deviceName, 'Pods');
      expect(s.noise, NoiseMode.anc);
    });

    test('disconnect while standby keeps service and refreshes scan/notif', () {
      final _Env env = _Env();
      env.link.isConnected = true;
      env.store.update(
        (PodsUi it) => it.copyWith(
          connected: true,
          standby: true,
          status: '已连接 · Shizuku',
          deviceName: 'Pods',
          transport: Transport.shizuku,
        ),
      );

      env.engine.disconnect();

      expect(env.platform.stopSelfCalls, 0);
      expect(env.platform.bleScanCalls, <bool>[true]);
      expect(env.platform.notifications, hasLength(1));
      expect(env.platform.notifications.single.text, '已断开');
      expect(env.platform.notifications.single.title, 'Pods');
      expect(env.platform.notifications.single.showActions, isFalse);
      expect(env.store.state.connected, isFalse);
    });

    test('handleMode sends known mode and ignores unknown/missing', () {
      final _Env env = _Env();
      env.link.isConnected = true;

      env.engine.handleMode(2);
      expect(env.link.sent.single, Aap.setNoiseMode(NoiseMode.anc));
      expect(
        _logMessages(env.store).last,
        '请求切换降噪模式：降噪（等待 AirPods 确认）',
      );
      expect(env.store.state.noise, isNull);

      env.engine.handleMode(0);
      env.engine.handleMode(99);
      expect(env.link.sent, hasLength(1));
      expect(env.store.state.logs, hasLength(1));
    });
  });

  group('standby / ACL', () {
    test('enterStandby persists setting, enables ACL, updates scan and notif',
        () async {
      final _Env env = _Env();

      await env.engine.enterStandby();

      expect(env.store.state.standby, isTrue);
      expect(env.prefs.getBool('standby', false), isTrue);
      expect(env.prefs.getBool('autoPause', false), isTrue);
      expect(env.platform.aclCalls, <bool>[true]);
      expect(env.engine.aclRegistered, isTrue);
      expect(
        env.store.state.status,
        '待命：AirPods 连上手机后自动接管',
      );
      expect(env.platform.systemConnectedAddresses, isEmpty);
      expect(env.platform.bleScanCalls, <bool>[true]);
      expect(env.platform.notifications, hasLength(1));
      expect(
        env.platform.notifications.single.text,
        '待命：AirPods 连上手机后自动接管',
      );
      expect(env.platform.notifications.single.title, 'PodsBridge');
    });

    test('enterStandby keeps connected state and does not auto-connect',
        () async {
      final _Env env = _Env();
      env.store.update(
        (PodsUi it) => it.copyWith(
          connected: true,
          status: '已连接 · Shizuku',
          deviceAddress: 'AA:BB',
          deviceName: 'Pods',
          transport: Transport.shizuku,
        ),
      );
      env.platform.systemConnected = true;

      await env.engine.enterStandby();

      expect(env.store.state.status, '已连接 · Shizuku');
      expect(env.store.state.connected, isTrue);
      expect(env.platform.systemConnectedAddresses, isEmpty);
      expect(env.link.connectCalls, 0);
      expect(env.platform.bleScanCalls, <bool>[false]);
      expect(env.platform.notifications.single.showActions, isTrue);
      expect(env.platform.notifications.single.text, contains('· Shizuku'));
    });

    test('enterStandby auto-connects with 3 attempts when system connected',
        () async {
      final _Env env = _Env();
      env.store.update(
        (PodsUi it) => it.copyWith(
          deviceAddress: 'AA:BB',
          deviceName: 'Old Name',
        ),
      );
      env.platform.systemConnected = true;
      env.platform.deviceNameValue = 'New Name';
      env.link.onConnect = (String address) async {
        if (env.link.connectCalls < 3) {
          return _failResult;
        }
        return const LinkConnectResult(
          ok: true,
          transport: Transport.shizuku,
          verified: true,
        );
      };

      await env.engine.enterStandby();

      expect(env.platform.systemConnectedAddresses, <String>['AA:BB']);
      expect(env.link.connectCalls, 3);
      expect(env.sleepDelays, <int>[2500, 2500]);
      expect(env.store.state.standby, isTrue);
      expect(env.store.state.connected, isTrue);
      expect(env.store.state.deviceName, 'New Name');
      expect(env.store.state.status, '已连接 · Shizuku');
      expect(env.platform.bleScanCalls.last, isFalse);
      expect(env.platform.notifications, hasLength(3));
    });

    test('enterStandby does not duplicate ACL registration', () async {
      final _Env env = _Env();
      await env.engine.enterStandby();
      await env.engine.enterStandby();
      expect(env.platform.aclCalls, <bool>[true]);
    });

    test('stopStandby preserves legacy connected-state quirk', () async {
      final _Env env = _Env();
      env.link.isConnected = true;
      env.store.update(
        (PodsUi it) => it.copyWith(
          connected: true,
          status: '已连接 · Shizuku',
          deviceName: 'Pods',
          transport: Transport.shizuku,
        ),
      );
      await env.engine.enterStandby();
      final int notifBefore = env.platform.notifications.length;
      final int scanBefore = env.platform.bleScanCalls.length;

      await env.engine.stopStandby();

      expect(env.store.state.standby, isFalse);
      expect(env.prefs.getBool('standby', true), isFalse);
      expect(env.engine.aclRegistered, isFalse);
      expect(env.platform.aclCalls, <bool>[true, false]);
      expect(env.link.closeCalls, 1);
      expect(env.platform.bleScanCalls.length, scanBefore + 1);
      expect(env.platform.bleScanCalls.last, isFalse);
      expect(env.platform.stopSelfCalls, 1);
      expect(env.platform.notifications.length, notifBefore);
      expect(env.store.state.connected, isTrue);
      expect(env.store.state.status, '已连接 · Shizuku');
      expect(env.store.state.transport, Transport.shizuku);
    });

    test('ACL connect ignores empty saved address and other devices', () async {
      final _Env env = _Env();

      env.engine.onAclConnected('AA:BB');
      await env.pump();
      expect(env.link.connectCalls, 0);
      expect(env.store.state.logs, isEmpty);

      env.store.update((PodsUi it) => it.copyWith(deviceAddress: 'AA:BB'));
      env.engine.onAclConnected('11:22');
      await env.pump();
      expect(env.link.connectCalls, 0);
      expect(env.link.connectAddresses, isEmpty);
      expect(env.store.state.logs, isEmpty);
    });

    test('ACL connect matches saved address case-insensitively with 3 attempts',
        () async {
      final _Env env = _Env();
      env.store.update(
        (PodsUi it) => it.copyWith(deviceAddress: 'AA:BB:CC:DD:EE:FF'),
      );
      env.link.onConnect = (String address) async {
        if (env.link.connectCalls < 3) {
          return _failResult;
        }
        return const LinkConnectResult(
          ok: true,
          transport: Transport.shizuku,
          verified: true,
        );
      };

      env.engine.onAclConnected('aa:bb:cc:dd:ee:ff');
      await env.pump();

      expect(env.link.connectAddresses, <String>[
        'aa:bb:cc:dd:ee:ff',
        'aa:bb:cc:dd:ee:ff',
        'aa:bb:cc:dd:ee:ff',
      ]);
      expect(env.sleepDelays, <int>[2500, 2500]);
      expect(
        _logMessages(env.store),
        <String>[
          '检测到 AirPods 已连上手机，准备接管',
          '第 1/3 次连接失败',
          '第 2/3 次连接失败',
        ],
      );
      expect(env.store.state.connected, isTrue);
      expect(env.store.state.status, '已连接 · Shizuku');
    });

    test('ACL disconnect matches saved address and preserves battery/transport',
        () {
      final _Env env = _Env();
      env.link.isConnected = true;
      env.store.update(
        (PodsUi it) => it.copyWith(
          deviceAddress: 'AA:BB:CC:DD:EE:FF',
          connected: true,
          status: '已连接 · Shizuku',
          headTracking: true,
          head: _s1,
          headUpdatedAtMs: 55,
          battery: const <Part, Battery>{
            Part.left: Battery(80, Charge.charging),
          },
          transport: Transport.shizuku,
        ),
      );

      env.engine.onAclDisconnected('11:22:33:44:55:66');
      expect(env.store.state.logs, isEmpty);
      expect(env.link.closeCalls, 0);
      expect(env.store.state.connected, isTrue);

      env.engine.onAclDisconnected('aa:bb:cc:dd:ee:ff');

      expect(
        _logMessages(env.store),
        <String>['AirPods 已与手机断开'],
      );
      expect(env.link.closeCalls, 1);
      final PodsUi s = env.store.state;
      expect(s.connected, isFalse);
      expect(s.connecting, isFalse);
      expect(s.status, '待命：AirPods 连上手机后自动接管');
      expect(s.headTracking, isFalse);
      expect(s.head, isNull);
      expect(s.headUpdatedAtMs, isNull);
      expect(s.battery.keys, <Part>[Part.left]);
      expect(s.transport, Transport.shizuku);
      expect(env.platform.bleScanCalls, <bool>[true]);
      expect(env.platform.notifications, hasLength(1));
      expect(
        env.platform.notifications.single.text,
        '左 80%  右 --  盒 -- · BLE',
      );
    });

    test('ACL disconnect without address assumes caller matched', () {
      final _Env env = _Env();
      env.store.update(
        (PodsUi it) => it.copyWith(deviceAddress: 'AA:BB', connected: true),
      );
      env.engine.onAclDisconnected();
      expect(env.link.closeCalls, 1);
      expect(env.store.state.connected, isFalse);
    });
  });

  group('AapEvent handling', () {
    test('Batt merges map preserving existing key order and refreshes notif',
        () async {
      final _Env env = _Env();
      env.store.update(
        (PodsUi it) => it.copyWith(
          connected: true,
          transport: Transport.shizuku,
          noise: NoiseMode.anc,
          battery: const <Part, Battery>{
            Part.left: Battery(10, Charge.charging),
          },
        ),
      );

      await env.engine.handle(
        const Batt(<Part, Battery>{
          Part.right: Battery(20, Charge.discharging),
          Part.left: Battery(30, Charge.unknown),
        }),
      );

      expect(
        env.store.state.battery.keys.toList(),
        <Part>[Part.left, Part.right],
      );
      expect(env.store.state.battery[Part.left],
          const Battery(30, Charge.unknown));
      expect(
        env.store.state.battery[Part.right],
        const Battery(20, Charge.discharging),
      );
      expect(env.platform.notifications, hasLength(1));
      expect(
        env.platform.notifications.single.text,
        '左 30%  右 20%  盒 -- · 降噪 · Shizuku',
      );
    });

    test('Noise logs known mode, keeps old on unknown, refreshes notif',
        () async {
      final _Env env = _Env();
      env.store.update((PodsUi it) => it.copyWith(noise: NoiseMode.anc));

      await env.engine.handle(const Noise(NoiseMode.transparency, 3));
      expect(env.store.state.noise, NoiseMode.transparency);
      expect(
        _logMessages(env.store),
        <String>['AirPods 确认噪声模式：通透'],
      );
      expect(env.platform.notifications, hasLength(1));

      await env.engine.handle(const Noise(null, 99));
      expect(env.store.state.noise, NoiseMode.transparency);
      expect(_logMessages(env.store), hasLength(1));
      expect(env.platform.notifications, hasLength(2));
    });

    test('CaEnabled, AdaptiveLvl, Metadata update state', () async {
      final _Env env = _Env();
      const Meta meta = Meta(
        name: 'AirPods Pro',
        model: 'A3047',
        manufacturer: 'Apple',
        serial: 'X',
        firmware: '7A305',
      );

      await env.engine.handle(const CaEnabled(true));
      expect(env.store.state.convAware, isTrue);
      await env.engine.handle(const CaEnabled(false));
      expect(env.store.state.convAware, isFalse);
      await env.engine.handle(const AdaptiveLvl(77));
      expect(env.store.state.adaptiveLevel, 77);
      await env.engine.handle(const Metadata(meta));
      expect(env.store.state.meta, meta);
    });

    test('CustomEq updates all fields', () async {
      final _Env env = _Env();
      await env.engine.handle(const CustomEq(true, 10, 20, 30));
      expect(env.store.state.eqOn, isTrue);
      expect(env.store.state.eqLow, 10);
      expect(env.store.state.eqMid, 20);
      expect(env.store.state.eqHigh, 30);
    });

    test('Other logs opcode with Java %04X formatting', () async {
      final _Env env = _Env();
      await env.engine.handle(const Other(-1, '00 01 02'));
      await env.engine.handle(const Other(0x123, 'ab'));

      expect(
        _logMessages(env.store),
        <String>[
          '未识别包 op=0xFFFFFFFF 00 01 02',
          '未识别包 op=0x0123 ab',
        ],
      );
    });

    test('HeadRaw logs on every undecodable frame while head is null',
        () async {
      final _Env env = _Env();
      await env.engine.handle(const HeadRaw('AA BB'));
      await env.engine.handle(const HeadRaw('CC DD'));

      expect(env.store.state.headRaw, 'CC DD');
      expect(
        _logMessages(env.store),
        <String>[
          '收到 0x0017 但未能解出字段，原帧已保存到「头部」页',
          '收到 0x0017 但未能解出字段，原帧已保存到「头部」页',
        ],
      );

      await env.engine.handle(const Head(_s1, 'DD EE'));
      expect(env.store.state.headRaw, 'DD EE');
      expect(env.store.state.head, _s1);
      await env.engine.handle(const HeadRaw('FF 00'));
      expect(env.store.state.headRaw, 'FF 00');
      expect(_logMessages(env.store), hasLength(2));
    });
  });

  group('onEar', () {
    test('does nothing when autoPause is disabled', () async {
      final _Env env = _Env();
      env.store.update((PodsUi it) => it.copyWith(autoPause: false));
      env.platform.isMusicActive = true;

      await env.engine.handle(const EarDet(Ear.out, Ear.out));

      expect(env.store.state.ear, (Ear.out, Ear.out));
      expect(env.platform.mediaKeys, isEmpty);
      expect(env.engine.pausedByUs, isFalse);
    });

    test('pauses when both removed and resumes when one returns', () async {
      final _Env env = _Env();
      env.platform.isMusicActive = true;

      await env.engine.handle(const EarDet(Ear.inEar, Ear.out));
      expect(env.platform.mediaKeys, isEmpty);

      await env.engine.handle(const EarDet(Ear.inCase, Ear.unknown));
      expect(env.platform.mediaKeys, <MediaKey>[MediaKey.pause]);
      expect(env.engine.pausedByUs, isTrue);

      await env.engine.handle(const EarDet(Ear.inEar, Ear.out));
      expect(
        env.platform.mediaKeys,
        <MediaKey>[MediaKey.pause, MediaKey.play],
      );
      expect(env.engine.pausedByUs, isFalse);
    });

    test(
        'does not pause when music is inactive; does not resume if not paused by us',
        () async {
      final _Env env = _Env();
      env.platform.isMusicActive = false;

      await env.engine.handle(const EarDet(Ear.out, Ear.out));
      expect(env.platform.mediaKeys, isEmpty);
      expect(env.engine.pausedByUs, isFalse);

      env.platform.isMusicActive = true;
      await env.engine.handle(const EarDet(Ear.inEar, Ear.inEar));
      expect(env.platform.mediaKeys, isEmpty);
    });

    test(
        'pauseOnAnyRemoval pauses with one earbud out and resumes when both in',
        () async {
      final _Env env = _Env();
      env.store.update((PodsUi it) => it.copyWith(pauseOnAnyRemoval: true));
      env.platform.isMusicActive = true;

      await env.engine.handle(const EarDet(Ear.inEar, Ear.out));
      expect(env.platform.mediaKeys, <MediaKey>[MediaKey.pause]);

      await env.engine.handle(const EarDet(Ear.inEar, Ear.inEar));
      expect(
        env.platform.mediaKeys,
        <MediaKey>[MediaKey.pause, MediaKey.play],
      );
    });
  });

  group('onConversation', () {
    test('ducks once per speech, restores on 3 and >= 8, ignores 0/4-7',
        () async {
      final _Env env = _Env();
      env.platform.musicVolume = 8;

      await env.engine.handle(const CaLevel(1));
      expect(env.platform.setVolumes, <int>[2]);
      expect(env.engine.duckedFrom, 8);
      expect(env.platform.musicVolume, 2);

      await env.engine.handle(const CaLevel(2));
      expect(env.platform.setVolumes, <int>[2]);

      await env.engine.handle(const CaLevel(5));
      expect(env.platform.setVolumes, <int>[2]);
      expect(env.engine.duckedFrom, 8);

      await env.engine.handle(const CaLevel(3));
      expect(env.platform.setVolumes, <int>[2, 8]);
      expect(env.engine.duckedFrom, isNull);
      expect(env.platform.musicVolume, 8);

      await env.engine.handle(const CaLevel(1));
      expect(env.platform.setVolumes, <int>[2, 8, 2]);
      await env.engine.handle(const CaLevel(8));
      expect(env.platform.setVolumes, <int>[2, 8, 2, 8]);
      expect(env.engine.duckedFrom, isNull);
    });

    test('duck formula max(1, (cur * 0.25).toInt()) including cur=0 and cur=2',
        () async {
      final _Env zero = _Env();
      zero.platform.musicVolume = 0;
      await zero.engine.onConversation(1);
      expect(zero.platform.setVolumes, <int>[1]);

      final _Env two = _Env();
      two.platform.musicVolume = 2;
      await two.engine.onConversation(1);
      expect(two.platform.setVolumes, <int>[1]);

      final _Env three = _Env();
      three.platform.musicVolume = 3;
      await three.engine.onConversation(1);
      expect(three.platform.setVolumes, <int>[1]);

      final _Env eleven = _Env();
      eleven.platform.musicVolume = 11;
      await eleven.engine.onConversation(1);
      expect(eleven.platform.setVolumes, <int>[2]);
    });

    test('caDuck false disables ducking and restore with no duck is no-op',
        () async {
      final _Env env = _Env();
      env.store.update((PodsUi it) => it.copyWith(caDuck: false));
      env.platform.musicVolume = 8;
      await env.engine.onConversation(1);
      expect(env.platform.setVolumes, isEmpty);
      expect(env.platform.getVolumeCalls, 0);

      final _Env env2 = _Env();
      await env2.engine.onConversation(3);
      await env2.engine.onConversation(8);
      expect(env2.platform.setVolumes, isEmpty);
    });
  });

  group('onCtl', () {
    test('maps CLICK_HOLD, PPE_TOGGLE, PPE_CAP, HRM', () {
      final _Env env = _Env();

      env.engine.onCtl(const Ctl(AapCtl.CLICK_HOLD, <int>[1]));
      expect(env.store.state.clickHold, 1);
      env.engine.onCtl(const Ctl(AapCtl.CLICK_HOLD, <int>[]));
      expect(env.store.state.clickHold, 0);

      env.engine.onCtl(const Ctl(AapCtl.PPE_TOGGLE, <int>[1]));
      expect(env.store.state.hearingProtect, isTrue);
      env.engine.onCtl(const Ctl(AapCtl.PPE_TOGGLE, <int>[2]));
      expect(env.store.state.hearingProtect, isFalse);

      env.engine.onCtl(const Ctl(AapCtl.PPE_CAP, <int>[3]));
      expect(env.store.state.ppeCap, 3);

      env.engine.onCtl(const Ctl(AapCtl.HRM, <int>[1]));
      expect(env.store.state.hrm, isTrue);
      env.engine.onCtl(const Ctl(AapCtl.HRM, <int>[0]));
      expect(env.store.state.hrm, isFalse);
    });

    test('HEARING_ASSIST uses old values for missing fields', () {
      final _Env env = _Env();
      env.store.update(
        (PodsUi it) => it.copyWith(
          assistAmp: 70,
          assistTone: 80,
          assistBalance: 90,
        ),
      );

      env.engine.onCtl(const Ctl(AapCtl.HEARING_ASSIST, <int>[]));
      expect(env.store.state.assistAmp, 70);
      expect(env.store.state.assistTone, 80);
      expect(env.store.state.assistBalance, 90);

      env.engine.onCtl(const Ctl(AapCtl.HEARING_ASSIST, <int>[12]));
      expect(env.store.state.assistAmp, 12);
      expect(env.store.state.assistTone, 80);
      expect(env.store.state.assistBalance, 90);

      env.engine.onCtl(const Ctl(AapCtl.HEARING_ASSIST, <int>[1, 2, 3, 4]));
      expect(env.store.state.assistAmp, 1);
      expect(env.store.state.assistTone, 2);
      expect(env.store.state.assistBalance, 3);
    });

    test('unknown control ids log with Kotlin joinToString formatting', () {
      final _Env env = _Env();

      env.engine.onCtl(const Ctl(0x99, <int>[1, 2]));
      env.engine.onCtl(const Ctl(0x0A, <int>[]));
      env.engine.onCtl(const Ctl(0x05, <int>[7]));

      expect(
        _logMessages(env.store),
        <String>[
          '控制回包 id=0x99 1, 2',
          '控制回包 id=0x0A ',
          '控制回包 id=0x05 7',
        ],
      );
    });
  });

  group('onHead', () {
    test('throttles head updates strictly over 60ms but feeds gestures always',
        () async {
      final _Env env = _Env();
      env.now = 1000;

      await env.engine.handle(const Head(_s1, 'r1'));
      expect(env.store.state.head, _s1);
      expect(env.store.state.headUpdatedAtMs, 1000);

      env.now = 1060;
      await env.engine.handle(const Head(_s2, 'r2'));
      expect(env.store.state.head, _s1);
      expect(env.store.state.headUpdatedAtMs, 1000);
      expect(env.store.state.headRaw, 'r2');

      env.now = 1061;
      await env.engine.handle(const Head(_s2, 'r3'));
      expect(env.store.state.head, _s2);
      expect(env.store.state.headUpdatedAtMs, 1061);
      expect(env.store.state.headRaw, 'r3');
    });

    test('gesture is detected even when head sample is throttled', () async {
      final _Env env = _Env();
      env.gestures.nod = const GestureProfile(axis: 0, thr: 2);
      env.now = 1000;

      await env.engine.handle(const Head(_s1, 'a')); // o1=0
      env.now = 1050;
      await env.engine.handle(const Head(_s2, 'b')); // o1=10
      env.now = 1100;
      await env.engine.handle(const Head(_s3, 'c')); // o1=0
      expect(env.store.state.head, _s3);
      expect(env.store.state.headUpdatedAtMs, 1100);

      env.now = 1110;
      await env.engine.handle(const Head(_s4, 'd')); // o1=10, throttled
      expect(env.store.state.head, _s3);
      expect(env.store.state.headUpdatedAtMs, 1100);
      expect(env.store.state.headRaw, 'd');
      expect(
        _logMessages(env.store).last,
        '识别到手势: 点头',
      );
    });

    test('nod during ringing accepts call then stops head tracking', () async {
      final _Env env = _Env();
      env.gestures.nod = const GestureProfile(axis: 0, thr: 2);
      env.store.update(
        (PodsUi it) => it.copyWith(connected: true, gestureCalls: true),
      );
      env.link.isConnected = true;
      env.engine.onCallStateChanged(true);
      expect(env.link.sent.single, Aap.START_HEAD_TRACKING);
      expect(env.store.state.headTracking, isTrue);
      env.now = 1000;

      await env.engine.handle(const Head(_s1, 'a'));
      env.now = 1050;
      await env.engine.handle(const Head(_s2, 'b'));
      env.now = 1100;
      await env.engine.handle(const Head(_s3, 'c'));
      env.now = 1110;
      await env.engine.handle(const Head(_s4, 'd'));

      expect(env.platform.acceptCalls, 1);
      expect(env.platform.endCalls, 0);
      expect(env.link.sent.last, Aap.STOP_HEAD_TRACKING);
      expect(env.store.state.headTracking, isFalse);
      expect(
        _logMessages(env.store).last,
        '已请求停止头部数据流',
      );
    });

    test('shake during ringing ends call', () async {
      final _Env env = _Env();
      env.gestures.shake = const GestureProfile(axis: 0, thr: 2);
      env.store.update(
        (PodsUi it) => it.copyWith(connected: true, gestureCalls: true),
      );
      env.link.isConnected = true;
      env.engine.onCallStateChanged(true);
      env.now = 1000;

      await env.engine.handle(const Head(_s1, 'a'));
      env.now = 1050;
      await env.engine.handle(const Head(_s2, 'b'));
      env.now = 1100;
      await env.engine.handle(const Head(_s3, 'c'));
      env.now = 1110;
      await env.engine.handle(const Head(_s4, 'd'));

      expect(env.platform.endCalls, 1);
      expect(env.platform.acceptCalls, 0);
      expect(
        _logMessages(env.store),
        contains('识别到手势: 摇头'),
      );
      expect(env.link.sent.last, Aap.STOP_HEAD_TRACKING);
    });

    test('gesture without ringing, gestureCalls or permission does nothing',
        () async {
      Future<void> triggerGesture(_Env env) async {
        env.now = 1000;
        await env.engine.handle(const Head(_s1, 'a'));
        env.now = 1050;
        await env.engine.handle(const Head(_s2, 'b'));
        env.now = 1100;
        await env.engine.handle(const Head(_s3, 'c'));
        env.now = 1110;
        await env.engine.handle(const Head(_s4, 'd'));
      }

      final _Env notRinging = _Env();
      notRinging.gestures.nod = const GestureProfile(axis: 0, thr: 2);
      notRinging.store.update(
        (PodsUi it) => it.copyWith(connected: true, gestureCalls: true),
      );
      notRinging.link.isConnected = true;
      await triggerGesture(notRinging);
      expect(notRinging.platform.acceptCalls, 0);
      expect(notRinging.link.sent, isEmpty);
      expect(
        _logMessages(notRinging.store),
        <String>['识别到手势: 点头'],
      );

      final _Env noCalls = _Env();
      noCalls.gestures.nod = const GestureProfile(axis: 0, thr: 2);
      noCalls.store.update(
        (PodsUi it) => it.copyWith(connected: true, gestureCalls: false),
      );
      noCalls.link.isConnected = true;
      noCalls.engine.onCallStateChanged(true);
      expect(noCalls.link.sent, isEmpty);
      await triggerGesture(noCalls);
      expect(noCalls.platform.acceptCalls, 0);
      expect(noCalls.link.sent, isEmpty);

      final _Env noPerm = _Env();
      noPerm.gestures.nod = const GestureProfile(axis: 0, thr: 2);
      noPerm.store.update(
        (PodsUi it) => it.copyWith(connected: true, gestureCalls: true),
      );
      noPerm.link.isConnected = true;
      noPerm.platform.answerPermission = false;
      noPerm.engine.onCallStateChanged(true);
      noPerm.link.sent.clear();
      await triggerGesture(noPerm);
      expect(noPerm.platform.acceptCalls, 0);
      expect(noPerm.link.sent, isEmpty);
    });

    test('call action failure logs and still stops head tracking', () async {
      final _Env env = _Env();
      env.gestures.nod = const GestureProfile(axis: 0, thr: 2);
      env.store.update(
        (PodsUi it) => it.copyWith(connected: true, gestureCalls: true),
      );
      env.link.isConnected = true;
      env.platform.acceptError = StateError('no call');
      env.engine.onCallStateChanged(true);
      env.now = 1000;

      await env.engine.handle(const Head(_s1, 'a'));
      env.now = 1050;
      await env.engine.handle(const Head(_s2, 'b'));
      env.now = 1100;
      await env.engine.handle(const Head(_s3, 'c'));
      env.now = 1110;
      await env.engine.handle(const Head(_s4, 'd'));

      expect(
        _logMessages(env.store),
        contains('通话操作失败: no call'),
      );
      expect(env.link.sent.last, Aap.STOP_HEAD_TRACKING);
    });

    test('onCallStateChanged updates ringing and head tracking conditionally',
        () {
      final _Env env = _Env();
      env.gestures.nod = const GestureProfile(axis: 0, thr: 2);
      env.link.isConnected = true;
      env.store.update(
        (PodsUi it) => it.copyWith(connected: true, gestureCalls: true),
      );

      env.engine.onCallStateChanged(true);
      expect(env.engine.ringing, isTrue);
      expect(env.link.sent.single, Aap.START_HEAD_TRACKING);
      expect(env.store.state.headTracking, isTrue);
      expect(env.store.state.head, isNull);
      expect(env.store.state.headUpdatedAtMs, isNull);

      env.engine.onCallStateChanged(false);
      expect(env.engine.ringing, isFalse);
      expect(env.link.sent.last, Aap.STOP_HEAD_TRACKING);
      expect(env.store.state.headTracking, isFalse);
      expect(
        _logMessages(env.store),
        <String>[
          '已请求头部数据流，等待 AirPods 传感器回包',
          '已请求停止头部数据流',
        ],
      );
    });

    test('onCallStateChanged skips head tracking when condition is false', () {
      final _Env env = _Env();
      env.link.isConnected = true;
      env.store.update(
        (PodsUi it) => it.copyWith(connected: true, gestureCalls: true),
      );

      env.engine.onCallStateChanged(true);
      expect(env.engine.ringing, isTrue);
      expect(env.link.sent, isEmpty);
      expect(env.store.state.logs, isEmpty);

      env.store.update(
        (PodsUi it) => it.copyWith(connected: false, gestureCalls: false),
      );
      env.gestures.nod = const GestureProfile(axis: 0, thr: 2);
      env.store.update((PodsUi it) => it.copyWith(connected: true));
      env.engine.onCallStateChanged(false);
      expect(env.link.sent, isEmpty);
    });
  });

  group('buildNotification', () {
    test('title defaults to PodsBridge and falls back to status without data',
        () {
      final _Env env = _Env();
      env.store.update((PodsUi it) => it.copyWith(status: '未连接'));

      final NotificationContent c = env.engine.buildNotification();
      expect(c.title, 'PodsBridge');
      expect(c.text, '未连接');
      expect(c.showActions, isFalse);
      expect(c.actions, isEmpty);

      env.store.update((PodsUi it) => it.copyWith(deviceName: 'My Pods'));
      expect(env.engine.buildNotification().title, 'My Pods');
    });

    test('connected text includes noise, transport and degraded marker', () {
      final _Env env = _Env();
      env.store.update(
        (PodsUi it) => it.copyWith(
          connected: true,
          deviceName: 'Pods',
          noise: NoiseMode.anc,
          transport: Transport.shizuku,
          battery: const <Part, Battery>{
            Part.left: Battery(80, Charge.charging),
            Part.right: Battery(70, Charge.discharging),
            Part.case_: Battery(60, Charge.charging),
          },
        ),
      );

      NotificationContent c = env.engine.buildNotification();
      expect(c.title, 'Pods');
      expect(c.text, '左 80%  右 70%  盒 60% · 降噪 · Shizuku');
      expect(c.showActions, isTrue);
      expect(c.actions, const <NotificationAction>[
        NotificationAction(mode: NoiseMode.anc),
        NotificationAction(mode: NoiseMode.transparency),
        NotificationAction(mode: NoiseMode.adaptive),
      ]);

      env.store.update(
        (PodsUi it) => it.copyWith(
          transportDegraded: true,
          noise: null,
        ),
      );
      c = env.engine.buildNotification();
      expect(c.text, '左 80%  右 70%  盒 60% · — · Shizuku（降级）');

      env.store.update(
        (PodsUi it) => it.copyWith(
          transport: Transport.reflection,
          transportDegraded: false,
          noise: NoiseMode.transparency,
        ),
      );
      expect(
        env.engine.buildNotification().text,
        '左 80%  右 70%  盒 60% · 通透 · 反射',
      );
    });

    test('swapLeftRight swaps battery lookup but not BLE fallback fields', () {
      final _Env env = _Env();
      env.store.update(
        (PodsUi it) => it.copyWith(
          swapLeftRight: true,
          connected: false,
          ble: const BleReading(
            left: 50,
            right: 60,
            caseBattery: 70,
            chargeL: false,
            chargeR: false,
            chargeCase: false,
            rssi: -50,
            seenAt: 1,
          ),
        ),
      );

      NotificationContent c = env.engine.buildNotification();
      expect(c.text, '左 50%  右 60%  盒 70% · BLE');
      expect(c.showActions, isFalse);
      expect(c.actions, isEmpty);

      env.store.update(
        (PodsUi it) => it.copyWith(
          battery: const <Part, Battery>{
            Part.left: Battery(10, Charge.charging),
            Part.right: Battery(20, Charge.charging),
          },
        ),
      );
      c = env.engine.buildNotification();
      // Battery lookup is swapped; missing CASE still falls back to BLE.
      expect(c.text, '左 20%  右 10%  盒 70% · BLE');
    });

    test('connected battery lookup honours swap and never falls back to BLE',
        () {
      final _Env env = _Env();
      env.store.update(
        (PodsUi it) => it.copyWith(
          connected: true,
          swapLeftRight: true,
          noise: NoiseMode.anc,
          transport: Transport.shizuku,
          battery: const <Part, Battery>{
            Part.left: Battery(80, Charge.charging),
          },
          ble: const BleReading(
            left: 50,
            right: 60,
            caseBattery: 70,
            chargeL: false,
            chargeR: false,
            chargeCase: false,
            rssi: -50,
            seenAt: 1,
          ),
        ),
      );

      final NotificationContent c = env.engine.buildNotification();
      expect(c.text, '左 --  右 80%  盒 -- · 降噪 · Shizuku');
    });

    test('zero battery level renders 0% and null BLE fields render --', () {
      final _Env env = _Env();
      env.store.update(
        (PodsUi it) => it.copyWith(
          connected: true,
          transport: Transport.shizuku,
          battery: const <Part, Battery>{
            Part.left: Battery(0, Charge.unknown),
          },
        ),
      );
      expect(
        env.engine.buildNotification().text,
        '左 0%  右 --  盒 -- · — · Shizuku',
      );

      env.store.update(
        (PodsUi it) => it.copyWith(
          connected: false,
          battery: const <Part, Battery>{},
          ble: const BleReading(
            left: null,
            right: 60,
            caseBattery: null,
            chargeL: false,
            chargeR: false,
            chargeCase: false,
            rssi: -50,
            seenAt: 1,
          ),
        ),
      );
      expect(
        env.engine.buildNotification().text,
        '左 --  右 60%  盒 -- · BLE',
      );
    });
  });

  group('onLinkClosed / Shizuku', () {
    test(
        'onLinkClosed logs, restores volume, clears session fields and preserves rest',
        () async {
      final _Env env = _Env();
      env.platform.musicVolume = 8;
      await env.engine.onConversation(1);
      env.store.update(
        (PodsUi it) => it.copyWith(
          connected: true,
          connecting: true,
          status: '已连接 · Shizuku',
          deviceName: 'Pods',
          noise: NoiseMode.anc,
          headTracking: true,
          head: _s1,
          headUpdatedAtMs: 99,
          battery: const <Part, Battery>{
            Part.left: Battery(50, Charge.charging),
          },
          transport: Transport.shizuku,
          transportDegraded: true,
        ),
      );

      env.engine.onLinkClosed('对端关闭了连接');

      expect(env.platform.setVolumes, <int>[2, 8]);
      expect(env.engine.duckedFrom, isNull);
      final PodsUi s = env.store.state;
      expect(s.connected, isFalse);
      expect(s.connecting, isFalse);
      expect(s.status, '已断开：对端关闭了连接');
      expect(s.headTracking, isFalse);
      expect(s.head, isNull);
      expect(s.headUpdatedAtMs, isNull);
      expect(s.battery, isEmpty);
      expect(s.transport, Transport.none);
      expect(s.transportDegraded, isFalse);
      expect(s.deviceName, 'Pods');
      expect(s.noise, NoiseMode.anc);
      expect(env.platform.bleScanCalls, <bool>[true]);
      expect(env.platform.notifications, hasLength(1));
      expect(
        env.platform.notifications.single.text,
        '已断开：对端关闭了连接',
      );
      expect(
        _logMessages(env.store),
        <String>['连接断开: 对端关闭了连接'],
      );
    });

    test('onShizukuDead marks degraded only for active Shizuku session', () {
      final _Env env = _Env();
      env.store.update(
        (PodsUi it) => it.copyWith(
          connected: true,
          transport: Transport.shizuku,
          transportDegraded: false,
        ),
      );

      env.engine.onShizukuDead();
      expect(env.store.state.shizuku, '未安装或未运行');
      expect(env.store.state.transportDegraded, isTrue);
      expect(
        _logMessages(env.store).last,
        'Shizuku 服务已断开，特权通道失效；已连接会话降级运行',
      );

      env.store.update(
        (PodsUi it) => it.copyWith(
          connected: true,
          transport: Transport.reflection,
          transportDegraded: true,
        ),
      );
      env.engine.onShizukuDead();
      expect(env.store.state.transportDegraded, isFalse);

      env.store.update(
        (PodsUi it) => it.copyWith(
          connected: false,
          transport: Transport.shizuku,
          transportDegraded: true,
        ),
      );
      env.engine.onShizukuDead();
      expect(env.store.state.transportDegraded, isFalse);
    });

    test('onShizukuAlive updates label but keeps degraded flag (legacy quirk)',
        () {
      final _Env env = _Env();
      env.store.update(
        (PodsUi it) => it.copyWith(
          connected: true,
          transport: Transport.shizuku,
          transportDegraded: true,
          shizuku: '旧状态',
        ),
      );
      env.platform.shizukuLabel = '已授权';

      env.engine.onShizukuAlive();

      expect(env.store.state.shizuku, '已授权');
      expect(env.store.state.transportDegraded, isTrue);
    });
  });
}
