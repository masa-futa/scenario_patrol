import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:scenario_patrol_generator/scenario_patrol_generator.dart';
import 'package:scenario_patrol_generator/src/cli/watch.dart';
import 'package:scenario_patrol_generator/src/config/config.dart';
import 'package:scenario_patrol_generator/src/emitter/test_emitter.dart'
    show generatedMarker;
import 'package:test/test.dart';

void main() {
  late Directory dir;
  File file(String path) => File(p.join(dir.path, path));

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('scenario_patrol_watch_');
    File(p.join(dir.path, 'pubspec.yaml')).writeAsStringSync('name: shop\n');
    final discard = IOSink(_Capture());
    await runCli(
      ['init', '--locale', 'en'],
      root: dir.path,
      out: discard,
      err: discard,
    );
  });
  tearDown(() => dir.deleteSync(recursive: true));

  const scenario = 'e2e/scenarios/sample.yaml';
  const test_ = 'patrol_test/generated/sample_test.dart';

  String scenarioWith(String step) =>
      'feature: Sample\nscenarios:\n'
      '  - name: starts\n    steps:\n      - launch\n      - $step\n';

  group('generate --watch', () {
    late Completer<void> stop;
    late StreamController<WatchRun> runs;
    late StreamIterator<WatchRun> next;
    late _Capture out;
    late _Capture err;
    late Future<int> exit;

    setUp(() async {
      file(scenario).writeAsStringSync(scenarioWith('tap: Start'));
      stop = Completer<void>();
      runs = StreamController<WatchRun>();
      next = StreamIterator(runs.stream);
      out = _Capture();
      err = _Capture();
      exit = runCli(
        ['generate', '--watch'],
        root: dir.path,
        out: IOSink(out),
        err: IOSink(err),
        watch: WatchOptions(
          stop: stop.future,
          debounce: const Duration(milliseconds: 50),
          onRun: runs.add,
        ),
      );
      // The first run, then the watchers are set up.
      expect(
        await _nextRun(next),
        isA<WatchRun>().having((r) => r.ok, 'ok', true),
      );
      await _waitFor(() => out.text.contains('Watching for changes'));
    });

    tearDown(() async {
      if (!stop.isCompleted) stop.complete();
      await exit;
      await next.cancel();
    });

    test('generates again when a scenario changes', () async {
      expect(file(test_).readAsStringSync(), contains("'Start'"));
      file(scenario).writeAsStringSync(scenarioWith('tap: Begin'));
      final run = await _nextRun(next);
      expect(run.ok, isTrue);
      expect(file(test_).readAsStringSync(), contains("'Begin'"));
      expect(out.text, contains('Changed: $scenario. Generating again.'));
    });

    test('reports errors and keeps the previous output', () async {
      final before = file(test_).readAsStringSync();
      file(scenario).writeAsStringSync(scenarioWith('tapp: Start'));
      final run = await _nextRun(next);
      expect(run.ok, isFalse);
      expect(err.text, contains('$scenario:6:9'));
      expect(out.text, contains('the files generated last time were kept'));
      expect(file(test_).readAsStringSync(), before);

      // Fixing it generates again.
      file(scenario).writeAsStringSync(scenarioWith('tap: Again'));
      expect((await _nextRun(next)).ok, isTrue);
      expect(file(test_).readAsStringSync(), contains("'Again'"));
    });

    test('generates again when the catalog changes', () async {
      file(
        'e2e/test_ids.yaml',
      ).writeAsStringSync('home:\n  start_button: Start\n');
      expect((await _nextRun(next)).ok, isTrue);
      expect(
        file('lib/test_ids.g.dart').readAsStringSync(),
        contains('startButton'),
      );
    });

    test('follows a changed scenario_patrol.yaml', () async {
      Directory(p.join(dir.path, 'qa')).createSync();
      file('qa/other.yaml').writeAsStringSync(scenarioWith('tap: Other'));
      file(
        'scenario_patrol.yaml',
      ).writeAsStringSync('paths:\n  scenarios: qa\n');
      expect((await _nextRun(next)).ok, isTrue);
      expect(
        file('patrol_test/generated/other_test.dart').existsSync(),
        isTrue,
      );
      // The new directory is watched.
      file('qa/other.yaml').writeAsStringSync(scenarioWith('tap: Moved'));
      expect((await _nextRun(next)).ok, isTrue);
      expect(
        file('patrol_test/generated/other_test.dart').readAsStringSync(),
        contains("'Moved'"),
      );
    });

    test('stops cleanly', () async {
      stop.complete();
      expect(await exit, 0);
      expect(out.text, contains('Stopped watching.'));
    });
  });

  test('--watch prints text only', () async {
    final err = _Capture();
    final code = await runCli(
      ['generate', '--watch', '--format', 'json'],
      root: dir.path,
      out: IOSink(_Capture()),
      err: IOSink(err),
    );
    expect(code, 64);
    expect(err.text, contains('--format json'));
  });

  test('--watch cannot be combined with --check', () async {
    final err = _Capture();
    final code = await runCli(
      ['generate', '--watch', '--check'],
      root: dir.path,
      out: IOSink(_Capture()),
      err: IOSink(err),
    );
    expect(code, 64);
    expect(err.text, contains('cannot be used together'));
  });

  group('GenerateWatcher', () {
    late Completer<void> stop;
    late int runCount;
    late Future<int> exit;
    late GenerateWatcher watcher;

    setUp(() async {
      stop = Completer<void>();
      runCount = 0;
      final config = ScenarioPatrolConfig(root: dir.path);
      final ran = Completer<void>();
      watcher = GenerateWatcher(
        root: dir.path,
        out: IOSink(_Capture()),
        options: WatchOptions(
          stop: stop.future,
          debounce: const Duration(milliseconds: 50),
          onRun: (_) {
            if (!ran.isCompleted) ran.complete();
          },
        ),
        generate: () {
          runCount++;
          return WatchRun(ok: true, config: config);
        },
      );
      exit = watcher.run();
      await ran.future;
    });
    tearDown(() async {
      if (!stop.isCompleted) stop.complete();
      await exit;
    });

    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 200));

    test('runs once for a burst of changes', () async {
      watcher
        ..changed('e2e/scenarios/a.yaml')
        ..changed('e2e/scenarios/b.yaml')
        ..changed('e2e/test_ids.yaml')
        ..changed('patrol_test/steps/login.dart')
        ..changed('scenario_patrol.yaml');
      await settle();
      expect(runCount, 2);
    });

    test('ignores what generate writes and unrelated files', () async {
      file('patrol_test/generated/a_test.dart')
        ..createSync(recursive: true)
        ..writeAsStringSync('$generatedMarker from e2e/scenarios/a.yaml\n');
      await settle();
      expect(runCount, 1);
      watcher
        ..changed('patrol_test/generated/a_test.dart')
        ..changed('lib/test_ids.g.dart')
        ..changed('.scenario_patrol/schema.json')
        ..changed('e2e/scenarios/.a.yaml.swp')
        ..changed('e2e/scenarios/notes.txt')
        ..changed('README.md');
      await settle();
      expect(runCount, 1);
    });
  });

  group('GenerateWatcher edge cases', () {
    late Completer<void> stop;
    late Future<int> exit;
    late List<WatchRun> runs;

    /// Starts a watcher whose runs call [generate] (by default: report
    /// success with [config]) and waits for its first run.
    Future<GenerateWatcher> start({
      ScenarioPatrolConfig? config,
      WatchRun Function(int run)? generate,
      IOSink? err,
    }) async {
      stop = Completer<void>();
      runs = [];
      final first = Completer<void>();
      final c = config ?? ScenarioPatrolConfig(root: dir.path);
      var count = 0;
      final watcher = GenerateWatcher(
        root: dir.path,
        out: IOSink(_Capture()),
        err: err,
        options: WatchOptions(
          stop: stop.future,
          debounce: const Duration(milliseconds: 50),
          onRun: (r) {
            runs.add(r);
            if (!first.isCompleted) first.complete();
          },
        ),
        generate: () {
          count++;
          return generate?.call(count) ?? WatchRun(ok: true, config: c);
        },
      );
      exit = watcher.run();
      await first.future;
      return watcher;
    }

    tearDown(() async {
      if (!stop.isCompleted) stop.complete();
      expect(await exit, 0);
    });

    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 200));

    test('with output: . inputs still count, generated tests do not', () async {
      final watcher = await start(
        config: ScenarioPatrolConfig(root: dir.path, output: '.'),
      );
      // Generated tests: by their header, or, once deleted, by the scenario
      // they come from.
      file(
        'e2e/scenarios/sample_test.dart',
      ).writeAsStringSync('$generatedMarker from e2e/scenarios/sample.yaml\n');
      watcher.changed('e2e/scenarios/sample_test.dart');
      // The test of e2e/scenarios/sample.yaml, not there (yet).
      watcher.changed('sample_test.dart');
      await settle();
      expect(runs, hasLength(1));
      // A hand-written test with custom steps in it is an input.
      file('patrol_test/steps/login_test.dart')
        ..createSync(recursive: true)
        ..writeAsStringSync('// custom steps\n');
      // (The real watchers see these files too: count runs from here.)
      var before = runs.length;
      watcher.changed('patrol_test/steps/login_test.dart');
      await settle();
      expect(runs.length, greaterThan(before));
      before = runs.length;
      watcher.changed('e2e/scenarios/sample.yaml');
      await settle();
      expect(runs.length, greaterThan(before));
      before = runs.length;
      watcher.changed('patrol_test/steps/login.dart');
      await settle();
      expect(runs.length, greaterThan(before));
    });

    test('a change to the app under lib/ counts', () async {
      final watcher = await start();
      watcher.changed('lib/widgets/product_card.dart');
      await settle();
      expect(runs, hasLength(2));
    });

    test('pubspec.yaml counts', () async {
      final watcher = await start();
      watcher.changed('pubspec.yaml');
      await settle();
      expect(runs, hasLength(2));
    });

    test('a watcher that fails is reported and set up again', () async {
      final err = _Capture();
      final watcher = await start(err: IOSink(err));
      watcher.watcherFailed(
        'e2e/scenarios',
        const FileSystemException('Watch failed', 'e2e/scenarios'),
      );
      await _waitFor(() => runs.length == 2);
      expect(
        err.text,
        allOf(contains('e2e/scenarios'), contains('Watch failed')),
      );
      // The new watchers see changes.
      file(
        'e2e/scenarios/sample.yaml',
      ).writeAsStringSync(scenarioWith('tap: Again'));
      await _waitFor(() => runs.length == 3);
    });

    test('a run that throws is reported and watching goes on', () async {
      final err = _Capture();
      final watcher = await start(
        err: IOSink(err),
        generate: (run) {
          if (run == 1) {
            throw const FileSystemException(
              'Cannot open file',
              'e2e/scenarios/gone.yaml',
            );
          }
          return WatchRun(
            ok: true,
            config: ScenarioPatrolConfig(root: dir.path),
          );
        },
      );
      expect(runs.single.ok, isFalse);
      await _waitFor(() => err.text.contains('e2e/scenarios/gone.yaml'));
      watcher.changed('e2e/scenarios/sample.yaml');
      await settle();
      expect(runs.map((r) => r.ok), [false, true]);
    });

    test(
      'a change made while the first run read the files is not lost',
      () async {
        await start(
          generate: (run) {
            // Saved after the run read the scenario, before the watchers
            // were ready.
            if (run == 1) {
              file(
                'e2e/scenarios/sample.yaml',
              ).writeAsStringSync(scenarioWith('tap: During'));
            }
            return WatchRun(
              ok: true,
              config: ScenarioPatrolConfig(root: dir.path),
            );
          },
        );
        await _waitFor(() => runs.length == 2);
      },
    );

    test('notices a directory created later', () async {
      final config = ScenarioPatrolConfig(
        root: dir.path,
        ids: 'catalog/ids.yaml',
      );
      await start(config: config);
      Directory(p.join(dir.path, 'catalog')).createSync();
      await _waitFor(() => runs.length >= 2);
      // Watchers for the new directory are ready after that run.
      final before = runs.length;
      await settle();
      file('catalog/ids.yaml').writeAsStringSync('home:\n  start: Start\n');
      await _waitFor(() => runs.length > before);
    });
  });
}

/// Waits for the next run, failing instead of hanging if none comes.
Future<WatchRun> _nextRun(StreamIterator<WatchRun> runs) async {
  final hasNext = await runs.moveNext().timeout(const Duration(seconds: 20));
  expect(hasNext, isTrue);
  return runs.current;
}

Future<void> _waitFor(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 20));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) fail('timed out');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

class _Capture implements StreamConsumer<List<int>> {
  final _bytes = <int>[];
  String get text => utf8.decode(_bytes, allowMalformed: true);

  @override
  Future<void> addStream(Stream<List<int>> stream) =>
      stream.forEach(_bytes.addAll);
  @override
  Future<void> close() async {}
}
