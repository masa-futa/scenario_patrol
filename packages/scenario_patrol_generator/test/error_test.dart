// Error message tests: each directory under test/errors is a project with
// mistakes, and expected.txt / expected.en.txt are the exact output of
// `validate` in Japanese / English, and expected.json that of
// `validate --format json`.
// Run with UPDATE_GOLDENS=1 to rewrite expected.txt after an intended change.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:scenario_patrol_generator/scenario_patrol_generator.dart';
import 'package:test/test.dart';

final _update = Platform.environment['UPDATE_GOLDENS'] == '1';

void main() {
  final cases =
      Directory('test/errors').listSync().whereType<Directory>().toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  // expected.txt is Japanese (the default), expected.en.txt English.
  for (final dir in cases) {
    for (final (locale, file) in [
      ('ja', 'expected.txt'),
      ('en', 'expected.en.txt'),
    ]) {
      test('errors ${p.basename(dir.path)} ($locale)', () async {
        final out = _Capture();
        final err = _Capture();
        final code = await runCli(
          ['validate'],
          root: dir.absolute.path,
          out: out.sink,
          err: err.sink,
          messagesLocale: locale,
        );
        expect(code, 1);
        final expected = File(p.join(dir.path, file));
        final actual = await err.text;
        if (_update) {
          expected.writeAsStringSync(actual);
        } else {
          expect(actual, expected.readAsStringSync());
        }
      });
    }
  }

  // expected.json is the `--format json` document, in Japanese. Only
  // stdout carries it: stderr stays empty.
  for (final dir in cases) {
    test('errors ${p.basename(dir.path)} (json)', () async {
      final out = _Capture();
      final err = _Capture();
      final code = await runCli(
        ['validate', '--format', 'json'],
        root: dir.absolute.path,
        out: out.sink,
        err: err.sink,
        messagesLocale: 'ja',
      );
      expect(code, 1);
      expect(await err.text, isEmpty);
      final actual = await out.text;
      final document = jsonDecode(actual) as Map<String, Object?>;
      expect(document['ok'], isFalse);
      final expected = File(p.join(dir.path, 'expected.json'));
      if (_update) {
        expected.writeAsStringSync(actual);
      } else {
        expect(actual, expected.readAsStringSync());
      }
    });
  }

  test('nothing is written when validation fails', () {
    final root = Directory('test/errors/mistakes').absolute.path;
    final result = runPipeline(root);
    expect(result.ok, isFalse);
    expect(result.tests, isEmpty);
    expect(result.ids, isNull);
  });
}

class _Capture {
  final _bytes = <int>[];
  late final IOSink sink = IOSink(_BytesConsumer(_bytes));
  Future<String> get text async {
    await sink.flush();
    return utf8.decode(_bytes);
  }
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
