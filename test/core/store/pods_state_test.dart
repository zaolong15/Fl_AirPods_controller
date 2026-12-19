import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/core/aap/aap_protocol.dart';
import 'package:podsbridge/core/aap/head_codec.dart';
import 'package:podsbridge/core/store/pods_state.dart';
import 'package:podsbridge/core/storage/key_value_store.dart';

class _FakeLink implements AapLinkPort {
  @override
  bool isConnected = true;

  @override
  Transport transport = Transport.shizuku;

  @override
  bool verified = true;

  final List<Uint8List> sent = <Uint8List>[];

  @override
  void send(Uint8List bytes) => sent.add(bytes);
}

void main() {
  late InMemoryKeyValueStore prefs;
  late PodsStore store;
  late _FakeLink link;
  late PodsController controller;

  setUp(() {
    prefs = InMemoryKeyValueStore();
    store = PodsStore(store: prefs, clock: () => 0);
    link = _FakeLink();
    controller = PodsController(store: store, link: link);
  });

  test('load applies defaults and stored values', () {
    store.load();
    expect(store.state.autoPause, isTrue);
    expect(store.state.pauseOnAnyRemoval, isFalse);
    expect(store.state.caDuck, isTrue);
    expect(store.state.bleFallback, isTrue);
    expect(store.state.deviceAddress, '');

    final InMemoryKeyValueStore seeded = InMemoryKeyValueStore(<String, Object>{
      'autoPause': false,
      'pauseAny': true,
      'caDuck': false,
      'swapLR': true,
      'standby': true,
      'bleFallback': false,
      'gestureCalls': true,
      'addr': 'AA:BB',
      'name': 'My Pods',
    });
    final PodsStore s2 = PodsStore(store: seeded, clock: () => 0)..load();
    expect(s2.state.autoPause, isFalse);
    expect(s2.state.pauseOnAnyRemoval, isTrue);
    expect(s2.state.caDuck, isFalse);
    expect(s2.state.swapLeftRight, isTrue);
    expect(s2.state.standby, isTrue);
    expect(s2.state.bleFallback, isFalse);
    expect(s2.state.gestureCalls, isTrue);
    expect(s2.state.deviceAddress, 'AA:BB');
    expect(s2.state.deviceName, 'My Pods');
  });

  test('setting persists all seven keys; rememberDevice persists addr/name',
      () {
    store.setting((PodsUi it) => it.copyWith(caDuck: false, standby: true));
    expect(prefs.getBool('autoPause', false), isTrue);
    expect(prefs.getBool('pauseAny', false), isFalse);
    expect(prefs.getBool('caDuck', true), isFalse);
    expect(prefs.getBool('swapLR', false), isFalse);
    expect(prefs.getBool('standby', false), isTrue);
    expect(prefs.getBool('bleFallback', false), isTrue);
    expect(prefs.getBool('gestureCalls', false), isFalse);
    store.rememberDevice('Pods', '11:22');
    expect(prefs.getString('addr', ''), '11:22');
    expect(prefs.getString('name', ''), 'Pods');
  });

  test('log timestamps in local time and keeps last 300 lines', () {
    final PodsStore fixed = PodsStore(
      store: prefs,
      clock: () => DateTime(2026, 12, 19, 9, 5, 7).millisecondsSinceEpoch,
    );
    fixed.log('hello');
    expect(fixed.state.logs, <String>['[09:05:07] hello']);
    for (int i = 0; i < 305; i++) {
      fixed.log('m$i');
    }
    expect(fixed.state.logs, hasLength(300));
    expect(fixed.state.logs.first, '[09:05:07] m5');
    expect(fixed.state.logs.last, '[09:05:07] m304');
  });

  test('setNoise refuses when disconnected, otherwise logs and sends', () {
    link.isConnected = false;
    controller.setNoise(NoiseMode.anc);
    expect(link.sent, isEmpty);
    expect(store.state.logs.last, contains('未发送降噪指令'));
    link.isConnected = true;
    controller.setNoise(NoiseMode.anc);
    expect(link.sent.single, Aap.setNoiseMode(NoiseMode.anc));
    expect(store.state.noise, isNull);
  });

  test('cycleNoise follows ANC -> transparency -> adaptive -> off -> ANC', () {
    controller.cycleNoise();
    expect(link.sent.last, Aap.setNoiseMode(NoiseMode.anc));
    store.update((PodsUi it) => it.copyWith(noise: NoiseMode.anc));
    controller.cycleNoise();
    expect(link.sent.last, Aap.setNoiseMode(NoiseMode.transparency));
    store.update((PodsUi it) => it.copyWith(noise: NoiseMode.transparency));
    controller.cycleNoise();
    expect(link.sent.last, Aap.setNoiseMode(NoiseMode.adaptive));
    store.update((PodsUi it) => it.copyWith(noise: NoiseMode.adaptive));
    controller.cycleNoise();
    expect(link.sent.last, Aap.setNoiseMode(NoiseMode.off));
    store.update((PodsUi it) => it.copyWith(noise: NoiseMode.off));
    controller.cycleNoise();
    expect(link.sent.last, Aap.setNoiseMode(NoiseMode.anc));
  });

  test('setters update raw state even if packet values clamp', () {
    controller.setAdaptiveLevel(200);
    expect(store.state.adaptiveLevel, 200);
    expect(link.sent.last, Aap.setAdaptiveLevel(200));
    controller.setEq(true, -5, 150, 50);
    expect(store.state.eqLow, -5);
    expect(store.state.eqMid, 150);
    expect(link.sent.last, AapCtl.customEq(true, -5, 150, 50));
    expect(store.state.logs.last, endsWith('耳机端 EQ：开 L-5 M150 H50'));
  });

  test('rename trims and ignores blank names', () {
    controller.rename('   ');
    expect(link.sent, isEmpty);
    controller.rename('  AirPods  ');
    expect(link.sent.single, Aap.rename('AirPods'));
  });

  test('clickHold/hearing/ppeCap/hrm/assist update state and logs', () {
    controller.setClickHold(1);
    expect(link.sent.last, AapCtl.pkt(AapCtl.CLICK_HOLD, <int>[1]));
    expect(store.state.logs.last, endsWith('长按柄：Siri'));
    controller.setClickHold(5);
    expect(store.state.logs.last, endsWith('长按柄：未知(5)'));

    controller.setHearingProtect(true);
    expect(link.sent.last, AapCtl.onOff(AapCtl.PPE_TOGGLE, true));
    expect(store.state.hearingProtect, isTrue);
    expect(store.state.logs.last, endsWith('听力保护：开'));

    controller.setPpeCap(2);
    expect(link.sent.last, AapCtl.pkt(AapCtl.PPE_CAP, <int>[2]));
    expect(store.state.ppeCap, 2);

    controller.setHrm(false);
    expect(link.sent.last, AapCtl.onOff(AapCtl.HRM, false));
    expect(store.state.logs.last, endsWith('心率传感：已请求关闭'));

    controller.setAssist(10, 20, 30);
    expect(
      link.sent.last,
      AapCtl.pkt(AapCtl.HEARING_ASSIST, <int>[10, 20, 30, 0]),
    );
    expect(store.state.assistBalance, 30);
  });

  test('headTracking clears head only when enabling; keeps on disable', () {
    const HeadSample sample = HeadSample(o1: 1, o2: 2, o3: 3, ax: 4, ay: 5);
    store.update(
      (PodsUi it) => it.copyWith(head: sample, headUpdatedAtMs: 123),
    );
    controller.headTracking(true);
    expect(store.state.headTracking, isTrue);
    expect(store.state.head, isNull);
    expect(store.state.headUpdatedAtMs, isNull);
    expect(link.sent.last, Aap.START_HEAD_TRACKING);

    store
        .update((PodsUi it) => it.copyWith(head: sample, headUpdatedAtMs: 456));
    controller.headTracking(false);
    expect(store.state.headTracking, isFalse);
    expect(store.state.head, sample);
    expect(store.state.headUpdatedAtMs, 456);
    expect(link.sent.last, Aap.STOP_HEAD_TRACKING);

    final _FakeLink down = _FakeLink()..isConnected = false;
    final PodsController c2 = PodsController(store: store, link: down);
    c2.headTracking(true);
    expect(down.sent, isEmpty);
    expect(store.state.logs.last, contains('未发送头部跟踪指令'));
  });
}
