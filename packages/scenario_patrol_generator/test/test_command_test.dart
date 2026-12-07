import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:scenario_patrol_generator/src/cli/cli.dart';
import 'package:scenario_patrol_generator/src/cli/test_command.dart';
import 'package:scenario_patrol_generator/src/validator/en_messages.dart';
import 'package:scenario_patrol_generator/src/validator/messages.dart';
import 'package:test/test.dart';

void main() {
  group('TestArguments.parse', () {
    test('paths come before the first option', () {
      final a = TestArguments.parse([
        'e2e/scenarios/login.yaml',
        'e2e/scenarios/cart',
        '--flavor',
        'dev',
        'not/a/path',
      ]);
      expect(a.paths, ['e2e/scenarios/login.yaml', 'e2e/scenarios/cart']);
      expect(a.forwarded, ['--flavor', 'dev', 'not/a/path']);
    });

    test('-- ends the paths and is dropped', () {
      final a = TestArguments.parse(['a.yaml', '--', 'x', '--tags', 'smoke']);
      expect(a.paths, ['a.yaml']);
      expect(a.forwarded, ['x', '--tags', 'smoke']);
    });

    test('a later -- is forwarded', () {
      final a = TestArguments.parse(['-d', 'emulator-5554', '--', 'x']);
      expect(a.paths, isEmpty);
      expect(a.forwarded, ['-d', 'emulator-5554', '--', 'x']);
    });

    test('knows when patrol is given a target', () {
      for (final args in [
        ['-t', 'x'],
        ['--target', 'x'],
        ['--target=x'],
        ['-tx'],
      ]) {
        expect(TestArguments.parse(args).forwardsTarget, isTrue);
      }
      expect(TestArguments.parse(['--tags', 'x']).forwardsTarget, isFalse);
    });
  });

  group('test command', () {
    late Directory dir;
    late _Collect out;
    late _Collect err;
    late List<(String, List<String>, String)> calls;
    var exitCode = 0;
    Object? startError;

    Future<int> fakeRun(
      String executable,
      List<String> arguments, {
      required String workingDirectory,
    }) async {
      calls.add((executable, arguments, workingDirectory));
      if (startError case final e?) throw e;
      return exitCode;
    }

    File file(String path) => File(p.join(dir.path, path));

    void scenario(String path, [String feature = 'Feature']) => file(path)
      ..createSync(recursive: true)
      ..writeAsStringSync('''
feature: $feature
scenarios:
  - name: opens
    steps:
      - launch
''');

    Future<int> run(List<String> args, {String? locale}) async {
      final o = IOSink(out);
      final e = IOSink(err);
      final code = await runCli(
        ['test', ...args],
        root: dir.path,
        out: o,
        err: e,
        messagesLocale: locale,
        runProcess: fakeRun,
      );
      await o.close();
      await e.close();
      return code;
    }

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('scenario_patrol_');
      file('pubspec.yaml').writeAsStringSync('name: shop\n');
      final discard = IOSink(_Collect());
      await runCli(['init'], root: dir.path, out: discard, err: discard);
      file('e2e/scenarios/sample.yaml').deleteSync();
      scenario('e2e/scenarios/login.yaml');
      scenario('e2e/scenarios/cart/add.yml');
      scenario('e2e/scenarios/cart/remove.yaml');
      out = _Collect();
      err = _Collect();
      calls = [];
      exitCode = 0;
      startError = null;
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('generates, then runs every generated test', () async {
      expect(await run([]), 0);
      expect(calls, hasLength(1));
      final (executable, args, workingDirectory) = calls.single;
      expect(executable, 'patrol');
      expect(workingDirectory, dir.path);
      expect(args, [
        'test',
        '--target',
        'patrol_test/generated/cart/add_test.dart',
        '--target',
        'patrol_test/generated/cart/remove_test.dart',
        '--target',
        'patrol_test/generated/login_test.dart',
      ]);
      expect(
        file('patrol_test/generated/login_test.dart').existsSync(),
        isTrue,
      );
      expect(file('lib/test_ids.g.dart').existsSync(), isTrue);
      expect(out.text, contains('実行: patrol test --target'));
    });

    test('runs the tests of the files and folders given', () async {
      expect(
        await run([
          'e2e/scenarios/login.yaml',
          './e2e/scenarios/cart/',
          'e2e/scenarios/login.yaml',
        ]),
        0,
      );
      expect(calls.single.$2, [
        'test',
        '--target',
        'patrol_test/generated/login_test.dart',
        '--target',
        'patrol_test/generated/cart/add_test.dart',
        '--target',
        'patrol_test/generated/cart/remove_test.dart',
      ]);
    });

    test('forwards patrol arguments unchanged', () async {
      expect(
        await run([
          'e2e/scenarios/login.yaml',
          '--flavor',
          'dev',
          '--dart-define=EMAIL=a@example.com',
          '--tags',
          'smoke',
          '-d',
          'emulator-5554',
        ]),
        0,
      );
      expect(calls.single.$2, [
        'test',
        '--target',
        'patrol_test/generated/login_test.dart',
        '--flavor',
        'dev',
        '--dart-define=EMAIL=a@example.com',
        '--tags',
        'smoke',
        '-d',
        'emulator-5554',
      ]);
    });

    test('leaves the targets to patrol when it is given one', () async {
      expect(await run(['--target', 'patrol_test/my_test.dart']), 0);
      expect(calls.single.$2, ['test', '--target', 'patrol_test/my_test.dart']);
    });

    test('ends with the exit code of patrol test', () async {
      exitCode = 3;
      expect(await run([]), 3);
    });

    test('follows paths.scenarios and paths.output', () async {
      final config = file('scenario_patrol.yaml');
      config.writeAsStringSync(
        config
            .readAsStringSync()
            .replaceFirst(
              'output: patrol_test/generated',
              'output: patrol_test/e2e',
            )
            .replaceFirst(
              'scenarios: e2e/scenarios',
              'scenarios: e2e/scenarios/cart',
            ),
      );
      expect(await run(['e2e/scenarios/cart/add.yml']), 0, reason: err.text);
      expect(calls.single.$2, [
        'test',
        '--target',
        'patrol_test/e2e/add_test.dart',
      ]);
    });

    test('stops on validation errors without running patrol', () async {
      file('e2e/scenarios/login.yaml').writeAsStringSync('''
feature: Login
scenarios:
  - name: opens
    steps:
      - tapp: login_button
''');
      expect(await run([]), 1);
      expect(calls, isEmpty);
      expect(err.text, contains('login.yaml:5'));
      expect(
        file('patrol_test/generated/login_test.dart').existsSync(),
        isFalse,
      );
    });

    test('reports paths that are not scenarios', () async {
      file('e2e/scenarios/notes.txt').writeAsStringSync('');
      file('docs/other.yaml').createSync(recursive: true);
      Directory(p.join(dir.path, 'e2e/scenarios/empty')).createSync();
      expect(
        await run([
          'e2e/scenarios/nope.yaml',
          'e2e/scenarios/notes.txt',
          'docs/other.yaml',
          'e2e/scenarios/empty',
        ], locale: 'en'),
        64,
      );
      expect(calls, isEmpty);
      const msg = EnMessages();
      expect(
        err.text,
        contains(msg.testPathNotFound('e2e/scenarios/nope.yaml')),
      );
      expect(
        err.text,
        contains(msg.testNotScenario('e2e/scenarios/notes.txt')),
      );
      expect(
        err.text,
        contains(msg.testNotInScenarios('docs/other.yaml', 'e2e/scenarios')),
      );
      expect(err.text, contains(msg.testNoScenariosIn('e2e/scenarios/empty')));
      // Nothing is written when an argument is wrong.
      expect(
        file('patrol_test/generated/login_test.dart').existsSync(),
        isFalse,
      );
    });

    test('a flow file is not a scenario', () async {
      final config = file('scenario_patrol.yaml');
      config.writeAsStringSync(
        config.readAsStringSync().replaceFirst(
          'flows: e2e/flows',
          'flows: e2e/scenarios/flows',
        ),
      );
      file('e2e/scenarios/flows/sign_in.yaml')
        ..createSync(recursive: true)
        ..writeAsStringSync('''
flow: sign_in
steps:
  - launch
''');
      expect(await run(['e2e/scenarios/flows/sign_in.yaml']), 64);
      expect(
        err.text,
        contains(
          const JaMessages().testNotScenario(
            'e2e/scenarios/flows/sign_in.yaml',
          ),
        ),
      );
    });

    test('says when there is nothing to run', () async {
      for (final f in Directory(
        p.join(dir.path, 'e2e/scenarios'),
      ).listSync(recursive: true).whereType<File>()) {
        f.deleteSync();
      }
      expect(await run([]), 1);
      expect(calls, isEmpty);
      expect(
        err.text,
        contains(const JaMessages().testNothingToRun('e2e/scenarios')),
      );
    });

    test('says how to install patrol when it is missing', () async {
      startError = const ProcessException('patrol', ['test'], 'not found', 2);
      expect(await run([], locale: 'en'), 1);
      expect(
        err.text,
        contains(const EnMessages().testPatrolNotFound('patrol')),
      );
      // The tests were generated before patrol was looked for.
      expect(
        file('patrol_test/generated/login_test.dart').existsSync(),
        isTrue,
      );
    });

    test('shows why patrol could not be started', () async {
      startError = const ProcessException(
        'patrol',
        ['test'],
        'Permission denied',
        13,
      );
      expect(await run([], locale: 'en'), 1);
      expect(
        err.text,
        contains(
          const EnMessages().testPatrolNotStarted(
            'patrol',
            'Permission denied',
          ),
        ),
      );
      expect(err.text, isNot(contains('not found')));
    });

    test('hides the values of --dart-define in the log', () async {
      expect(
        await run([
          'e2e/scenarios/login.yaml',
          '--dart-define=PASSWORD=secret',
          '--dart-define',
          'TOKEN=abc=def',
          '--flavor',
          'dev',
        ]),
        0,
      );
      expect(
        out.text,
        contains(
          'patrol test --target patrol_test/generated/login_test.dart '
          '--dart-define=PASSWORD=*** --dart-define TOKEN=*** --flavor dev',
        ),
      );
      expect(out.text, isNot(contains('secret')));
      expect(out.text, isNot(contains('abc')));
      // patrol still gets the values.
      expect(calls.single.$2, contains('--dart-define=PASSWORD=secret'));
      expect(calls.single.$2, contains('TOKEN=abc=def'));
    });

    test('a test path with a comma is an error before writing', () async {
      scenario('e2e/scenarios/checkout,guest.yaml');
      expect(await run([], locale: 'en'), 1);
      expect(calls, isEmpty);
      expect(
        err.text,
        contains(
          const EnMessages().testTargetComma(
            'patrol_test/generated/checkout,guest_test.dart',
          ),
        ),
      );
      expect(
        file('patrol_test/generated/login_test.dart').existsSync(),
        isFalse,
      );
    });

    test('--help prints the usage without running anything', () async {
      expect(await run(['--help']), 0);
      expect(calls, isEmpty);
      expect(out.text, contains('patrol test --help'));
    });
  });
}

class _Collect implements StreamConsumer<List<int>> {
  final _bytes = <int>[];
  String get text => utf8.decode(_bytes);
  @override
  Future<void> addStream(Stream<List<int>> stream) =>
      stream.forEach(_bytes.addAll);
  @override
  Future<void> close() async {}
}
