import 'package:podsbridge/core/audio/effects.dart';
import 'package:podsbridge/core/storage/key_value_store.dart';

import 'aap_json.dart';
import 'registry.dart';

/// Dart replica of the harness `FakeAudio` device effects for golden replay.
class _FakeEffectsBackend implements EffectsBackend {
  _FakeEffectsBackend(Map<String, dynamic>? fake) {
    if (fake == null) {
      return;
    }
    eqFails = fake['eqFails'] is bool ? fake['eqFails']! as bool : false;
    bassFails = fake['bassFails'] is bool ? fake['bassFails']! as bool : false;
    virtFails = fake['virtFails'] is bool ? fake['virtFails']! as bool : false;
    final Object? bandsEl = fake['numberOfBands'];
    if (bandsEl is int) {
      numberOfBands = bandsEl;
      final Object? freqsEl = fake['centerFreqs'];
      if (freqsEl == null) {
        const List<int> defaults = <int>[60, 230, 910, 3600, 14000];
        centerFreqsHz = <int>[
          for (int i = 0; i < numberOfBands; i++)
            i < defaults.length ? defaults[i] : 0,
        ];
      }
    }
    final Object? freqsEl = fake['centerFreqs'];
    if (freqsEl is List<dynamic>) {
      centerFreqsHz = <int>[
        for (final Object? e in freqsEl) (e! as num).toInt()
      ];
    }
    if (fake['minLevel'] is int) {
      minLevel = fake['minLevel']! as int;
    }
    if (fake['maxLevel'] is int) {
      maxLevel = fake['maxLevel']! as int;
    }
    if (fake['bassSupported'] is bool) {
      bassSupported = fake['bassSupported']! as bool;
    }
    if (fake['virtSupported'] is bool) {
      virtSupported = fake['virtSupported']! as bool;
    }
  }

  bool eqFails = false;
  bool bassFails = false;
  bool virtFails = false;
  int numberOfBands = 5;
  List<int> centerFreqsHz = <int>[60, 230, 910, 3600, 14000];
  int minLevel = -1500;
  int maxLevel = 1500;
  bool bassSupported = true;
  bool virtSupported = true;
  final List<String> calls = <String>[];
  final Map<int, EffectChainSupport> _chains = <int, EffectChainSupport>{};

  static int _short(int value) {
    final int low = value & 0xFFFF;
    return low >= 0x8000 ? low - 0x10000 : low;
  }

  int get _clampedBands {
    if (numberOfBands < 0) {
      return 0;
    }
    if (numberOfBands > 32767) {
      return 32767;
    }
    return numberOfBands;
  }

  @override
  ProbeOutcome probe() {
    if (eqFails) {
      return const ProbeOutcome.failure('fake equalizer unavailable');
    }
    final int n = _clampedBands;
    final List<int> freqs = <int>[
      for (int i = 0; i < n; i++)
        (i < centerFreqsHz.length ? centerFreqsHz[i] : 0),
    ];
    calls.add('eq:0:release');
    return ProbeOutcome.success(
      EffectSpec(
        freqsHz: freqs,
        minMb: _short(minLevel),
        maxMb: _short(maxLevel),
      ),
    );
  }

  @override
  EffectChainSupport attach(int session) {
    final EffectChainSupport support = EffectChainSupport(
      eq: !eqFails,
      bass: !bassFails,
      virt: !virtFails,
    );
    if (support.any) {
      _chains[session] = support;
    }
    return support;
  }

  @override
  void release(int session) {
    final EffectChainSupport? chain = _chains.remove(session);
    if (chain == null) {
      return;
    }
    if (chain.eq) {
      calls.add('eq:$session:release');
    }
    if (chain.bass) {
      calls.add('bass:$session:release');
    }
    if (chain.virt) {
      calls.add('virt:$session:release');
    }
  }

  @override
  bool get bassStrengthSupported => bassSupported;

  @override
  bool get virtStrengthSupported => virtSupported;

  @override
  int get equalizerBandCount => _clampedBands;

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

void registerEffectsAdapters(DiffAdapterRegistry registry) {
  registry.register('effects.scenario', handleEffectsScenario);
}

JsonMap _fxToJson(FxUi fx) => <String, Object?>{
      'probed': fx.probed,
      'enabled': fx.enabled,
      'freqsHz': fx.freqsHz,
      'minMb': fx.minMb,
      'maxMb': fx.maxMb,
      'bands': fx.bands,
      'bass': fx.bass,
      'virt': fx.virt,
      'sessions': fx.sessions,
      'globalAttached': fx.globalAttached,
      'preset': fx.preset,
    };

JsonMap handleEffectsScenario(JsonMap input, JsonMap prefs) {
  final Object? rawFake = input['fake'];
  final _FakeEffectsBackend backend = _FakeEffectsBackend(
    rawFake is Map<String, dynamic> ? rawFake : null,
  );
  final InMemoryKeyValueStore store = storeFromPrefs(prefs);
  final List<String> logs = <String>[];
  final EffectsCore fx = EffectsCore(
    store: store,
    log: logs.add,
    backend: backend,
  );
  final Object? rawSteps = input['steps'];
  if (rawSteps is List<dynamic>) {
    for (final Object? rawStep in rawSteps) {
      final Map<String, dynamic> step = rawStep! as Map<String, dynamic>;
      final String op = step['op']! as String;
      switch (op) {
        case 'load':
          fx.load();
        case 'probe':
          fx.probe();
        case 'setEnabled':
          fx.setEnabled(step['on']! as bool);
        case 'setPreset':
          fx.setPreset(step['name']! as String);
        case 'setBand':
          fx.setBand(step['index']! as int, step['mb']! as int);
        case 'setBass':
          fx.setBass(step['value']! as int);
        case 'setVirt':
          fx.setVirt(step['value']! as int);
        case 'attach':
          fx.attach(step['session']! as int);
        case 'release':
          fx.release(step['session']! as int);
        case 'register':
          fx.register();
        default:
          throw ArgumentError('unknown effects op: $op');
      }
    }
  }
  return <String, Object?>{
    'fx': _fxToJson(fx.ui),
    'presetNames': EffectsCore.presetNames,
    'prefs': prefsSnapshot(store),
    'logs': logs,
    'audioCalls': backend.calls,
  };
}
