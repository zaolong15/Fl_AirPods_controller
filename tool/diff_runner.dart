import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';

import 'diff/adapters.dart';

class FixtureCase {
  FixtureCase({
    required this.id,
    required this.command,
    required this.input,
    required this.prefs,
    required this.expected,
  });

  final String id;
  final String command;
  final JsonMap input;
  final JsonMap prefs;
  final JsonMap expected;
}

class Fixture {
  Fixture({required this.path, required this.module, required this.cases});

  final String path;
  final String module;
  final List<FixtureCase> cases;
}

/// Validates the on-disk fixture schema shared with `tool/legacy_harness`.
List<String> validateFixtureDocument(Object? doc) {
  final List<String> errors = <String>[];
  if (doc is! Map<String, dynamic>) {
    return <String>['root must be a JSON object'];
  }
  if (doc['schema'] != 1) {
    errors.add('schema must be 1');
  }
  final Object? module = doc['module'];
  if (module is! String || module.isEmpty) {
    errors.add('module must be a non-empty string');
  }
  final Object? cases = doc['cases'];
  if (cases is! List<dynamic>) {
    errors.add('cases must be a list');
    return errors;
  }
  if (cases.isEmpty) {
    errors.add('cases must not be empty');
  }
  final Set<String> ids = <String>{};
  for (int i = 0; i < cases.length; i++) {
    final Object? raw = cases[i];
    if (raw is! Map<String, dynamic>) {
      errors.add('cases[$i] must be an object');
      continue;
    }
    final Object? id = raw['id'];
    if (id is! String || id.isEmpty) {
      errors.add('cases[$i].id must be a non-empty string');
    } else if (!ids.add(id)) {
      errors.add('duplicate case id: $id');
    }
    final Object? command = raw['command'];
    if (command is! String || command.isEmpty) {
      errors.add('cases[$i].command must be a non-empty string');
    }
    final Object? input = raw['input'];
    if (input is! Map<String, dynamic>) {
      errors.add('cases[$i].input must be an object');
    }
    final Object? prefs = raw['prefs'];
    if (prefs != null && prefs is! Map<String, dynamic>) {
      errors.add('cases[$i].prefs must be an object when present');
    }
    final Object? expected = raw['expected'];
    if (expected is! Map<String, dynamic>) {
      errors.add('cases[$i].expected must be an object');
    } else if (expected['ok'] is! bool) {
      errors.add('cases[$i].expected.ok must be a bool');
    }
  }
  return errors;
}

/// Returns `null` when [actual] and [expected] are structurally equal,
/// otherwise a short human-readable description of the first difference.
String? firstJsonDiff(Object? actual, Object? expected, String path) {
  if (actual is Map<Object?, Object?> && expected is Map<Object?, Object?>) {
    final Set<Object?> actualKeys = actual.keys.toSet();
    final Set<Object?> expectedKeys = expected.keys.toSet();
    if (actualKeys.length != expectedKeys.length ||
        !actualKeys.containsAll(expectedKeys)) {
      final Set<Object?> missing = expectedKeys.difference(actualKeys);
      final Set<Object?> extra = actualKeys.difference(expectedKeys);
      return '$path: key mismatch (missing=$missing, extra=$extra)';
    }
    for (final Object? key in expected.keys) {
      final String? diff = firstJsonDiff(
        actual[key],
        expected[key],
        '$path.$key',
      );
      if (diff != null) {
        return diff;
      }
    }
    return null;
  }
  if (actual is List<dynamic> && expected is List<dynamic>) {
    if (actual.length != expected.length) {
      return '$path: expected list length ${expected.length}, '
          'got ${actual.length}';
    }
    for (int i = 0; i < expected.length; i++) {
      final String? diff = firstJsonDiff(actual[i], expected[i], '$path[$i]');
      if (diff != null) {
        return diff;
      }
    }
    return null;
  }
  if (actual is num && expected is num) {
    if (actual == expected) {
      return null;
    }
    return '$path: expected $expected, got $actual';
  }
  if (actual == expected) {
    return null;
  }
  return '$path: expected $expected, got $actual';
}

bool deepJsonEquals(Object? actual, Object? expected) =>
    firstJsonDiff(actual, expected, r'$') == null;

Fixture parseFixture(String path, Object? decoded) {
  final List<String> errors = validateFixtureDocument(decoded);
  if (errors.isNotEmpty) {
    throw FormatException('$path: ${errors.join('; ')}');
  }
  final Map<String, dynamic> doc = decoded! as Map<String, dynamic>;
  final List<FixtureCase> cases = <FixtureCase>[];
  for (final Object? raw in doc['cases']! as List<dynamic>) {
    final Map<String, dynamic> c = raw! as Map<String, dynamic>;
    final Object? rawPrefs = c['prefs'];
    cases.add(
      FixtureCase(
        id: c['id']! as String,
        command: c['command']! as String,
        input: Map<String, Object?>.from(c['input']! as Map<String, dynamic>),
        prefs: rawPrefs == null
            ? <String, Object?>{}
            : Map<String, Object?>.from(rawPrefs as Map<String, dynamic>),
        expected: Map<String, Object?>.from(
          c['expected']! as Map<String, dynamic>,
        ),
      ),
    );
  }
  return Fixture(
    path: path,
    module: doc['module']! as String,
    cases: cases,
  );
}

Future<Fixture> loadFixture(File file) async {
  final Object? decoded = jsonDecode(await file.readAsString());
  return parseFixture(file.path, decoded);
}

List<File> collectFixtureFiles(List<String> paths) {
  final Map<String, File> found = <String, File>{};
  for (final String rawPath in paths) {
    final FileSystemEntityType type = FileSystemEntity.typeSync(rawPath);
    if (type == FileSystemEntityType.file) {
      found[File(rawPath).absolute.path] = File(rawPath);
    } else if (type == FileSystemEntityType.directory) {
      final List<FileSystemEntity> entities = Directory(
        rawPath,
      ).listSync(recursive: true, followLinks: false);
      for (final FileSystemEntity entity in entities) {
        if (entity is File && entity.path.endsWith('.json')) {
          found[entity.absolute.path] = entity;
        }
      }
    } else {
      stderr.writeln('Fixture path not found: $rawPath');
    }
  }
  final List<String> keys = found.keys.toList()..sort();
  return <File>[for (final String key in keys) found[key]!];
}

Future<void> main(List<String> arguments) async {
  final ArgParser parser = ArgParser()
    ..addFlag('help', abbr: 'h', negatable: false)
    ..addFlag(
      'check-fixtures',
      negatable: false,
      help: 'Only validate fixture files without running adapters.',
    )
    ..addFlag(
      'allow-pending',
      negatable: false,
      help: 'Do not fail when cases have no Dart adapter yet.',
    )
    ..addMultiOption(
      'fixtures',
      defaultsTo: <String>['test/fixtures'],
      help: 'Fixture file or directory (repeatable).',
    );

  final ArgResults results;
  try {
    results = parser.parse(arguments);
  } on FormatException catch (error) {
    stderr.writeln(error.message);
    stderr.writeln(parser.usage);
    exitCode = 64;
    return;
  }
  if (results.flag('help')) {
    stdout.writeln(parser.usage);
    return;
  }

  final List<File> files = collectFixtureFiles(results.multiOption('fixtures'));
  if (files.isEmpty) {
    stderr.writeln('No fixture files found.');
    exitCode = 66;
    return;
  }

  int loadErrors = 0;
  final List<Fixture> fixtures = <Fixture>[];
  for (final File file in files) {
    try {
      fixtures.add(await loadFixture(file));
    } on Object catch (error) {
      loadErrors++;
      stderr.writeln('INVALID ${file.path}: $error');
    }
  }

  if (results.flag('check-fixtures')) {
    if (loadErrors > 0) {
      exitCode = 1;
      return;
    }
    int total = 0;
    for (final Fixture fixture in fixtures) {
      total += fixture.cases.length;
      stdout.writeln(
        'ok ${fixture.path}: ${fixture.cases.length} case(s), '
        'module=${fixture.module}',
      );
    }
    stdout.writeln('checked ${fixtures.length} fixture(s), $total case(s)');
    return;
  }

  final DiffAdapterRegistry registry = buildDiffAdapters();
  final bool allowPending = results.flag('allow-pending');
  int executed = 0;
  int passed = 0;
  int failed = 0;
  int pending = 0;
  int printed = 0;
  final Map<String, int> pendingByCommand = <String, int>{};

  for (final Fixture fixture in fixtures) {
    for (final FixtureCase fixtureCase in fixture.cases) {
      final CommandHandler? handler = registry.handlerFor(fixtureCase.command);
      if (handler == null) {
        pending++;
        pendingByCommand.update(
          fixtureCase.command,
          (int value) => value + 1,
          ifAbsent: () => 1,
        );
        continue;
      }
      executed++;
      JsonMap actual;
      try {
        final JsonMap output = handler(fixtureCase.input, fixtureCase.prefs);
        actual = <String, Object?>{'ok': true, 'output': output};
      } on Object catch (error) {
        actual = <String, Object?>{
          'ok': false,
          'error': '${error.runtimeType}: $error',
        };
      }
      final String? diff = firstJsonDiff(actual, fixtureCase.expected, r'$');
      if (diff == null) {
        passed++;
      } else {
        failed++;
        if (printed < 30) {
          printed++;
          stdout.writeln(
            'MISMATCH ${fixture.module}/${fixtureCase.id} '
            '(${fixtureCase.command}): $diff',
          );
        }
      }
    }
  }

  stdout.writeln(
    'diff summary: executed=$executed passed=$passed failed=$failed '
    'pending=$pending (adapters: ${registry.commands.length})',
  );
  if (pendingByCommand.isNotEmpty) {
    stdout.writeln('pending commands: $pendingByCommand');
  }
  if (loadErrors > 0 || failed > 0 || (pending > 0 && !allowPending)) {
    exitCode = 1;
  }
}
