import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../tool/diff/proto_adapter.dart';
import '../../../tool/diff/registry.dart';
import '../../../tool/diff_runner.dart';

void main() {
  test('proto.readAll golden cases match legacy fixtures', () {
    final Object? decoded = jsonDecode(
      File('test/fixtures/aap/aap_core.json').readAsStringSync(),
    );
    final Map<String, dynamic> doc = decoded! as Map<String, dynamic>;
    final DiffAdapterRegistry registry = DiffAdapterRegistry();
    registerProtoAdapters(registry);
    final CommandHandler? handler = registry.handlerFor('proto.readAll');
    expect(handler, isNotNull);
    final CommandHandler h = handler!;

    int checked = 0;
    for (final Object? raw in doc['cases']! as List<dynamic>) {
      final Map<String, dynamic> fixtureCase = raw! as Map<String, dynamic>;
      if (fixtureCase['command'] != 'proto.readAll') {
        continue;
      }
      final JsonMap input = Map<String, Object?>.from(
        fixtureCase['input']! as Map<String, dynamic>,
      );
      final JsonMap expected = Map<String, Object?>.from(
        fixtureCase['expected']! as Map<String, dynamic>,
      );
      final JsonMap actual = <String, Object?>{
        'ok': true,
        'output': h(input, <String, Object?>{}),
      };
      final String? diff = firstJsonDiff(actual, expected, r'$');
      expect(
        diff,
        isNull,
        reason: '${fixtureCase['id']}: $diff',
      );
      checked++;
    }
    expect(checked, greaterThanOrEqualTo(199));
  });
}
