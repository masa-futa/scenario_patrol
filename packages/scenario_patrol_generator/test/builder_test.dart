import 'dart:async';
import 'dart:io';

import 'package:build_test/build_test.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:scenario_patrol_generator/builder.dart';
import 'package:scenario_patrol_generator/scenario_patrol_generator.dart';
import 'package:test/test.dart';

void main() {
  late Directory dir;
  final discard = IOSink(_Discard());
  File file(String path) => File(p.join(dir.path, path));

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('scenario_patrol_builder_');
    File(p.join(dir.path, 'pubspec.yaml')).writeAsStringSync('name: shop\n');
    await runCli(
      ['init', '--locale', 'en'],
      root: dir.path,
      out: discard,
      err: discard,
    );
    file('e2e/scenarios/checkout/pay.yaml')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        'feature: Pay\nscenarios:\n'
        '  - name: pays\n    steps:\n      - launch\n      - tap: Pay\n',
      );
  });
  tearDown(() => dir.deleteSync(recursive: true));

  /// The project's files as build_runner sources, except what
  /// [include] leaves out.
  Map<String, Object> sources({bool Function(String path)? include}) => {
    for (final entity in dir.listSync(recursive: true))
      if (entity is File)
        if (p.relative(entity.path, from: dir.path).replaceAll(r'\', '/')
            case final path when include == null || include(path))
          'shop|$path': entity.readAsStringSync(),
  };

  Future<List<LogRecord>> build(
    Map<String, Object> sourceAssets, {
    Map<String, Object>? outputs,
  }) async {
    final logs = <LogRecord>[];
    await testBuilder(
      ScenarioPatrolBuilder(root: dir.path),
      sourceAssets,
      rootPackage: 'shop',
      outputs: outputs,
      onLog: logs.add,
    );
    return logs;
  }

  test('declares its outputs from scenario_patrol.yaml', () {
    file('scenario_patrol.yaml').writeAsStringSync(
      'paths:\n  scenarios: qa\n  output: integration/gen\n'
      '  ids_dart: lib/src/ids.g.dart\n',
    );
    expect(ScenarioPatrolBuilder(root: dir.path).buildExtensions, {
      '^qa/{{}}.yaml': ['integration/gen/{{}}_test.dart'],
      '^qa/{{}}.yml': ['integration/gen/{{}}_test.dart'],
      r'$package$': ['lib/src/ids.g.dart'],
    });
  });

  test('writes the same files as generate', () async {
    final assets = sources();
    expect(
      await runCli(['generate'], root: dir.path, out: discard, err: discard),
      0,
    );
    String generated(String path) => file(path).readAsStringSync();
    final logs = await build(
      assets,
      outputs: {
        'shop|patrol_test/generated/sample_test.dart': generated(
          'patrol_test/generated/sample_test.dart',
        ),
        'shop|patrol_test/generated/checkout/pay_test.dart': generated(
          'patrol_test/generated/checkout/pay_test.dart',
        ),
        'shop|lib/test_ids.g.dart': generated('lib/test_ids.g.dart'),
      },
    );
    expect(logs.where((l) => l.level >= Level.SEVERE), isEmpty);
  });

  test('a scenario with errors loses only its own test', () async {
    file('e2e/scenarios/checkout/pay.yaml').writeAsStringSync(
      'feature: Pay\nscenarios:\n'
      '  - name: pays\n    steps:\n      - launch\n      - tapp: Pay\n',
    );
    final logs = await build(
      sources(),
      outputs: {
        'shop|patrol_test/generated/sample_test.dart': isNotEmpty,
        'shop|lib/test_ids.g.dart': isNotEmpty,
      },
    );
    final severe = logs.where((l) => l.level >= Level.SEVERE).toList();
    expect(severe, hasLength(1));
    expect(
      severe.single.message,
      contains('e2e/scenarios/checkout/pay.yaml:6:9'),
    );
    expect(severe.single.message, contains('tapp'));
  });

  test('errors outside scenarios give no output', () async {
    file('e2e/test_ids.yaml').writeAsStringSync('auth: [not, a, map]\n');
    final logs = await build(sources(), outputs: {});
    final severe = logs.where((l) => l.level >= Level.SEVERE).toList();
    expect(severe, isNotEmpty);
    expect(severe.first.message, contains('e2e/test_ids.yaml'));
  });

  test('builds again after a change, also with output: .', () async {
    file('scenario_patrol.yaml').writeAsStringSync('paths:\n  output: .\n');
    // One builder for both builds, like build_runner watch.
    final builder = ScenarioPatrolBuilder(root: dir.path);
    Future<void> buildWith(String text) async {
      await testBuilder(
        builder,
        sources(),
        rootPackage: 'shop',
        outputs: {
          'shop|sample_test.dart': decodedMatches(contains("'$text'")),
          'shop|checkout/pay_test.dart': isNotEmpty,
          'shop|lib/test_ids.g.dart': isNotEmpty,
        },
      );
    }

    String scenario(String text) =>
        'feature: S\nscenarios:\n'
        '  - name: s\n    steps:\n      - launch\n      - tap: $text\n';
    file('e2e/scenarios/sample.yaml').writeAsStringSync(scenario('Pay'));
    await buildWith('Pay');
    file('e2e/scenarios/sample.yaml').writeAsStringSync(scenario('Buy'));
    await buildWith('Buy');
  });

  test('reports errors in a scenario whose step does not run', () async {
    file('e2e/scenarios/checkout/pay.yaml').writeAsStringSync(
      'feature: Pay\nscenarios:\n'
      '  - name: pays\n    steps:\n      - launch\n      - tapp: Pay\n',
    );
    final logs = <LogRecord>[];
    await testBuilder(
      ScenarioPatrolBuilder(root: dir.path),
      sources(),
      rootPackage: 'shop',
      // Like `generate_for` leaving the file out.
      generateFor: {r'shop|$package$', 'shop|e2e/scenarios/sample.yaml'},
      outputs: {
        'shop|patrol_test/generated/sample_test.dart': isNotEmpty,
        'shop|lib/test_ids.g.dart': isNotEmpty,
      },
      onLog: logs.add,
    );
    expect(logs.where((l) => l.level >= Level.SEVERE).map((l) => l.message), [
      contains('e2e/scenarios/checkout/pay.yaml:6:9'),
    ]);
  });

  test('reports errors once when the package step does not run', () async {
    file('e2e/scenarios/checkout/pay.yaml').writeAsStringSync(
      'feature: Pay\nscenarios:\n'
      '  - name: pays\n    steps:\n      - launch\n      - tapp: Pay\n',
    );
    final logs = <LogRecord>[];
    await testBuilder(
      // Like `generate_for: [e2e/scenarios/**]`, which leaves out the
      // package step (build_test always runs it otherwise).
      _NoPackageStep(root: dir.path),
      sources(),
      rootPackage: 'shop',
      outputs: {'shop|patrol_test/generated/sample_test.dart': isNotEmpty},
      onLog: logs.add,
    );
    expect(logs.where((l) => l.level >= Level.SEVERE).map((l) => l.message), [
      contains('e2e/scenarios/checkout/pay.yaml:6:9'),
    ]);
  });

  test('a catalog path with glob characters is followed', () async {
    file('e2e/test_ids.yaml').renameSync(p.join(dir.path, 'e2e/ids[1].yaml'));
    file(
      'scenario_patrol.yaml',
    ).writeAsStringSync('paths:\n  ids: e2e/ids[1].yaml\n');
    final builder = ScenarioPatrolBuilder(root: dir.path);
    Future<void> buildWith(Matcher ids) => testBuilder(
      builder,
      sources(),
      rootPackage: 'shop',
      outputs: {
        'shop|patrol_test/generated/sample_test.dart': isNotEmpty,
        'shop|patrol_test/generated/checkout/pay_test.dart': isNotEmpty,
        'shop|lib/test_ids.g.dart': decodedMatches(ids),
      },
    );
    await buildWith(isNot(contains('startButton')));
    file('e2e/ids[1].yaml').writeAsStringSync('home:\n  start_button: S\n');
    await buildWith(contains('startButton'));
  });

  test('a catalog with errors among the scenarios gives no output', () {
    file(
      'e2e/test_ids.yaml',
    ).renameSync(p.join(dir.path, 'e2e/scenarios/ids.yaml'));
    file(
      'scenario_patrol.yaml',
    ).writeAsStringSync('paths:\n  ids: e2e/scenarios/ids.yaml\n');
    file('e2e/scenarios/ids.yaml').writeAsStringSync('auth: [not, a, map]\n');
    final result = runPipeline(dir.path, partial: true);
    expect(result.ok, isFalse);
    expect(result.ids, isNull);
    expect(result.tests, isEmpty);
  });

  test(
    'runs the pipeline again after it failed, on the same contents',
    () async {
      final builder = ScenarioPatrolBuilder(root: dir.path);
      final assets = sources();
      // A folder that cannot be listed for a moment: listing the scenarios
      // throws, and the pipeline with it.
      final folder = Directory(p.join(dir.path, 'e2e/scenarios/checkout'));
      await Process.run('chmod', ['000', folder.path]);
      addTearDown(() => Process.runSync('chmod', ['755', folder.path]));
      // root, and some file systems, list it anyway: nothing to test then.
      try {
        folder.listSync();
        markTestSkipped('the folder can still be listed after chmod 000');
        return;
      } on FileSystemException {
        // As intended.
      }
      final logs = <LogRecord>[];
      await testBuilder(builder, assets, rootPackage: 'shop', onLog: logs.add);
      expect(logs.where((l) => l.level >= Level.SEVERE), isNotEmpty);
      await Process.run('chmod', ['755', folder.path]);
      await testBuilder(
        builder,
        assets,
        rootPackage: 'shop',
        outputs: {
          'shop|patrol_test/generated/sample_test.dart': isNotEmpty,
          'shop|patrol_test/generated/checkout/pay_test.dart': isNotEmpty,
          'shop|lib/test_ids.g.dart': isNotEmpty,
        },
      );
    },
    testOn: '!windows',
  );

  test('a file name with a space is still a scenario file', () async {
    file('e2e/scenarios/bad name.yaml').writeAsStringSync('scenarios: [\n');
    final result = runPipeline(dir.path, partial: true);
    expect(result.ok, isFalse);
    expect(
      result.tests.keys,
      contains('patrol_test/generated/sample_test.dart'),
    );
    expect(result.ids, isNotNull);
  });

  test('says so when no scenario is in the sources', () async {
    final logs = await build(
      sources(include: (path) => !path.startsWith('e2e/scenarios/')),
      outputs: {'shop|lib/test_ids.g.dart': isNotEmpty},
    );
    expect(
      logs.map((l) => l.message),
      contains(contains("are not in build_runner's sources")),
    );
  });
}

class _NoPackageStep extends ScenarioPatrolBuilder {
  _NoPackageStep({required super.root});

  @override
  Map<String, List<String>> get buildExtensions => {
    for (final e in super.buildExtensions.entries)
      if (e.key != r'$package$') e.key: e.value,
  };
}

class _Discard implements StreamConsumer<List<int>> {
  @override
  Future<void> addStream(Stream<List<int>> stream) => stream.drain();
  @override
  Future<void> close() async {}
}
