import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/core/audio/effects.dart';
import 'package:podsbridge/core/storage/key_value_store.dart';

class _FakeBackend implements EffectsBackend {
  _FakeBackend({this.spec});

  final EffectSpec? spec;
  final Map<int, EffectChainSupport> chains = <int, EffectChainSupport>{};
  final List<String> calls = <String>[];

  @override
  ProbeOutcome probe() {
    final EffectSpec? s = spec;
    if (s == null) {
      return const ProbeOutcome.failure('fake EQ failure');
    }
    return ProbeOutcome.success(s);
  }

  @override
  EffectChainSupport attach(int session) {
    const EffectChainSupport support = EffectChainSupport(
      eq: true,
      bass: true,
      virt: true,
    );
    chains[session] = support;
    return support;
  }

  @override
  void release(int session) {
    final EffectChainSupport? c = chains.remove(session);
    if (c == null) {
      return;
    }
    if (c.eq) {
      calls.add('eq:$session:release');
    }
    if (c.bass) {
      calls.add('bass:$session:release');
    }
    if (c.virt) {
      calls.add('virt:$session:release');
    }
  }

  @override
  bool get bassStrengthSupported => true;

  @override
  bool get virtStrengthSupported => true;

  @override
  int get equalizerBandCount => 5;

  @override
  void eqSetEnabled(int session, bool enabled) =>
      calls.add('eq:$session:enabled=$enabled');

  @override
  void eqSetBandLevel(int session, int band, int level) =>
      calls.add('eq:$session:band=$band:level=$level');

  @override
  void bassSetStrength(int session, int strength) =>
      calls.add('bass:$session:strength=$strength');

  @override
  void bassSetEnabled(int session, bool enabled) =>
      calls.add('bass:$session:enabled=$enabled');

  @override
  void virtSetStrength(int session, int strength) =>
      calls.add('virt:$session:strength=$strength');

  @override
  void virtSetEnabled(int session, bool enabled) =>
      calls.add('virt:$session:enabled=$enabled');
}

void main() {
  const EffectSpec spec = EffectSpec(
    freqsHz: <int>[60, 230, 910, 3600, 14000],
    minMb: -1500,
    maxMb: 1500,
  );

  test('preset table matches legacy order and values', () {
    expect(EffectsCore.presetNames, <String>[
      '平直',
      '低音增强',
      '低音人声',
      '人声清晰',
      '播客',
      '明亮',
      '舒缓',
      '流行',
      '摇滚',
      '电子',
      '古典',
      '爵士',
      '游戏',
      '夜间',
    ]);
    expect(EffectsCore.presets['游戏'], <int>[2, 0, 2, 1, 3]);
    expect(EffectsCore.presets['摇滚'], <int>[4, 2, -1, 2, 4]);
  });

  test('interp clamps to reference range and interpolates in log space', () {
    const List<int> g = <int>[0, 0, 0, 0, 0];
    expect(EffectsCore.interp(10, g), 0.0);
    const List<int> gains = <int>[5, 3, 0, 0, 1];
    expect(EffectsCore.interp(60, gains), 5.0);
    expect(EffectsCore.interp(14000, gains), 1.0);
    // Exactly at 230 Hz returns g[1].
    expect(EffectsCore.interp(230, gains), closeTo(3.0, 1e-12));
    final double mid = EffectsCore.interp(145, gains);
    expect(mid, closeTo(3.6867, 0.001));
  });

  test('probe populates specs or falls back on failure', () {
    final InMemoryKeyValueStore store1 = InMemoryKeyValueStore(<String, Object>{
      'fx_bands': '10,20,30,40,50',
    });
    final EffectsCore ok = EffectsCore(
      store: store1,
      log: (_) {},
      backend: _FakeBackend(spec: spec),
    );
    ok.probe();
    expect(ok.ui.probed, isTrue);
    expect(ok.ui.freqsHz, <int>[60, 230, 910, 3600, 14000]);
    expect(ok.ui.bands, <int>[10, 20, 30, 40, 50]);
    expect(ok.ui.minMb, -1500);
    expect(ok.ui.maxMb, 1500);

    final List<String> logs = <String>[];
    final EffectsCore fail = EffectsCore(
      store: InMemoryKeyValueStore(),
      log: logs.add,
      backend: _FakeBackend(),
    );
    fail.probe();
    expect(logs, <String>['均衡器探测失败: fake EQ failure']);
    expect(fail.ui.probed, isTrue);
    expect(fail.ui.freqsHz, <int>[60, 230, 910, 3600, 14000]);
    expect(fail.ui.bands, <int>[0, 0, 0, 0, 0]);
  });

  test('setPreset computes bands, clamps, applies and persists', () {
    final InMemoryKeyValueStore store = InMemoryKeyValueStore();
    final _FakeBackend backend = _FakeBackend(spec: spec);
    final EffectsCore fx = EffectsCore(
      store: store,
      log: (_) {},
      backend: backend,
    );
    fx.probe();
    fx.attach(0);
    backend.calls.clear();
    fx.setPreset('低音增强');
    expect(fx.ui.preset, '低音增强');
    expect(fx.ui.bands, <int>[500, 300, 0, 0, 100]);
    expect(store.getString('fx_preset', ''), '低音增强');
    expect(store.getString('fx_bands', ''), '500,300,0,0,100');
    expect(backend.calls, contains('eq:0:band=0:level=500'));
    // Unknown preset is ignored completely.
    backend.calls.clear();
    fx.setPreset('不存在');
    expect(fx.ui.preset, '低音增强');
    expect(backend.calls, isEmpty);
  });

  test('setBand out of range still switches preset to 自定义', () {
    final InMemoryKeyValueStore store = InMemoryKeyValueStore();
    final _FakeBackend backend = _FakeBackend(spec: spec);
    final EffectsCore fx = EffectsCore(
      store: store,
      log: (_) {},
      backend: backend,
    );
    fx.probe();
    fx.attach(0);
    fx.setBand(99, 123);
    expect(fx.ui.preset, '自定义');
    expect(fx.ui.bands, <int>[0, 0, 0, 0, 0]);
    fx.setBand(1, 99999);
    expect(fx.ui.bands[1], 99999);
    // Applied value is clamped to maxMb (1500).
    expect(backend.calls, contains('eq:0:band=1:level=1500'));
  });

  test('enable attaches session 0, bass/virt flags and release', () {
    final _FakeBackend backend = _FakeBackend(spec: spec);
    final EffectsCore fx = EffectsCore(
      store: InMemoryKeyValueStore(),
      log: (_) {},
      backend: backend,
    );
    fx.probe();
    fx.setEnabled(true);
    expect(fx.ui.sessions, 1);
    expect(fx.ui.globalAttached, isTrue);
    expect(
        backend.calls,
        containsAllInOrder(<String>[
          'eq:0:enabled=true',
          'eq:0:band=0:level=0',
          'bass:0:strength=0',
          'bass:0:enabled=false',
          'virt:0:strength=0',
          'virt:0:enabled=false',
        ]));
    backend.calls.clear();
    fx.setBass(200);
    fx.setVirt(0);
    expect(
        backend.calls,
        containsAllInOrder(<String>[
          'bass:0:strength=200',
          'bass:0:enabled=true',
        ]));
    fx.attach(5);
    expect(fx.ui.sessions, 2);
    fx.release(5);
    expect(fx.ui.sessions, 1);
    expect(backend.calls, contains('eq:5:release'));
  });
}
