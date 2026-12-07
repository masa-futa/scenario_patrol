// `--format json`: one JSON document on stdout, nothing else there, and the
// same exit codes as text output. Error goldens are in error_test.dart.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:scenario_patrol_generator/scenario_patrol_generator.dart';
import 'package:scenario_patrol_generator/src/validator/en_messages.dart';
import 'package:scenario_patrol_generator/src/validator/messages.dart';
import 'package:test/test.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('scenario_patrol_json_');
    File(p.join(dir.path, 'pubspec.yaml')).writeAsStringSync('name: shop\n');
    final sink = IOSink(_BytesConsumer([]));
    await runCli(['init'], root: dir.path, out: sink, err: sink);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  File file(String path) => File(p.join(dir.path, path));

  /// Runs the CLI with `--format json` and returns the exit code, the
  /// decoded document and stderr.
  Future<(int, Map<String, Object?>, String)> run(
    List<String> args, {
    String locale = 'ja',
  }) async {
    final out = <int>[];
    final err = <int>[];
    final outSink = IOSink(_BytesConsumer(out));
    final errSink = IOSink(_BytesConsumer(err));
    final code = await runCli(
      [...args, '--format', 'json'],
      root: dir.path,
      out: outSink,
      err: errSink,
      messagesLocale: locale,
    );
    await outSink.flush();
    await errSink.flush();
    final text = utf8.decode(out);
    // One document, ending with a newline.
    expect(text, endsWith('}\n'));
    return (code, jsonDecode(text) as Map<String, Object?>, utf8.decode(err));
  }

  test('a clean validate', () async {
    final (code, doc, err) = await run(['validate']);
    expect(code, 0);
    expect(err, isEmpty);
    expect(doc, {
      'version': 1,
      'command': 'validate',
      'ok': true,
      'summary': {'errors': 0, 'warnings': 0, 'files': 1},
      'diagnostics': <Object?>[],
      'result': null,
    });
  });

  test('warnings keep the exit code 0, in the configured language', () async {
    file('e2e/scenarios/sample.yaml').deleteSync();
    for (final (locale, message) in [
      ('ja', const JaMessages().noScenarios('e2e/scenarios')),
      ('en', const EnMessages().noScenarios('e2e/scenarios')),
    ]) {
      final (code, doc, err) = await run(['validate'], locale: locale);
      expect(code, 0);
      expect(err, isEmpty);
      expect(doc['ok'], isTrue);
      expect(doc['summary'], {'errors': 0, 'warnings': 1, 'files': 0});
      expect(doc['diagnostics'], [
        {
          'severity': 'warning',
          'message': message,
          'hint': null,
          'suggestions': <Object?>[],
          'file': 'e2e/scenarios',
          'line': null,
          'column': null,
          'endLine': null,
          'endColumn': null,
          'source': null,
        },
      ]);
    }
  });

  test('an error has its position, suggestions and source line', () async {
    file('e2e/scenarios/sample.yaml').writeAsStringSync(
      'feature: Sample\n'
      'scenarios:\n'
      '  - name: starts\n'
      '    steps:\n'
      '      - launch\n'
      '      - tapp: sample_button\n',
    );
    final (code, doc, err) = await run(['generate']);
    expect(code, 1);
    expect(err, isEmpty);
    expect(doc['ok'], isFalse);
    expect(doc['result'], isNull);
    final diagnostics = doc['diagnostics']! as List<Object?>;
    final first = diagnostics.first! as Map<String, Object?>;
    expect(first['severity'], 'error');
    expect(first['file'], 'e2e/scenarios/sample.yaml');
    expect(first['line'], 6);
    expect(first['column'], 9);
    expect(first['endLine'], 6);
    expect(first['endColumn'], 13);
    expect(first['suggestions'], contains('tap'));
    expect(first['source'], '      - tapp: sample_button');
    expect(file('lib/test_ids.g.dart').existsSync(), isFalse);
  });

  test('generate lists what it wrote, left and deleted', () async {
    file('e2e/scenarios/other.yaml').writeAsStringSync(
      'feature: Other\nscenarios:\n  - name: starts\n    steps:\n'
      '      - launch\n',
    );
    var (code, doc, err) = await run(['generate']);
    expect(code, 0);
    expect(err, isEmpty);
    expect(doc['command'], 'generate');
    expect(doc['summary'], {'errors': 0, 'warnings': 0, 'files': 2});
    expect(doc['result'], {
      'written': [
        '.scenario_patrol/schema.json',
        'lib/test_ids.g.dart',
        'patrol_test/generated/other_test.dart',
        'patrol_test/generated/sample_test.dart',
      ],
      'unchanged': <Object?>[],
      'deleted': <Object?>[],
    });

    file('e2e/scenarios/other.yaml').deleteSync();
    (code, doc, err) = await run(['generate']);
    expect(code, 0);
    expect(doc['result'], {
      'written': <Object?>[],
      'unchanged': [
        '.scenario_patrol/schema.json',
        'lib/test_ids.g.dart',
        'patrol_test/generated/sample_test.dart',
      ],
      'deleted': ['patrol_test/generated/other_test.dart'],
    });
  });

  test('generate --check lists outdated, missing and stale files', () async {
    file('scenario_patrol.yaml').writeAsStringSync('commit:\n  tests: true\n');
    file('e2e/scenarios/other.yaml').writeAsStringSync(
      'feature: Other\nscenarios:\n  - name: starts\n    steps:\n'
      '      - launch\n',
    );
    var (code, doc, err) = await run(['generate']);
    expect(code, 0);

    (code, doc, err) = await run(['generate', '--check']);
    expect(code, 0);
    expect(err, isEmpty);
    expect(doc['ok'], isTrue);
    expect(doc['result'], {
      'outdated': <Object?>[],
      'missing': <Object?>[],
      'stale': <Object?>[],
      'unreadable': <Object?>[],
    });

    // other.yaml gone: its test is stale. sample_test.dart deleted:
    // missing. test_ids.g.dart edited: outdated.
    file(
      'e2e/scenarios/other.yaml',
    ).renameSync(p.join(dir.path, 'e2e', 'other.yaml.bak'));
    file('patrol_test/generated/sample_test.dart').deleteSync();
    file('lib/test_ids.g.dart').writeAsStringSync('// edited\n');
    (code, doc, err) = await run(['generate', '--check']);
    expect(code, 1);
    expect(err, isEmpty);
    expect(doc['ok'], isFalse);
    expect(doc['summary'], {'errors': 3, 'warnings': 0, 'files': 1});
    expect(doc['result'], {
      'outdated': ['lib/test_ids.g.dart'],
      'missing': ['patrol_test/generated/sample_test.dart'],
      'stale': ['patrol_test/generated/other_test.dart'],
      'unreadable': <Object?>[],
    });
    final files = [
      for (final d in doc['diagnostics']! as List<Object?>)
        (d! as Map<String, Object?>)['file'],
    ];
    expect(files, [
      'lib/test_ids.g.dart',
      'patrol_test/generated/other_test.dart',
      'patrol_test/generated/sample_test.dart',
    ]);
  });

  test('a file that cannot be read is a diagnostic, not a crash', () async {
    // Not UTF-8: reading it as text fails like an unreadable file.
    file('e2e/scenarios/broken.yaml').writeAsBytesSync([0xff, 0xfe, 0x00]);
    file('e2e/test_ids.yaml').writeAsBytesSync([0xff, 0xfe, 0x00]);
    final (code, doc, err) = await run(['validate'], locale: 'en');
    expect(code, 1);
    expect(err, isEmpty);
    expect(doc['ok'], isFalse);
    // sample.yaml was read; broken.yaml was not.
    expect((doc['summary']! as Map<String, Object?>)['files'], 1);
    final diagnostics = [
      for (final d in doc['diagnostics']! as List<Object?>)
        d! as Map<String, Object?>,
    ];
    expect(
      diagnostics.map((d) => (d['file'], d['severity'])),
      containsAll([
        ('e2e/scenarios/broken.yaml', 'error'),
        ('e2e/test_ids.yaml', 'error'),
      ]),
    );
    for (final d in diagnostics) {
      if (d['file'] == 'e2e/scenarios/broken.yaml' ||
          d['file'] == 'e2e/test_ids.yaml') {
        expect(d['hint'], const EnMessages().unreadableFileHint);
      }
    }
    expect(
      diagnostics.map((d) => d['message']),
      contains(
        startsWith('Cannot read the scenario file e2e/scenarios/broken.yaml'),
      ),
    );
  });

  test('the same run gives the same document', () async {
    file('e2e/scenarios/sample.yaml').writeAsStringSync(
      'feature: Sample\nscenarios:\n  - name: starts\n    steps:\n'
      '      - tap: sampel_button\n      - see: missing_id\n',
    );
    final (_, first, _) = await run(['validate']);
    final (_, second, _) = await run(['validate']);
    expect(jsonEncode(second), jsonEncode(first));
  });

  test('schema reports what it wrote', () async {
    final (code, doc, _) = await run(['schema']);
    expect(code, 0);
    expect(doc['command'], 'schema');
    expect(doc['summary'], {'errors': 0, 'warnings': 0, 'files': null});
    expect(doc['result'], {
      'written': ['.scenario_patrol/schema.json'],
      'unchanged': <Object?>[],
      'deleted': <Object?>[],
    });
  });

  test('steps lists the steps as data', () async {
    final (code, doc, err) = await run(['steps'], locale: 'en');
    expect(code, 0);
    expect(err, isEmpty);
    final result = doc['result']! as Map<String, Object?>;
    final builtIn = result['builtIn']! as List<Object?>;
    expect(
      builtIn,
      contains(
        allOf(
          containsPair('name', 'tap'),
          containsPair('description', isA<String>()),
        ),
      ),
    );
    expect(result['custom'], isEmpty);
    expect(result['presets'], isEmpty);
    expect(result['flows'], isEmpty);
    // No patrol package in this project.
    expect(result['platform'], isNull);
  });

  test('an unknown format is a usage error', () async {
    final sink = IOSink(_BytesConsumer([]));
    final code = await runCli(
      ['validate', '--format', 'xml'],
      root: dir.path,
      out: sink,
      err: sink,
    );
    expect(code, 64);
  });
}

class _BytesConsumer implements StreamConsumer<List<int>> {
  _BytesConsumer(this.bytes);
  final List<int> bytes;

  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    await for (final chunk in stream) {
      bytes.addAll(chunk);
    }
  }

  @override
  Future<void> close() async {}
}
