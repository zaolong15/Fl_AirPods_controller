import 'dart:math' as math;

import '../diagnostics/log_sink.dart';
import '../format/java_format.dart';
import '../storage/key_value_store.dart';

/// Immutable UI snapshot for system-level audio effects, mirroring legacy
/// `FxUi` (`audio/Effects.kt`).
class FxUi {
  const FxUi({
    this.probed = false,
    this.enabled = false,
    this.freqsHz = const <int>[],
    this.minMb = -1500,
    this.maxMb = 1500,
    this.bands = const <int>[],
    this.bass = 0,
    this.virt = 0,
    this.sessions = 0,
    this.globalAttached,
    this.preset = '平直',
  });

  final bool probed;
  final bool enabled;
  final List<int> freqsHz;
  final int minMb;
  final int maxMb;
  final List<int> bands;
  final int bass;
  final int virt;
  final int sessions;
  final bool? globalAttached;
  final String preset;

  FxUi copyWith({
    bool? probed,
    bool? enabled,
    List<int>? freqsHz,
    int? minMb,
    int? maxMb,
    List<int>? bands,
    int? bass,
    int? virt,
    int? sessions,
    Object? globalAttached = _unset,
    String? preset,
  }) {
    return FxUi(
      probed: probed ?? this.probed,
      enabled: enabled ?? this.enabled,
      freqsHz: freqsHz ?? this.freqsHz,
      minMb: minMb ?? this.minMb,
      maxMb: maxMb ?? this.maxMb,
      bands: bands ?? this.bands,
      bass: bass ?? this.bass,
      virt: virt ?? this.virt,
      sessions: sessions ?? this.sessions,
      globalAttached: identical(globalAttached, _unset)
          ? this.globalAttached
          : globalAttached as bool?,
      preset: preset ?? this.preset,
    );
  }

  static const Object _unset = Object();
}

class EffectSpec {
  const EffectSpec({
    required this.freqsHz,
    required this.minMb,
    required this.maxMb,
  });

  final List<int> freqsHz;
  final int minMb;
  final int maxMb;
}

class ProbeOutcome {
  const ProbeOutcome.success(this.spec) : error = null;
  const ProbeOutcome.failure(this.error) : spec = null;

  final EffectSpec? spec;
  final String? error;
}

class EffectChainSupport {
  const EffectChainSupport({
    required this.eq,
    required this.bass,
    required this.virt,
  });

  final bool eq;
  final bool bass;
  final bool virt;

  bool get any => eq || bass || virt;
}

/// Platform backend for Android Equalizer / BassBoost / Virtualizer.
///
/// The core owns state, presets and clamping; the backend performs the device
/// calls in the same order as legacy `Effects.applyTo`.
abstract interface class EffectsBackend {
  ProbeOutcome probe();
  EffectChainSupport attach(int session);
  void release(int session);

  bool get bassStrengthSupported;
  bool get virtStrengthSupported;
  int get equalizerBandCount;

  void eqSetEnabled(int session, bool enabled);
  void eqSetBandLevel(int session, int band, int level);
  void bassSetStrength(int session, int strength);
  void bassSetEnabled(int session, bool enabled);
  void virtSetStrength(int session, int strength);
  void virtSetEnabled(int session, bool enabled);
}

/// Default no-op backend (used when no platform channel is attached).
class NoopEffectsBackend implements EffectsBackend {
  const NoopEffectsBackend();

  @override
  ProbeOutcome probe() => const ProbeOutcome.failure('no backend');

  @override
  EffectChainSupport attach(int session) =>
      const EffectChainSupport(eq: false, bass: false, virt: false);

  @override
  void release(int session) {}

  @override
  bool get bassStrengthSupported => false;

  @override
  bool get virtStrengthSupported => false;

  @override
  int get equalizerBandCount => 0;

  @override
  void eqSetEnabled(int session, bool enabled) {}

  @override
  void eqSetBandLevel(int session, int band, int level) {}

  @override
  void bassSetStrength(int session, int strength) {}

  @override
  void bassSetEnabled(int session, bool enabled) {}

  @override
  void virtSetStrength(int session, int strength) {}

  @override
  void virtSetEnabled(int session, bool enabled) {}
}

/// System audio effects state machine, mirroring legacy `Effects`.
class EffectsCore {
  EffectsCore({
    required KeyValueStore store,
    required LogSink log,
    EffectsBackend backend = const NoopEffectsBackend(),
  })  : _store = store,
        _log = log,
        _backend = backend;

  static const List<double> refFreqs = <double>[
    60.0,
    230.0,
    910.0,
    3600.0,
    14000.0,
  ];

  static const Map<String, List<int>> presets = <String, List<int>>{
    '平直': <int>[0, 0, 0, 0, 0],
    '低音增强': <int>[5, 3, 0, 0, 1],
    '低音人声': <int>[4, 2, 2, 3, 0],
    '人声清晰': <int>[-2, 0, 3, 4, -1],
    '播客': <int>[-1, 1, 4, 3, 0],
    '明亮': <int>[-1, 0, 1, 3, 4],
    '舒缓': <int>[2, 1, 0, -1, -2],
    '流行': <int>[3, 1, 2, 2, 1],
    '摇滚': <int>[4, 2, -1, 2, 4],
    '电子': <int>[4, 2, 1, 2, 4],
    '古典': <int>[2, 1, 0, 1, 3],
    '爵士': <int>[3, 1, -1, 2, 3],
    '游戏': <int>[2, 0, 2, 1, 3],
    '夜间': <int>[-2, -1, 2, 1, -2],
  };

  static List<String> get presetNames => presets.keys.toList(growable: false);

  final KeyValueStore _store;
  final LogSink _log;
  final EffectsBackend _backend;
  final Map<int, EffectChainSupport> _chains = <int, EffectChainSupport>{};

  FxUi _ui = const FxUi();
  FxUi get ui => _ui;

  /// Linear-in-log-frequency interpolation between the 5 reference gains.
  static double interp(double f, List<int> g) {
    if (f <= refFreqs.first) {
      return g.first.toDouble();
    }
    if (f >= refFreqs.last) {
      return g.last.toDouble();
    }
    for (int i = 0; i < refFreqs.length - 1; i++) {
      if (f <= refFreqs[i + 1]) {
        final double t = (math.log(f) - math.log(refFreqs[i])) /
            (math.log(refFreqs[i + 1]) - math.log(refFreqs[i]));
        return g[i] + (g[i + 1] - g[i]) * t;
      }
    }
    return 0.0;
  }

  void load() {
    _ui = _ui.copyWith(
      enabled: _store.getBool('fx_on', false),
      bass: _store.getInt('fx_bass', 0),
      virt: _store.getInt('fx_virt', 0),
      preset: _store.getString('fx_preset', '平直'),
    );
  }

  void _save() {
    _store.putBool('fx_on', _ui.enabled);
    _store.putInt('fx_bass', _ui.bass);
    _store.putInt('fx_virt', _ui.virt);
    _store.putString('fx_preset', _ui.preset);
    _store.putString('fx_bands', _ui.bands.join(','));
  }

  /// Mirrors legacy `Effects.register`: probe and attach session 0 if enabled.
  void register() {
    probe();
    if (_ui.enabled) {
      attach(0);
    }
  }

  void unregister() {
    for (final int session in _sortedSessions()) {
      release(session);
    }
  }

  void probe() {
    if (_ui.probed) {
      return;
    }
    final ProbeOutcome outcome = _backend.probe();
    final EffectSpec? spec = outcome.spec;
    if (spec != null) {
      final int n = spec.freqsHz.length;
      final List<int> saved = <int>[];
      final String raw = _store.getString('fx_bands', '');
      for (final String part in raw.split(',')) {
        final int? value = JavaFormat.parseIntOrNull(part);
        if (value != null) {
          saved.add(value);
        }
      }
      _ui = _ui.copyWith(
        probed: true,
        freqsHz: spec.freqsHz,
        minMb: spec.minMb,
        maxMb: spec.maxMb,
        bands: saved.length == n ? saved : List<int>.filled(n, 0),
      );
    } else {
      _log('均衡器探测失败: ${outcome.error}');
      _ui = _ui.copyWith(
        probed: true,
        freqsHz: const <int>[60, 230, 910, 3600, 14000],
        bands: List<int>.filled(5, 0),
      );
    }
  }

  void attach(int session) {
    if (_chains.containsKey(session)) {
      return;
    }
    final EffectChainSupport support = _backend.attach(session);
    if (!support.any) {
      if (session == 0) {
        _ui = _ui.copyWith(globalAttached: false);
      }
      return;
    }
    _chains[session] = support;
    if (session == 0) {
      _ui = _ui.copyWith(globalAttached: true);
    }
    _applyTo(session);
    _ui = _ui.copyWith(sessions: _chains.length);
  }

  void release(int session) {
    final EffectChainSupport? removed = _chains.remove(session);
    if (removed != null) {
      _backend.release(session);
    }
    _ui = _ui.copyWith(sessions: _chains.length);
  }

  /// Syncs session counters reported by the native audio-effect host.
  void syncNativeSessions(int sessions, {bool? globalAttached}) {
    _ui = _ui.copyWith(
      sessions: sessions,
      globalAttached: globalAttached ?? _ui.globalAttached,
    );
  }

  void _applyTo(int session) {
    final EffectChainSupport? chain = _chains[session];
    if (chain == null) {
      return;
    }
    final FxUi s = _ui;
    if (chain.eq) {
      _backend.eqSetEnabled(session, s.enabled);
      final int count = math.min(
        _backend.equalizerBandCount,
        s.bands.length,
      );
      for (int i = 0; i < count; i++) {
        _backend.eqSetBandLevel(
          session,
          _toShort(i),
          _toShort(_clamp(s.bands[i], s.minMb, s.maxMb)),
        );
      }
    }
    if (chain.bass) {
      if (_backend.bassStrengthSupported) {
        _backend.bassSetStrength(session, _toShort(s.bass));
      }
      _backend.bassSetEnabled(session, s.enabled && s.bass > 0);
    }
    if (chain.virt) {
      if (_backend.virtStrengthSupported) {
        _backend.virtSetStrength(session, _toShort(s.virt));
      }
      _backend.virtSetEnabled(session, s.enabled && s.virt > 0);
    }
  }

  void _applyAll() {
    // Legacy stored chains in a HashMap; for small session ids Java HashMap
    // iterates in ascending key order. Keep deterministic ascending order.
    for (final int session in _sortedSessions()) {
      _applyTo(session);
    }
  }

  List<int> _sortedSessions() {
    final List<int> sessions = _chains.keys.toList();
    sessions.sort();
    return sessions;
  }

  void setEnabled(bool on) {
    _ui = _ui.copyWith(enabled: on);
    if (on && !_chains.containsKey(0)) {
      attach(0);
    }
    _applyAll();
    _save();
  }

  void setBand(int i, int mb) {
    final List<int> next = List<int>.of(_ui.bands);
    if (i >= 0 && i < next.length) {
      next[i] = mb;
    }
    _ui = _ui.copyWith(bands: next, preset: '自定义');
    _applyAll();
    _save();
  }

  void setPreset(String name) {
    final List<int>? gains = presets[name];
    if (gains == null) {
      return;
    }
    final List<int> bands = <int>[
      for (final int f in _ui.freqsHz)
        _clamp(
            (interp(f.toDouble(), gains) * 100).toInt(), _ui.minMb, _ui.maxMb),
    ];
    _ui = _ui.copyWith(preset: name, bands: bands);
    _applyAll();
    _save();
  }

  void setBass(int v) {
    _ui = _ui.copyWith(bass: v);
    _applyAll();
    _save();
  }

  void setVirt(int v) {
    _ui = _ui.copyWith(virt: v);
    _applyAll();
    _save();
  }

  static int _clamp(int value, int min, int max) {
    if (value < min) {
      return min;
    }
    if (value > max) {
      return max;
    }
    return value;
  }

  /// Kotlin `Int.toShort()`: low 16 bits interpreted as signed.
  static int _toShort(int value) {
    final int low = value & 0xFFFF;
    return low >= 0x8000 ? low - 0x10000 : low;
  }
}
