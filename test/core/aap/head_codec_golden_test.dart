import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../tool/diff/head_codec_adapter.dart';
import '../../../tool/diff/registry.dart';
import '../../../tool/diff_runner.dart';

void main() {
  test('head.* golden cases match legacy fixtures', () {
    final Object? decoded = jsonDecode(
      File('test/fixtures/aap/aap_core.json').readAsStringSync(),
    );
    final Map<String, dynamic> doc = decoded! as Map<String, dynamic>;
    final DiffAdapterRegistry registry = DiffAdapterRegistry();
    registerHeadCodecAdapters(registry);

    int checked = 0;
    for (final Object? raw in doc['cases']! as List<dynamic>) {
      final Map<String, dynamic> fixtureCase = raw! as Map<String, dynamic>;
      final String command = fixtureCase['command']! as String;
      if (!command.startsWith('head.')) {
        continue;
      }
      final CommandHandler? handler = registry.handlerFor(command);
      expect(handler, isNotNull, reason: 'missing handler for $command');
      final JsonMap input = Map<String, Object?>.from(
        fixtureCase['input']! as Map<String, dynamic>,
      );
      final Object? rawPrefs = fixtureCase['prefs'];
      final JsonMap prefs = rawPrefs == null
          ? <String, Object?>{}
          : Map<String, Object?>.from(rawPrefs as Map<String, dynamic>);
      final JsonMap expected = Map<String, Object?>.from(
        fixtureCase['expected']! as Map<String, dynamic>,
      );
      final JsonMap actual = <String, Object?>{
        'ok': true,
        'output': handler!(input, prefs),
      };
      final String? diff = firstJsonDiff(actual, expected, r'$');
      expect(diff, isNull, reason: '${fixtureCase['id']}: $diff');
      checked++;
    }
    expect(checked, greaterThanOrEqualTo(76));
  });
}
