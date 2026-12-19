import 'dart:async';

import '../core/audio/effects.dart';
import '../platform/platform_service.dart';

/// Production [EffectsBackend] bridging [EffectsCore] to the native Android
/// Equalizer/BassBoost/Virtualizer controller through [PlatformService].
///
/// The native host owns audio sessions and effect objects; this backend
/// coalesces the granular legacy-style calls from [EffectsCore] into one
/// `fxApply` call per state change.
class PlatformEffectsBackend implements EffectsBackend {
  PlatformEffectsBackend(this._platform);

  final PlatformService _platform;

  EffectSpec? spec;
  String? probeError;

  bool _enabled = false;
  List<int> _bands = <int>[];
  int _bass = 0;
  int _virt = 0;
  bool _applyScheduled = false;

  void setProbeResult(ProbeOutcome outcome) {
    final EffectSpec? s = outcome.spec;
    if (s != null) {
      spec = s;
      probeError = null;
      _bands = List<int>.filled(s.freqsHz.length, 0);
    } else {
      spec = null;
      probeError = outcome.error;
      _bands = List<int>.filled(5, 0);
    }
  }

  @override
  ProbeOutcome probe() {
    final EffectSpec? s = spec;
    if (s != null) {
      return ProbeOutcome.success(s);
    }
    return ProbeOutcome.failure(probeError ?? '均衡器不可用');
  }

  @override
  EffectChainSupport attach(int session) =>
      const EffectChainSupport(eq: true, bass: true, virt: true);

  @override
  void release(int session) {}

  @override
  bool get bassStrengthSupported => true;

  @override
  bool get virtStrengthSupported => true;

  @override
  int get equalizerBandCount => spec?.freqsHz.length ?? 5;

  @override
  void eqSetEnabled(int session, bool enabled) {
    _enabled = enabled;
    _scheduleApply();
  }

  @override
  void eqSetBandLevel(int session, int band, int level) {
    if (band >= 0 && band < _bands.length) {
      _bands[band] = level;
    }
    _scheduleApply();
  }

  @override
  void bassSetStrength(int session, int strength) {
    _bass = strength;
    _scheduleApply();
  }

  @override
  void bassSetEnabled(int session, bool enabled) {
    _scheduleApply();
  }

  @override
  void virtSetStrength(int session, int strength) {
    _virt = strength;
    _scheduleApply();
  }

  @override
  void virtSetEnabled(int session, bool enabled) {
    _scheduleApply();
  }

  void _scheduleApply() {
    if (_applyScheduled) {
      return;
    }
    _applyScheduled = true;
    scheduleMicrotask(() async {
      _applyScheduled = false;
      try {
        await _platform.fxApply(
          enabled: _enabled,
          bands: List<int>.of(_bands),
          minMb: spec?.minMb ?? -1500,
          maxMb: spec?.maxMb ?? 1500,
          bass: _bass,
          virt: _virt,
        );
      } on Object {
        // Native host logs failures; UI state stays usable.
      }
    });
  }
}
