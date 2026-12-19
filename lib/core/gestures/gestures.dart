import 'dart:collection';

import '../aap/head_codec.dart';
import '../diagnostics/log_sink.dart';
import '../storage/key_value_store.dart';

/// Learned head-gesture profile: axis (0..2) and required peak-to-peak
/// amplitude, matching legacy `Gestures.Profile`.
class GestureProfile {
  const GestureProfile({required this.axis, required this.thr});

  final int axis;
  final int thr;

  @override
  bool operator ==(Object other) =>
      other is GestureProfile && other.axis == axis && other.thr == thr;

  @override
  int get hashCode => Object.hash(axis, thr);

  @override
  String toString() => 'GestureProfile(axis: $axis, thr: $thr)';
}

class _WindowSample {
  const _WindowSample(this.t, this.v);

  final int t;
  final List<int> v;
}

/// Nod / shake gesture learner and detector.
///
/// Mirrors legacy `Gestures` (`legacy/app/src/main/java/app/podsbridge/Gestures.kt`):
/// 3-second learning window, 1500 ms rolling window, 2000 ms cooldown,
/// nod checked before shake, reversal counting with height `max(1, thr ~/ 2)`.
class Gestures {
  Gestures({required KeyValueStore store, required LogSink log})
      : _store = store,
        _log = log;

  static const int _maxInt32 = 2147483647;
  static const int _minInt32 = -2147483648;

  final KeyValueStore _store;
  final LogSink _log;

  GestureProfile? nod;
  GestureProfile? shake;
  String? _learning;

  String? get learning => _learning;

  int _recStart = 0;
  final List<int> _recMin = List<int>.filled(3, _maxInt32);
  final List<int> _recMax = List<int>.filled(3, _minInt32);
  final ListQueue<_WindowSample> _win = ListQueue<_WindowSample>();
  int _cooldownUntil = 0;

  void load() {
    nod = _loadProfile('nod');
    shake = _loadProfile('shake');
  }

  GestureProfile? _loadProfile(String key) {
    final int axis = _store.getInt('g_${key}_axis', -1);
    if (axis < 0) {
      return null;
    }
    return GestureProfile(
      axis: axis,
      thr: _store.getInt('g_${key}_thr', 1),
    );
  }

  void startLearn(String kind, int nowMs) {
    _recStart = nowMs;
    for (int i = 0; i < 3; i++) {
      _recMin[i] = _maxInt32;
      _recMax[i] = _minInt32;
    }
    _learning = kind;
  }

  void clear() {
    nod = null;
    shake = null;
    _store.putInt('g_nod_axis', -1);
    _store.putInt('g_shake_axis', -1);
  }

  /// Feeds one sample; returns `"nod"`, `"shake"` or `null`.
  String? feed(HeadSample sample, int nowMs) {
    final List<int> v = <int>[sample.o1, sample.o2, sample.o3];
    final String? kind = _learning;
    if (kind != null) {
      for (int i = 0; i < 3; i++) {
        if (v[i] < _recMin[i]) {
          _recMin[i] = v[i];
        }
        if (v[i] > _recMax[i]) {
          _recMax[i] = v[i];
        }
      }
      if (nowMs - _recStart >= 3000) {
        _finishLearn(kind);
      }
      return null;
    }
    _win.addLast(_WindowSample(nowMs, v));
    while (_win.isNotEmpty && nowMs - _win.first.t > 1500) {
      _win.removeFirst();
    }
    if (nowMs < _cooldownUntil) {
      return null;
    }
    final GestureProfile? n = nod;
    final GestureProfile? sh = shake;
    if (n != null && _matches(n, sh)) {
      _cooldownUntil = nowMs + 2000;
      _win.clear();
      return 'nod';
    }
    if (sh != null && _matches(sh, n)) {
      _cooldownUntil = nowMs + 2000;
      _win.clear();
      return 'shake';
    }
    return null;
  }

  void _finishLearn(String kind) {
    final GestureProfile? other = kind == 'nod' ? shake : nod;
    int best = -1;
    int bestP = 0;
    for (int i = 0; i < 3; i++) {
      if (other != null && other.axis == i) {
        continue;
      }
      final int p = _recMax[i] - _recMin[i];
      if (p > bestP) {
        bestP = p;
        best = i;
      }
    }
    _learning = null;
    if (best < 0 || bestP < 4) {
      _log('手势录入失败：没有检测到足够大的头部运动');
      return;
    }
    final int half = bestP ~/ 2;
    final GestureProfile profile = GestureProfile(
      axis: best,
      thr: half < 2 ? 2 : half,
    );
    if (kind == 'nod') {
      nod = profile;
    } else {
      shake = profile;
    }
    _store.putInt('g_${kind}_axis', profile.axis);
    _store.putInt('g_${kind}_thr', profile.thr);
    _log(
      '已录入${kind == 'nod' ? '点头' : '摇头'}：轴 ${profile.axis + 1}，'
      '阈值 ${profile.thr}（示范幅度 $bestP）',
    );
  }

  int _p2p(int axis) {
    if (_win.isEmpty) {
      return 0;
    }
    int lo = _maxInt32;
    int hi = _minInt32;
    for (final _WindowSample s in _win) {
      final int x = s.v[axis];
      if (x < lo) {
        lo = x;
      }
      if (x > hi) {
        hi = x;
      }
    }
    return hi - lo;
  }

  int _reversals(int axis, int thr) {
    if (_win.isEmpty) {
      return 0;
    }
    final int half = thr ~/ 2;
    final int h = half < 1 ? 1 : half;
    int ext = _win.first.v[axis];
    int dir = 0;
    int count = 0;
    for (final _WindowSample s in _win) {
      final int x = s.v[axis];
      if (dir >= 0 && x > ext) {
        ext = x;
        dir = 1;
      } else if (dir > 0 && ext - x >= h) {
        dir = -1;
        ext = x;
        count++;
      } else if (dir <= 0 && x < ext) {
        ext = x;
        dir = -1;
      } else if (dir < 0 && x - ext >= h) {
        dir = 1;
        ext = x;
        count++;
      }
    }
    return count;
  }

  bool _matches(GestureProfile p, GestureProfile? other) {
    if (_p2p(p.axis) < p.thr) {
      return false;
    }
    if (_reversals(p.axis, p.thr) < 2) {
      return false;
    }
    if (other != null &&
        other.axis != p.axis &&
        _p2p(other.axis) >= other.thr * 0.7) {
      return false;
    }
    return true;
  }
}
