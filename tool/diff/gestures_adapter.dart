import 'package:podsbridge/core/aap/head_codec.dart';
import 'package:podsbridge/core/gestures/gestures.dart';
import 'package:podsbridge/core/storage/key_value_store.dart';

import 'aap_json.dart';
import 'registry.dart';

void registerGesturesAdapters(DiffAdapterRegistry registry) {
  registry.register('gestures.scenario', handleGesturesScenario);
}

Map<String, Object?>? _profileToJson(GestureProfile? p) {
  if (p == null) {
    return null;
  }
  return <String, Object?>{'axis': p.axis, 'thr': p.thr};
}

JsonMap handleGesturesScenario(JsonMap input, JsonMap prefs) {
  final InMemoryKeyValueStore store = storeFromPrefs(prefs);
  final List<String> logs = <String>[];
  final Gestures gestures = Gestures(store: store, log: logs.add);
  final List<Object?> feeds = <Object?>[];
  final Object? rawSteps = input['steps'];
  if (rawSteps is List<dynamic>) {
    for (final Object? rawStep in rawSteps) {
      final Map<String, dynamic> step = rawStep! as Map<String, dynamic>;
      final String op = step['op']! as String;
      switch (op) {
        case 'load':
          gestures.load();
        case 'startLearn':
          gestures.startLearn(step['kind']! as String, step['now']! as int);
        case 'feed':
          final Map<String, dynamic> s =
              step['sample']! as Map<String, dynamic>;
          final HeadSample sample = HeadSample(
            o1: s['o1']! as int,
            o2: s['o2']! as int,
            o3: s['o3']! as int,
            ax: s['ax'] is int ? s['ax']! as int : 0,
            ay: s['ay'] is int ? s['ay']! as int : 0,
          );
          feeds.add(gestures.feed(sample, step['now']! as int));
        case 'clear':
          gestures.clear();
        case 'setProfile':
          final String which = step['which']! as String;
          final GestureProfile profile = GestureProfile(
            axis: step['axis']! as int,
            thr: step['thr']! as int,
          );
          if (which == 'nod') {
            gestures.nod = profile;
          } else if (which == 'shake') {
            gestures.shake = profile;
          } else {
            throw ArgumentError('unknown gestures profile: $which');
          }
        default:
          throw ArgumentError('unknown gestures op: $op');
      }
    }
  }
  return <String, Object?>{
    'feeds': feeds,
    'nod': _profileToJson(gestures.nod),
    'shake': _profileToJson(gestures.shake),
    'learning': gestures.learning,
    'prefs': prefsSnapshot(store),
    'logs': logs,
  };
}
