import 'package:flutter_test/flutter_test.dart';

import '../../tool/diff_runner.dart';

void main() {
  group('deepJsonEquals / firstJsonDiff', () {
    test('compares nested maps, lists and scalars', () {
      expect(
        deepJsonEquals(
          <String, Object?>{
            'a': 1,
            'b': <Object?>[1, 'x', true],
            'c': <String, Object?>{'d': null},
          },
          <String, Object?>{
            'a': 1,
            'b': <Object?>[1, 'x', true],
            'c': <String, Object?>{'d': null},
          },
        ),
        isTrue,
      );
      expect(
        deepJsonEquals(<String, Object?>{'a': 1}, <String, Object?>{'a': 2}),
        isFalse,
      );
      expect(deepJsonEquals(<int>[1], <int>[1, 2]), isFalse);
      expect(
        deepJsonEquals(<String, Object?>{
          'a': true
        }, <String, Object?>{
          'a': false,
        }),
        isFalse,
      );
    });

    test('reports the first differing path', () {
      final String? diff = firstJsonDiff(
        <String, Object?>{
          'a': <String, Object?>{
            'b': 1,
          },
        },
        <String, Object?>{
          'a': <String, Object?>{
            'b': 2,
          },
        },
        r'$',
      );
      expect(diff, r'$.a.b: expected 2, got 1');
    });

    test('reports missing and extra keys', () {
      final String? diff = firstJsonDiff(
        <String, Object?>{'a': 1, 'extra': 2},
        <String, Object?>{'a': 1, 'missing': 3},
        r'$',
      );
      expect(diff, contains('key mismatch'));
      expect(diff, contains('missing'));
      expect(diff, contains('extra'));
    });
  });

  group('validateFixtureDocument', () {
    Map<String, dynamic> validDoc() => <String, dynamic>{
          'schema': 1,
          'module': 'demo',
          'cases': <dynamic>[
            <String, dynamic>{
              'id': 'demo/one',
              'command': 'demo.cmd',
              'input': <String, dynamic>{},
              'expected': <String, dynamic>{
                'ok': true,
                'output': <String, dynamic>{}
              },
            },
          ],
        };

    test('accepts a minimal valid fixture', () {
      expect(validateFixtureDocument(validDoc()), isEmpty);
    });

    test('rejects wrong schema and duplicate ids', () {
      final Map<String, dynamic> bad = validDoc();
      bad['schema'] = 2;
      bad['cases'] = <dynamic>[
        <String, dynamic>{
          'id': 'dup',
          'command': 'demo.cmd',
          'input': <String, dynamic>{},
          'expected': <String, dynamic>{
            'ok': true,
            'output': <String, dynamic>{}
          },
        },
        <String, dynamic>{
          'id': 'dup',
          'command': 'demo.cmd',
          'input': <String, dynamic>{},
          'expected': <String, dynamic>{'ok': 'yes'},
        },
      ];
      final List<String> errors = validateFixtureDocument(bad);
      expect(errors, contains('schema must be 1'));
      expect(errors, contains('duplicate case id: dup'));
      expect(errors, contains('cases[1].expected.ok must be a bool'));
    });
  });

  group('parseFixture', () {
    test('parses cases and defaults missing prefs to empty map', () {
      final Map<String, dynamic> doc = <String, dynamic>{
        'schema': 1,
        'module': 'demo',
        'cases': <dynamic>[
          <String, dynamic>{
            'id': 'demo/one',
            'command': 'demo.cmd',
            'input': <String, dynamic>{'x': 1},
            'expected': <String, dynamic>{
              'ok': true,
              'output': <String, dynamic>{}
            },
          },
        ],
      };
      final Fixture fixture = parseFixture('demo.json', doc);
      expect(fixture.module, 'demo');
      expect(fixture.cases, hasLength(1));
      expect(fixture.cases.first.prefs, isEmpty);
      expect(fixture.cases.first.input['x'], 1);
    });
  });
}
