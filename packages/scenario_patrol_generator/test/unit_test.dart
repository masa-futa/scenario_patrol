import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:json_schema/json_schema.dart';
import 'package:path/path.dart' as p;
import 'package:scenario_patrol_generator/scenario_patrol_generator.dart'
    hide runPipeline, runCli;
import 'package:scenario_patrol_generator/scenario_patrol_generator.dart'
    as generator
    show runPipeline, runCli;
import 'package:scenario_patrol_generator/src/cli/output.dart';
import 'package:scenario_patrol_generator/src/config/config.dart';
import 'package:scenario_patrol_generator/src/emitter/emit_context.dart';
import 'package:scenario_patrol_generator/src/emitter/test_emitter.dart';
import 'package:scenario_patrol_generator/src/generated_files.dart';
import 'package:scenario_patrol_generator/src/generator.dart'
    show loadProjectSteps;
import 'package:scenario_patrol_generator/src/model/values.dart';
import 'package:scenario_patrol_generator/src/parser/yaml_source.dart';
import 'package:scenario_patrol_generator/src/resolver/dart_discovery.dart';
import 'package:scenario_patrol_generator/src/resolver/test_names.dart';
import 'package:scenario_patrol_generator/src/resolver/values.dart';
import 'package:scenario_patrol_generator/src/schema/schema.dart';
import 'package:scenario_patrol_generator/src/steps/registry.dart';
import 'package:scenario_patrol_generator/src/validator/diagnostic.dart';
import 'package:scenario_patrol_generator/src/validator/en_messages.dart';
import 'package:scenario_patrol_generator/src/validator/messages.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  final ctx = EmitContext(
    locale: null,
    launch: null,
    outputFile: 'patrol_test/generated/a_test.dart',
  );

  ValueReader reader([Map<String, String> vars = const {}]) =>
      ValueReader(Diagnostics(), const JaMessages(), vars: vars);

  group('text', () {
    test('expands file variables at generation time', () {
      final text = reader({
        'name': 'Alice',
      }).text(loadYamlNode('Hi \${name}!'), 't');
      expect(text!.toDart(ctx), "'Hi Alice!'");
    });

    test('a single env value becomes the constant itself', () {
      final text = reader().text(loadYamlNode('"\${env.EMAIL}"'), 't');
      expect(text!.toDart(ctx), '_env_EMAIL');
      expect(text.env, {'EMAIL'});
    });

    test('mixed env values are interpolated', () {
      final text = reader().text(loadYamlNode('"Hi \${env.NAME}"'), 't');
      expect(text!.toDart(ctx), r"'Hi ${_env_NAME}'");
    });

    test(r"escapes quotes, backslashes and $", () {
      final text = reader().text(loadYamlNode(r'''"it's \\ $5"'''), 't');
      expect(text!.toDart(ctx), r"'it\'s \\ \$5'");
    });

    test('keeps numbers as written', () {
      final text = reader().text(loadYamlNode('0123'), 't');
      expect(text!.toDart(ctx), "'0123'");
    });

    test('reports undefined variables with suggestions', () {
      final r = reader({'greeting': 'Hi'});
      expect(r.text(loadYamlNode('\${greting}'), 't'), isNull);
      expect(r.diags.all.single.suggestions, ['greeting']);
    });

    test('reports an unclosed variable', () {
      final r = reader();
      expect(r.text(loadYamlNode(r'Hi ${name'), 't'), isNull);
      expect(r.diags.hasErrors, isTrue);
    });
  });

  group('examples (#42)', () {
    ValueReader rowReader(Map<String, String> values) =>
        reader().withExample(ExampleRow(values, number: 2, line: 7));

    test('expands a column of the current row', () {
      final text = rowReader({
        'email': 'abc',
      }).text(loadYamlNode(r'"to ${example.email}"'), 't');
      expect(text!.toDart(ctx), "'to abc'");
    });

    test('a value is plain text, not a variable or Dart', () {
      final text = rowReader({
        'v': r"it's ${env.X} $1",
      }).text(loadYamlNode(r'"${example.v}"'), 't');
      expect(text!.toDart(ctx), r"'it\'s \${env.X} \$1'");
      expect(text.env, isEmpty);
    });

    test('a column can have any name a row can have', () {
      final text = rowReader({
        'ケース': '空のメール',
      }).text(loadYamlNode(r'"${example.ケース}"'), 't');
      expect(text!.toDart(ctx), "'空のメール'");
    });

    test('a name expands columns and keeps other text as written', () {
      final name = rowReader({
        'case': 'an empty email',
      }).name(loadYamlNode(r'"${example.case} (${greeting})"'), 'name');
      expect(name, r'an empty email (${greeting})');
    });

    test('reports a column missing from the row, with close matches', () {
      final r = rowReader({'message': 'Hi'});
      expect(r.text(loadYamlNode(r'"${example.mesage}"'), 't'), isNull);
      final d = r.diags.all.single;
      expect(
        d.message,
        const JaMessages().exampleColumnMissing('mesage', 2, 7),
      );
      expect(d.suggestions, ['message']);
    });

    test('reports a column used outside a scenario with examples', () {
      final r = reader();
      expect(r.name(loadYamlNode(r'"${example.case}"'), 'name'), isNull);
      expect(
        r.diags.all.single.message,
        const JaMessages().exampleOutsideExamples('case'),
      );
    });

    group('in a project', () {
      late Directory dir;

      setUp(() async {
        dir = Directory.systemTemp.createTempSync('scenario_patrol_');
        File(
          p.join(dir.path, 'pubspec.yaml'),
        ).writeAsStringSync('name: shop\n');
        await runCli(
          ['init'],
          root: dir.path,
          out: IOSink(_Discard()),
          err: IOSink(_Discard()),
        );
      });
      tearDown(() => dir.deleteSync(recursive: true));

      GenerationResult run(String yaml) {
        File(
          p.join(dir.path, 'e2e', 'scenarios', 'rows.yaml'),
        ).writeAsStringSync(yaml);
        return runPipeline(dir.path);
      }

      test('makes one test per row', () {
        final result = run(r'''
feature: Rows
scenarios:
  - name: "says ${example.word}"
    examples:
      - { word: hello }
      - { word: 42 }
    steps:
      - launch
      - see: "${example.word}"
''');
        expect(
          result.ok,
          isTrue,
          reason: '${result.diags.all.map((d) => d.message)}',
        );
        final code = result.tests['patrol_test/generated/rows_test.dart']!;
        expect(code, contains("'says hello'"));
        expect(code, contains("'says 42'"));
        expect(code, contains("shownText('hello')"));
        expect(code, contains("shownText('42')"));
        expect(code, contains('// example: rows.yaml:5  { word: hello }'));
      });

      test('app.args of the scenario can use the row', () {
        final result = run(r'''
feature: Rows
scenarios:
  - name: "starts on ${example.flavor}"
    examples:
      - { flavor: dev }
      - { flavor: staging }
    app:
      args: { flavor: "${example.flavor}" }
    steps:
      - launch
''');
        expect(
          result.ok,
          isTrue,
          reason: '${result.diags.all.map((d) => d.message)}',
        );
        final code = result.tests['patrol_test/generated/rows_test.dart']!;
        expect(code, contains("'flavor': 'dev'"));
        expect(code, contains("'flavor': 'staging'"));
      });

      test('reports a mistake in the steps once, not once per row', () {
        final result = run(r'''
feature: Rows
scenarios:
  - name: "says ${example.word}"
    examples:
      - { word: hello }
      - { word: bye }
    steps:
      - launch
      - taps: x
''');
        expect(result.diags.errorCount, 1);
      });

      test('names made from rows must differ', () {
        final result = run(r'''
feature: Rows
scenarios:
  - name: says a word
    examples:
      - { word: hello }
      - { word: bye }
    steps:
      - launch
''');
        final d = result.diags.all.single;
        expect(
          d.message,
          const JaMessages().duplicateExampleName('says a word'),
        );
        expect(d.span!.start.line + 1, 6);
      });
    });
  });

  group('YAML preflight', () {
    List<String> check(String yaml) {
      final diags = Diagnostics();
      parseYaml('a.yaml', yaml, diags, const JaMessages());
      return [for (final d in diags.all) d.message];
    }

    test('accepts symbols inside text', () {
      expect(check('feature: "案内:　確認"\n'), isEmpty);
      expect(check("feature: '案内:　確認'\n"), isEmpty);
      expect(check('see: "例: { text: \${env.NAME} }"\n'), isEmpty);
      expect(check('steps:\n  - see: 案内：確認\n'), isEmpty);
      expect(check('feature: Login  # 全角　スペース：コメント\n'), isEmpty);
      expect(check("feature: it's fine\n"), isEmpty);
      expect(check('text: |\n  一行目：　全角\n  \${env.NAME}\nnext: ok\n'), isEmpty);
    });

    test('accepts strings that continue onto the next line', () {
      expect(check('feature: "一行目\n  案内:　確認"\nnext: ok\n'), isEmpty);
      expect(check("feature: '一行目\n  案内:　確認'\nnext: ok\n"), isEmpty);
      expect(check('feature: "一行目\n# 本文の続き：　です"\n'), isEmpty);
    });

    test('a quote inside a plain scalar opens no string', () {
      expect(
        check(
          'feature: Press " to continue\n'
          'scenarios:\n'
          '  - name: "案内:　確認"\n'
          '    steps:\n'
          '      - launch\n',
        ),
        isEmpty,
      );
      expect(check("feature: it's \"fine\"\nnext: '案内:　確認'\n"), isEmpty);
    });

    test('uses the parser to find strings in flow maps', () {
      expect(
        check(
          'feature: Login\n'
          'scenarios:\n'
          '  - {"name":"一行目\n'
          '      案内:　確認", "steps":[launch]}\n',
        ),
        isEmpty,
      );
    });

    test('survives a YAML alias that refers to itself', () {
      // `yaml` can build a list that contains itself; walking it must stop.
      final diags = Diagnostics();
      final source = parseYaml(
        'a.yaml',
        'feature: &loop [*loop]\nscenarios: []\n',
        diags,
        const JaMessages(),
      );
      expect(source.root, isNull);
      expect(diags.all.single.message, startsWith('YAML の書き方に誤りがあります'));
    });

    test('checks lines again after a multi-line string ends', () {
      expect(check('feature: "一行目\n  二行目"\nsteps：\n'), [
        const JaMessages().fullWidthColon,
      ]);
    });

    test('reports structural full-width characters', () {
      expect(check('steps：\n  - launch\n'), [
        const JaMessages().fullWidthColon,
      ]);
      expect(check('name:　value\n'), [const JaMessages().fullWidthSpace]);
      expect(check('steps:\n　- launch\n'), [const JaMessages().fullWidthSpace]);
    });

    test('reports an unquoted variable in a flow map', () {
      expect(check('- enterText: { target: a, text: \${env.X} }\n'), [
        const JaMessages().unquotedVariable,
      ]);
    });

    test('checks lines again after a block scalar ends', () {
      expect(check('text: |\n  本文\nsteps：\n'), [
        const JaMessages().fullWidthColon,
      ]);
    });
  });

  group('duration', () {
    for (final (input, ms) in [
      ('500ms', 500),
      ('10s', 10000),
      ('1.5s', 1500),
      ('2m', 120000),
    ]) {
      test(input, () {
        expect(reader().duration(loadYamlNode(input))!.milliseconds, ms);
      });
    }

    test('a number without a unit is an error', () {
      final r = reader();
      expect(r.duration(loadYamlNode('10')), isNull);
      expect(r.diags.hasErrors, isTrue);
    });

    test('emits the largest whole unit', () {
      expect(DurationValue(120000).toDart(ctx), 'Duration(minutes: 2)');
      expect(DurationValue(3000).toDart(ctx), 'Duration(seconds: 3)');
      expect(DurationValue(1500).toDart(ctx), 'Duration(milliseconds: 1500)');
    });
  });

  group('suggest', () {
    test('finds close names', () {
      expect(suggest('login_sumbit', ['login_submit', 'logout']), [
        'login_submit',
      ]);
      expect(suggest('taps', ['tap', 'see', 'step']), ['tap']);
    });

    test('ignores distant names', () {
      expect(suggest('checkout', ['login_submit']), isEmpty);
    });
  });

  test('displayWidth counts Japanese as two columns', () {
    expect(displayWidth('abc'), 3);
    expect(displayWidth('ログイン'), 8);
    expect(displayWidth('a：b'), 4);
  });

  test('testPathFor keeps sub-directories', () {
    final config = ScenarioPatrolConfig(root: '/tmp');
    expect(
      testPathFor(config, 'e2e/scenarios/shop/cart.yaml'),
      'patrol_test/generated/shop/cart_test.dart',
    );
    expect(
      testPathFor(config, 'e2e/scenarios/a.yml'),
      'patrol_test/generated/a_test.dart',
    );
  });

  test('testPathFor normalizes `.` directories', () {
    final config = ScenarioPatrolConfig(
      root: '/tmp',
      scenarios: '.',
      output: '.',
    );
    expect(testPathFor(config, 'login.yaml'), 'login_test.dart');
    expect(testPathFor(config, 'e2e/a.yml'), 'e2e/a_test.dart');
  });

  test('isPassableType', () {
    for (final t in [
      'String',
      'int',
      'double',
      'bool',
      'Duration',
      'List<int>',
    ]) {
      expect(isPassableType(t), isTrue, reason: t);
    }
    for (final t in ['Object', 'Map<String, int>', 'List<Object>', 'num']) {
      expect(isPassableType(t), isFalse, reason: t);
    }
  });

  group('generate safeguards', () {
    late Directory dir;
    final out = IOSink(_Discard());

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('scenario_patrol_');
      File(p.join(dir.path, 'pubspec.yaml')).writeAsStringSync('name: shop\n');
      await runCli(['init'], root: dir.path, out: out, err: out);
      // A launch function that compiles is not needed: only discovery runs.
    });
    tearDown(() => dir.deleteSync(recursive: true));

    File file(String path) => File(p.join(dir.path, path));

    test('never overwrites a file it did not generate', () async {
      final handWritten = file('patrol_test/generated/sample_test.dart')
        ..createSync(recursive: true)
        ..writeAsStringSync('// my own test\n');
      final code = await runCli(
        ['generate'],
        root: dir.path,
        out: out,
        err: out,
      );
      expect(code, 1);
      expect(handWritten.readAsStringSync(), '// my own test\n');
      expect(file('lib/test_ids.g.dart').existsSync(), isFalse);
    });

    test('a missing scenario directory is an error', () {
      file(
        'scenario_patrol.yaml',
      ).writeAsStringSync('paths:\n  scenarios: e2e/scenario\n');
      final result = runPipeline(dir.path);
      expect(result.ok, isFalse);
    });

    test('an empty scenario directory deletes no generated test', () async {
      expect(await runCli(['generate'], root: dir.path, out: out, err: out), 0);
      final generated = file('patrol_test/generated/sample_test.dart');
      expect(generated.existsSync(), isTrue);

      file('e2e/scenarios/sample.yaml').deleteSync();
      expect(await runCli(['generate'], root: dir.path, out: out, err: out), 0);
      expect(generated.existsSync(), isTrue);
      expect(
        runPipeline(dir.path).diags.all.map((d) => d.message),
        contains(const JaMessages().leftoverTests(1, 'patrol_test/generated')),
      );
    });

    test(
      'check fails when the last scenario is gone but its test is committed',
      () async {
        file(
          'scenario_patrol.yaml',
        ).writeAsStringSync('commit:\n  tests: true\n');
        expect(
          await runCli(['generate'], root: dir.path, out: out, err: out),
          0,
        );
        expect(
          await runCli(
            ['generate', '--check'],
            root: dir.path,
            out: out,
            err: out,
          ),
          0,
        );

        file('e2e/scenarios/sample.yaml').deleteSync();
        expect(
          await runCli(
            ['generate', '--check'],
            root: dir.path,
            out: out,
            err: out,
          ),
          1,
        );
        // generate itself still deletes nothing.
        expect(
          await runCli(['generate'], root: dir.path, out: out, err: out),
          0,
        );
        expect(
          file('patrol_test/generated/sample_test.dart').existsSync(),
          isTrue,
        );
      },
    );

    test('identifier constants named like a test are never stale', () async {
      file('scenario_patrol.yaml').writeAsStringSync(
        'paths:\n  ids_dart: patrol_test/generated/ids_test.dart\n'
        'commit:\n  tests: true\n',
      );
      expect(await runCli(['generate'], root: dir.path, out: out, err: out), 0);
      expect(await runCli(['generate'], root: dir.path, out: out, err: out), 0);
      expect(file('patrol_test/generated/ids_test.dart').existsSync(), isTrue);
      expect(
        await runCli(
          ['generate', '--check'],
          root: dir.path,
          out: out,
          err: out,
        ),
        0,
      );
    });

    test('output `.` collides with ids_dart and is not stale', () async {
      file('scenario_patrol.yaml').writeAsStringSync(
        'paths:\n  output: .\n  ids_dart: sample_test.dart\n',
      );
      final collided = runPipeline(dir.path);
      expect(collided.ok, isFalse);
      expect(
        collided.diags.all.map((d) => d.message),
        contains(
          const JaMessages().idsDartCollides(
            'sample_test.dart',
            'e2e/scenarios/sample.yaml',
          ),
        ),
      );

      file('scenario_patrol.yaml').writeAsStringSync('paths:\n  output: .\n');
      expect(await runCli(['generate'], root: dir.path, out: out, err: out), 0);
      expect(await runCli(['generate'], root: dir.path, out: out, err: out), 0);
      expect(file('sample_test.dart').existsSync(), isTrue);
    });

    test('a removed scenario deletes its generated test', () async {
      file('e2e/scenarios/other.yaml').writeAsStringSync(
        'feature: Other\nscenarios:\n  - name: starts\n    steps:\n      - launch\n',
      );
      expect(await runCli(['generate'], root: dir.path, out: out, err: out), 0);
      final other = file('patrol_test/generated/other_test.dart');
      expect(other.existsSync(), isTrue);

      file('e2e/scenarios/other.yaml').deleteSync();
      expect(await runCli(['generate'], root: dir.path, out: out, err: out), 0);
      expect(other.existsSync(), isFalse);
      expect(
        file('patrol_test/generated/sample_test.dart').existsSync(),
        isTrue,
      );
    });
  });

  group('screenshot on web', () {
    late Directory dir;
    final out = IOSink(_Discard());

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('scenario_patrol_');
      File(p.join(dir.path, 'pubspec.yaml')).writeAsStringSync('name: shop\n');
      await runCli(['init'], root: dir.path, out: out, err: out);
      File(
        p.join(dir.path, 'e2e', 'scenarios', 'sample.yaml'),
      ).writeAsStringSync('''
feature: Shot
platforms: [web]
scenarios:
  - name: shot
    steps:
      - launch
      - screenshot: home
''');
    });
    tearDown(() => dir.deleteSync(recursive: true));

    /// Resolves a stand-in patrol package of [version] for the project.
    void usePatrol(String version) {
      Directory(
        p.join(dir.path, 'patrol_pkg', 'lib'),
      ).createSync(recursive: true);
      File(
        p.join(dir.path, 'patrol_pkg', 'pubspec.yaml'),
      ).writeAsStringSync('name: patrol\nversion: $version\n');
      File(p.join(dir.path, '.dart_tool', 'package_config.json'))
        ..createSync(recursive: true)
        ..writeAsStringSync(
          jsonEncode({
            'configVersion': 2,
            'packages': [
              {'name': 'patrol', 'rootUri': '../patrol_pkg'},
            ],
          }),
        );
    }

    List<String> warnings() => [
      for (final d in runPipeline(dir.path).diags.all)
        if (d.severity == Severity.warning) d.message,
    ];

    test('warns with patrol 4.11', () {
      usePatrol('4.11.0');
      expect(
        warnings(),
        contains(const JaMessages().screenshotWebNeedsPatrol412('4.11.0')),
      );
    });

    test('does not warn with patrol 4.12', () {
      usePatrol('4.12.0');
      expect(
        warnings(),
        isNot(
          contains(const JaMessages().screenshotWebNeedsPatrol412('4.12.0')),
        ),
      );
    });
  });

  group('init', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('scenario_patrol_'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('creates a project that generates, and never overwrites', () async {
      File(p.join(dir.path, 'pubspec.yaml')).writeAsStringSync('name: shop\n');
      final out = IOSink(_Discard());
      expect(await runCli(['init'], root: dir.path, out: out, err: out), 0);

      final launch = File(p.join(dir.path, 'patrol_test/launch.dart'));
      expect(launch.readAsStringSync(), contains('package:shop/main.dart'));
      expect(
        File(p.join(dir.path, '.gitignore')).readAsStringSync(),
        contains('/patrol_test/generated/'),
      );

      final result = runPipeline(dir.path);
      expect(
        result.ok,
        isTrue,
        reason: '${result.diags.all.map((d) => d.message)}',
      );
      expect(result.tests.keys, ['patrol_test/generated/sample_test.dart']);

      launch.writeAsStringSync('// edited');
      await runCli(['init'], root: dir.path, out: out, err: out);
      expect(launch.readAsStringSync(), '// edited');
      final gitignore = File(p.join(dir.path, '.gitignore')).readAsStringSync();
      expect('/patrol_test/generated/'.allMatches(gitignore).length, 1);
      expect('/.scenario_patrol/'.allMatches(gitignore).length, 1);
    });

    test(
      'sets up VS Code completion, and generate writes the schema',
      () async {
        final out = IOSink(_Discard());
        await runCli(['init'], root: dir.path, out: out, err: out);

        final settings = jsonDecode(
          File(p.join(dir.path, '.vscode/settings.json')).readAsStringSync(),
        );
        expect(settings, {
          'yaml.schemas': {
            '.scenario_patrol/schema.json': [
              'e2e/scenarios/**/*.yaml',
              'e2e/scenarios/**/*.yml',
              'e2e/flows/**/*.yaml',
              'e2e/flows/**/*.yml',
            ],
          },
        });
        expect(
          File(p.join(dir.path, '.vscode/extensions.json')).readAsStringSync(),
          contains('redhat.vscode-yaml'),
        );

        final schema = File(p.join(dir.path, '.scenario_patrol/schema.json'));
        expect(schema.existsSync(), isFalse);
        expect(
          await runCli(['generate'], root: dir.path, out: out, err: out),
          0,
        );
        expect(jsonDecode(schema.readAsStringSync()), contains('definitions'));
      },
    );

    test('init --locale en sets up an English project', () async {
      final out = IOSink(_Discard());
      expect(
        await generator.runCli(
          ['init', '--locale', 'en'],
          root: dir.path,
          out: out,
          err: out,
        ),
        0,
      );
      expect(
        File(p.join(dir.path, 'scenario_patrol.yaml')).readAsStringSync(),
        contains('locale: en'),
      );
      final result = generator.runPipeline(dir.path);
      expect(
        result.ok,
        isTrue,
        reason: '${result.diags.all.map((d) => d.message)}',
      );
      expect(result.messages, isA<EnMessages>());
      expect(result.schema, contains('Tap an element'));
      expect(result.schema, isNot(contains('タップ')));

      // Problems in the config file itself are in English as well.
      File(
        p.join(dir.path, 'scenario_patrol.yaml'),
      ).writeAsStringSync('messages:\n  locale: en\npath: {}\n');
      final broken = generator.runPipeline(dir.path);
      expect(
        broken.diags.all.first.message,
        contains('has no key named "path"'),
      );
    });

    test('app.locale must be a language tag', () async {
      final out = IOSink(_Discard());
      await generator.runCli(['init'], root: dir.path, out: out);
      final config = File(p.join(dir.path, 'scenario_patrol.yaml'));
      for (final (tag, ok) in [
        ('ja', true),
        ('en-US', true),
        ('en_US', true),
        ('zh-Hant-TW', true),
        ('es-419', true),
        ('Japanese', false),
        ('en-', false),
        ('ja JP', false),
      ]) {
        config.writeAsStringSync(
          'messages:\n  locale: en\napp:\n  locale: "$tag"\n',
        );
        final diags = generator
            .runPipeline(dir.path)
            .diags
            .all
            .where((d) => d.message.contains('app.locale'));
        expect(diags, ok ? isEmpty : hasLength(1), reason: tag);
      }
    });

    test('app.locale is written in the usual case of each part', () async {
      final config = File(p.join(dir.path, 'scenario_patrol.yaml'));
      for (final (tag, canonical) in [
        ('ja', 'ja'),
        ('EN', 'en'),
        ('en_us', 'en-US'),
        ('EN-US', 'en-US'),
        ('zh_hant_tw', 'zh-Hant-TW'),
        ('ZH-HANT', 'zh-Hant'),
        ('es-419', 'es-419'),
      ]) {
        config.writeAsStringSync(
          'messages:\n  locale: en\napp:\n  locale: "$tag"\n',
        );
        final diags = Diagnostics();
        final loaded = ScenarioPatrolConfig.load(dir.path, diags);
        expect(diags.all, isEmpty, reason: tag);
        expect(loaded.locale, canonical, reason: tag);
      }
    });

    test('messages are in English unless messages.locale says ja', () async {
      final out = IOSink(_Discard());
      expect(await generator.runCli(['init'], root: dir.path, out: out), 0);
      final config = File(p.join(dir.path, 'scenario_patrol.yaml'));
      expect(config.readAsStringSync(), contains('locale: en'));

      config.writeAsStringSync('path: {}\n');
      expect(
        generator.runPipeline(dir.path).diags.all.first.message,
        contains('has no key named "path"'),
      );
      config.writeAsStringSync('messages:\n  locale: ja\npath: {}\n');
      expect(
        generator.runPipeline(dir.path).diags.all.first.message,
        contains('"path" というキーはありません'),
      );
    });

    test('associates the scenario directory of an existing config', () async {
      File(
        p.join(dir.path, 'scenario_patrol.yaml'),
      ).writeAsStringSync('paths:\n  scenarios: qa/scenarios\n');
      final out = IOSink(_Discard());
      await runCli(['init'], root: dir.path, out: out, err: out);
      final settings = File(
        p.join(dir.path, '.vscode/settings.json'),
      ).readAsStringSync();
      expect(settings, contains('qa/scenarios/**/*.yaml'));
      expect(settings, isNot(contains('e2e/scenarios')));
    });

    test('leaves existing VS Code settings alone', () async {
      final settings = File(p.join(dir.path, '.vscode/settings.json'))
        ..createSync(recursive: true)
        ..writeAsStringSync('{\n  // mine\n}\n');
      final out = IOSink(_Discard());
      await runCli(['init'], root: dir.path, out: out, err: out);
      expect(settings.readAsStringSync(), '{\n  // mine\n}\n');
    });
  });

  group('device settings after native steps (#14)', () {
    late Directory dir;
    final out = IOSink(_Discard());
    const ja = JaMessages();

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('scenario_patrol_');
      File(p.join(dir.path, 'pubspec.yaml')).writeAsStringSync('name: shop\n');
      await runCli(['init'], root: dir.path, out: out, err: out);
      // A stand-in patrol package with a setting it can turn on and off.
      File(
          p.join(
            dir.path,
            'patrol_pkg',
            'lib',
            'src',
            'platform',
            'mobile.dart',
          ),
        )
        ..createSync(recursive: true)
        ..writeAsStringSync('''
class MobileAutomator {
  Future<void> enableWifi() async {}
  Future<void> disableWifi() async {}
  Future<void> setMockLocation(double latitude, double longitude) async {}
}
''');
      File(
        p.join(dir.path, 'patrol_pkg', 'pubspec.yaml'),
      ).writeAsStringSync('name: patrol\nversion: 4.12.0\n');
      File(p.join(dir.path, '.dart_tool', 'package_config.json'))
        ..createSync(recursive: true)
        ..writeAsStringSync(
          jsonEncode({
            'configVersion': 2,
            'packages': [
              {'name': 'patrol', 'rootUri': '../patrol_pkg'},
            ],
          }),
        );
    });
    tearDown(() => dir.deleteSync(recursive: true));

    List<String> warnings(String yaml) {
      File(
        p.join(dir.path, 'e2e', 'scenarios', 'sample.yaml'),
      ).writeAsStringSync(yaml);
      final result = runPipeline(dir.path);
      expect(
        result.ok,
        isTrue,
        reason: '${result.diags.all.map((d) => d.message)}',
      );
      return [
        for (final d in result.diags.all)
          if (d.severity == Severity.warning) d.message,
      ];
    }

    test('warns once when teardown does not set the setting again', () {
      final found = warnings('''
feature: Offline
platforms: [android]
scenarios:
  - name: one
    steps:
      - platform: disableWifi
  - name: two
    steps:
      - platform: disableWifi
''');
      expect(found, [ja.deviceSettingNotRestored('disableWifi', 'Wifi')]);
    });

    test('does not warn when teardown sets it', () {
      final found = warnings('''
feature: Offline
platforms: [android]
background:
  - platform: disableWifi
teardown:
  - platform: enableWifi
scenarios:
  - name: one
    steps:
      - launch
''');
      expect(found, isEmpty);
    });

    test('does not warn for a method without a counterpart', () {
      final found = warnings('''
feature: Map
platforms: [android]
scenarios:
  - name: one
    steps:
      - platform: { setMockLocation: { latitude: 35.68, longitude: 139 } }
''');
      expect(found, isEmpty);
    });
  });

  group('platform: on web and macOS (#59)', () {
    late Directory dir;
    final out = IOSink(_Discard());
    const ja = JaMessages();

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('scenario_patrol_');
      File(p.join(dir.path, 'pubspec.yaml')).writeAsStringSync('name: shop\n');
      await runCli(['init'], root: dir.path, out: out, err: out);
      // A stand-in patrol package shaped like patrol 4.12.
      void write(String name, String content) =>
          File(p.join(dir.path, 'patrol_pkg', 'lib', 'src', 'platform', name))
            ..createSync(recursive: true)
            ..writeAsStringSync(content);
      write('mobile.dart', '''
class MobileAutomator {
  Future<void> enableDarkMode({String? appId}) async {}
  Future<void> tap(CompoundSelector selector, {Duration? timeout}) async {}
  Future<void> openNotifications() async {}
}
''');
      write('android.dart', '''
abstract interface class AndroidAutomator {
  Future<void> pressBack();
}
''');
      write('web/web_automator.dart', '''
abstract interface class WebAutomator {
  Future<void> initialize();
  Future<void> configure();
  Future<void> enableDarkMode();
  /// Taps on the web element specified by [selector].
  Future<void> tap(WebSelector selector, {WebSelector? iframeSelector});
  Future<void> enterText(
    WebSelector selector, {
    required String text,
    WebSelector? iframeSelector,
  });
  Future<void> grantPermissions({required List<String> permissions});
  Future<void> pressKey({required String key});
  Future<void> pressKeyCombo({required List<String> keys});
  Future<String> openNewPage({required String url});
  Future<void> closePage({required String pageId});
  Future<void> switchToPage({required String pageId});
  Future<void> switchToInitialPage();
  Future<void> resizeWindow({required Size size});
}
''');
      write('web/web_automator_native.dart', '''
class WebAutomator implements web_automator.WebAutomator {
  Future<void> nativeOnly() async {}
}
''');
      write('web/web_selector.dart', '''
class WebSelector {
  final String? role;
  final String? label;
  final String? text;
  final String? testId;
}
''');
      write('macos/macos_automator.dart', '''
abstract interface class MacOSAutomator {
  Future<void> configure();
  Future<void> markPatrolAppServiceReady();
  Future<void> tap(IOSSelector selector, {String? appId, Duration? timeout});
  Future<bool> isAlertVisible({Duration? timeout});
  Future<void> tapAlertButton(String label, {String? appId, Duration? timeout});
  Future<void> tapMenu(List<String> path, {Duration? timeout});
  Future<void> pressKey({required String key});
}
''');
      write('contracts.dart', '''
class IOSSelector {
  final String? text;
  final String? identifier;
  final int? instance;
}
''');
      File(
        p.join(dir.path, 'patrol_pkg', 'pubspec.yaml'),
      ).writeAsStringSync('name: patrol\nversion: 4.12.0\n');
      File(p.join(dir.path, '.dart_tool', 'package_config.json'))
        ..createSync(recursive: true)
        ..writeAsStringSync(
          jsonEncode({
            'configVersion': 2,
            'packages': [
              {'name': 'patrol', 'rootUri': '../patrol_pkg'},
            ],
          }),
        );
    });
    tearDown(() => dir.deleteSync(recursive: true));

    GenerationResult run(String steps, {required String platforms}) {
      File(
        p.join(dir.path, 'e2e', 'scenarios', 'sample.yaml'),
      ).writeAsStringSync('''
feature: Browser
platforms: $platforms
scenarios:
  - name: one
    steps:
      - launch
$steps
''');
      return runPipeline(dir.path);
    }

    String code(String steps, {required String platforms}) {
      final result = run(steps, platforms: platforms);
      expect(
        result.ok,
        isTrue,
        reason: '${result.diags.all.map((d) => d.message)}',
      );
      return result.tests.values.single;
    }

    List<String> errors(String steps, {required String platforms}) => [
      for (final d in run(steps, platforms: platforms).diags.all)
        if (d.severity == Severity.error) d.message,
    ];

    test('a scenario for web calls \$.platform.web', () {
      final dart = code('''
      - platform: { tap: Sign in }
      - platform: { tap: { role: button, label: Close } }
      - platform:
          enterText: { selector: { testId: email }, text: "\${env.USER}" }
      - platform: { grantPermissions: { permissions: [clipboard-read] } }
      - platform: { pressKeyCombo: { keys: [Control, a] } }
      - platform: switchToInitialPage
      - platform: enableDarkMode
''', platforms: '[web]');
      expect(
        dart,
        allOf([
          contains("await \$.platform.web.tap(WebSelector(text: 'Sign in'));"),
          contains(
            "await \$.platform.web.tap(WebSelector(role: 'button', "
            "label: 'Close'));",
          ),
          contains('await \$.platform.web.enterText(\n'),
          contains("WebSelector(testId: 'email'),"),
          contains(
            "await \$.platform.web.grantPermissions(permissions: ['clipboard-read']);",
          ),
          contains(
            "await \$.platform.web.pressKeyCombo(keys: ['Control', 'a']);",
          ),
          contains('await \$.platform.web.switchToInitialPage();'),
          // `$.platform.mobile` has it too; a scenario for web calls web.
          contains('await \$.platform.web.enableDarkMode();'),
        ]),
      );
    });

    test('a scenario for macOS calls \$.platform.macos', () {
      final dart = code('''
      - platform: { tapMenu: [File, Export] }
      - platform: { tap: { text: OK } }
      - platform: { tapAlertButton: { label: Cancel, timeout: 5s } }
''', platforms: '[macos]');
      expect(
        dart,
        allOf(
          contains("await \$.platform.macos.tapMenu(['File', 'Export']);"),
          contains("await \$.platform.macos.tap(IOSSelector(text: 'OK'));"),
          contains(
            "await \$.platform.macos.tapAlertButton(\n"
            "        'Cancel',\n"
            '        timeout: Duration(seconds: 5),',
          ),
        ),
      );
    });

    test('onPlatform picks the automator of each key', () {
      final dart = code('''
      - onPlatform:
          android: [platform: enableDarkMode]
          web: [platform: enableDarkMode]
''', platforms: '[android, web]');
      expect(
        dart,
        allOf(
          contains('await \$.platform.mobile.enableDarkMode();'),
          contains('await \$.platform.web.enableDarkMode();'),
        ),
      );
    });

    test('a method of one platform needs platforms to be that one', () {
      expect(
        errors('      - platform: { tapMenu: [File] }', platforms: '[web]'),
        [ja.platformOnlyStep('platform: tapMenu', 'macos')],
      );
      expect(
        errors(
          '      - platform: { grantPermissions: { permissions: [a] } }',
          platforms: '[android, ios]',
        ),
        [ja.platformOnlyStep('platform: grantPermissions', 'web')],
      );
      expect(
        errors(
          '      - platform: { pressKey: { key: Enter } }',
          platforms: '[web, macos]',
        ),
        [ja.platformMethodWebOrMacos('pressKey')],
      );
      // A method only $.platform.mobile has drives Android and iOS UI.
      expect(
        errors('      - platform: openNotifications', platforms: '[web]'),
        [ja.nativeNotOnPlatform('platform: openNotifications', 'web')],
      );
    });

    test('web selectors and lists are checked', () {
      final result = run('''
      - platform: { tap: { testid: email } }
      - platform: { tap: {} }
      - platform: { pressKeyCombo: { keys: Control } }
''', platforms: '[web]');
      final errors = [
        for (final d in result.diags.all)
          if (d.severity == Severity.error) d,
      ];
      expect(errors.map((d) => d.message), [
        ja.unknownSelectorField('testid', 'web'),
        ja.webSelectorNeedsOne('role / label / text / testId'),
        ja.expectedList('keys'),
      ]);
      expect(errors.first.suggestions, ['testId']);
    });

    test('methods YAML cannot use are not offered', () {
      for (final method in [
        // A page ID only comes from a method that returns it.
        'closePage',
        'switchToPage',
        // Returns a value, or takes one YAML cannot write.
        'openNewPage',
        'resizeWindow',
        'isAlertVisible',
        // Plumbing, and the native implementation's own methods.
        'initialize',
        'markPatrolAppServiceReady',
        'nativeOnly',
      ]) {
        expect(errors('      - platform: $method', platforms: '[web]'), [
          ja.unknownPlatformMethod(method, '4.12.0'),
        ], reason: method);
      }
    });
  });

  group('goBack (#26)', () {
    late Directory dir;
    final out = IOSink(_Discard());

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('scenario_patrol_');
      File(p.join(dir.path, 'pubspec.yaml')).writeAsStringSync('name: shop\n');
      await runCli(['init'], root: dir.path, out: out, err: out);
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('works in a scenario for iOS and Android, unlike pressBack', () {
      File(
        p.join(dir.path, 'e2e', 'scenarios', 'sample.yaml'),
      ).writeAsStringSync('''
feature: Detail
platforms: [android, ios]
scenarios:
  - name: back
    steps:
      - launch
      - tap: Padding
      - goBack
      - see: Padding
''');
      final result = runPipeline(dir.path);
      expect(result.diags.all.map((d) => d.message), isEmpty);
    });

    test('takes no value', () {
      File(
        p.join(dir.path, 'e2e', 'scenarios', 'sample.yaml'),
      ).writeAsStringSync('''
feature: Detail
scenarios:
  - name: back
    steps:
      - launch
      - goBack: 2
''');
      expect(runPipeline(dir.path).ok, isFalse);
    });
  });

  group('control-flow steps (#44)', () {
    late Directory dir;
    final out = IOSink(_Discard());
    const ja = JaMessages();

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('scenario_patrol_');
      File(p.join(dir.path, 'pubspec.yaml')).writeAsStringSync('name: shop\n');
      await runCli(['init'], root: dir.path, out: out, err: out);
      // A stand-in patrol package with a setting it can turn on and off.
      File(
          p.join(
            dir.path,
            'patrol_pkg',
            'lib',
            'src',
            'platform',
            'mobile.dart',
          ),
        )
        ..createSync(recursive: true)
        ..writeAsStringSync('''
class MobileAutomator {
  Future<void> enableWifi() async {}
  Future<void> disableWifi() async {}
}
''');
      File(
        p.join(dir.path, 'patrol_pkg', 'pubspec.yaml'),
      ).writeAsStringSync('name: patrol\nversion: 4.12.0\n');
      File(p.join(dir.path, '.dart_tool', 'package_config.json'))
        ..createSync(recursive: true)
        ..writeAsStringSync(
          jsonEncode({
            'configVersion': 2,
            'packages': [
              {'name': 'patrol', 'rootUri': '../patrol_pkg'},
            ],
          }),
        );
    });
    tearDown(() => dir.deleteSync(recursive: true));

    GenerationResult run(String steps, {String head = ''}) {
      File(
        p.join(dir.path, 'e2e', 'scenarios', 'sample.yaml'),
      ).writeAsStringSync('''
feature: Flow
$head
scenarios:
  - name: one
    steps:
$steps
''');
      return runPipeline(dir.path);
    }

    String code(String steps, {String head = ''}) {
      final result = run(steps, head: head);
      expect(
        result.ok,
        isTrue,
        reason: '${result.diags.all.map((d) => d.message)}',
      );
      return result.tests.values.single;
    }

    List<String> messages(
      String steps, {
      String head = '',
      Severity severity = Severity.error,
    }) => [
      for (final d in run(steps, head: head).diags.all)
        if (d.severity == severity) d.message,
    ];

    test('repeat is a for loop that keeps the nested comments', () {
      final dart = code('''
      - repeat:
          times: 3
          steps:
            - tap: Next
            - see: "Hi \${env.USER}"
''');
      expect(
        dart,
        contains(
          '      // sample.yaml:6  repeat: { times: 3, steps: [{ tap: Next }, '
          '{ see: "Hi \${env.USER}" }] }\n'
          '      for (var repeatIndex = 0; repeatIndex < 3; repeatIndex++) {\n'
          '        // sample.yaml:9  tap: Next\n'
          "        await \$(shownText('Next')).tap();\n"
          '        // sample.yaml:10  see: "Hi \${env.USER}"\n'
          '        await hideSecrets(() async {\n',
        ),
      );
      // The nested step's --dart-define value is declared and required.
      expect(
        dart,
        contains("const _env_USER = String.fromEnvironment('USER');"),
      );
      expect(dart, contains("requireEnv({'USER': _env_USER});"));
    });

    test('nested repeats', () {
      final dart = code('''
      - repeat:
          times: 2
          steps:
            - repeat: { times: 2, steps: [tap: Next] }
''');
      expect(RegExp('for \\(var repeatIndex').allMatches(dart).length, 2);
    });

    test('repeat needs times of 1 or more and at least one step', () {
      expect(
        messages('''
      - repeat: { times: 0, steps: [tap: Next] }
      - repeat: { times: 2, steps: [] }
      - repeat: { steps: [tap: Next] }
'''),
        [
          ja.expectedPositiveInt('times'),
          ja.emptyNestedSteps('steps'),
          ja.missingKey('times', '"repeat"'),
        ],
      );
    });

    test('nested steps are validated like any other step', () {
      final result = run('''
      - optional:
          - tapp: Next
''');
      expect(result.ok, isFalse);
      final d = result.diags.all.single;
      expect(d.message, ja.unknownStep('tapp'));
      expect(d.span!.start.line + 1, 7);
    });

    test('reports every mistake after a key error', () {
      expect(
        messages('''
      - repeat: { times: 0, steps: [tapp: Next], typo: true }
      - ifVisible: { target: { id: missing_id }, then: [tapp: Next], typo: true }
      - onPlatform: { andriod: [pressBack], ios: [] }
'''),
        [
          ja.unknownKey('typo', '"repeat"'),
          ja.expectedPositiveInt('times'),
          ja.unknownStep('tapp'),
          ja.unknownKey('typo', '"ifVisible"'),
          contains('missing_id'),
          ja.unknownStep('tapp'),
          ja.unknownKey('andriod', '"onPlatform"'),
          ja.emptyNestedSteps('ios'),
        ],
      );
    });

    test('example values reach the nested steps of each row (#42)', () {
      File(
        p.join(dir.path, 'e2e', 'scenarios', 'sample.yaml'),
      ).writeAsStringSync(r'''
feature: Flow
scenarios:
  - name: "opens ${example.item}"
    examples:
      - { item: Apple, banner: Sale }
      - { item: Pear, banner: New }
    steps:
      - repeat: { times: 2, steps: [tap: "${example.item}"] }
      - ifVisible:
          target: "${example.banner}"
          then: [tap: "${example.banner}"]
          else: [log: "no ${example.banner}"]
      - optional: [see: "${example.item}"]
      - onPlatform: { ios: [log: "${example.item} on iOS"] }
''');
      final result = runPipeline(dir.path);
      expect(
        result.ok,
        isTrue,
        reason: '${result.diags.all.map((d) => d.message)}',
      );
      final dart = result.tests.values.single;
      for (final (item, banner) in [('Apple', 'Sale'), ('Pear', 'New')]) {
        expect(dart, contains("patrolTest('opens $item'"));
        expect(dart, contains("await \$(shownText('$item')).tap();"));
        expect(dart, contains("if (\$(shownText('$banner')).visible) {"));
        expect(dart, contains("\$.log('no $banner');"));
        expect(dart, contains("await expectVisible(\$(shownText('$item')));"));
        expect(dart, contains("\$.log('$item on iOS');"));
      }
    });

    test('a nested step naming a missing example column is an error', () {
      File(
        p.join(dir.path, 'e2e', 'scenarios', 'sample.yaml'),
      ).writeAsStringSync(r'''
feature: Flow
scenarios:
  - name: "opens ${example.item}"
    examples:
      - { item: Apple }
      - { item: Pear }
    steps:
      - optional: [tap: "${example.itme}"]
''');
      final result = runPipeline(dir.path);
      // Each row lacks the column, so each row is reported, as for a step
      // that is not nested.
      expect(
        [for (final d in result.diags.all) (d.span!.start.line + 1, d.message)],
        [
          (8, ja.exampleColumnMissing('itme', 1, 5)),
          (8, ja.exampleColumnMissing('itme', 2, 6)),
        ],
      );
    });

    test('ifVisible checks now and runs then or else', () {
      final dart = code('''
      - ifVisible:
          target: Skip
          then:
            - tap: Skip
          else:
            - log: no tutorial
      - ifVisible: { target: Banner, then: [tap: Close] }
''');
      expect(
        dart,
        contains(
          "      if (\$(shownText('Skip')).visible) {\n"
          '        // sample.yaml:9  tap: Skip\n'
          "        await \$(shownText('Skip')).tap();\n"
          '      } else {\n'
          '        // sample.yaml:11  log: no tutorial\n'
          "        \$.log('no tutorial');\n"
          '      }\n',
        ),
      );
      expect(dart, isNot(contains('waitUntilVisible')));
      expect(
        dart,
        contains(
          "      if (\$(shownText('Banner')).visible) {\n"
          '        // sample.yaml:12  tap: Close\n'
          "        await \$(shownText('Close')).tap();\n"
          '      }\n',
        ),
      );
    });

    test('ifVisible needs target and then', () {
      expect(
        messages('''
      - ifVisible: { then: [tap: Skip] }
      - ifVisible: { target: Skip }
      - ifVisible: { target: Skip, then: [tap: Skip], otherwise: [] }
'''),
        [
          ja.missingKey('target', '"ifVisible"'),
          ja.missingKey('then', '"ifVisible"'),
          ja.unknownKey('otherwise', '"ifVisible"'),
        ],
      );
    });

    test('optional logs which nested step failed and goes on', () {
      final dart = code('''
      - optional:
          - tap: Close
          - repeat: { times: 2, steps: [tap: Next] }
      - see: Home
''');
      expect(
        dart,
        contains(
          "      await runOptional(\$.log, 'sample.yaml:6', (optionalAt) async {\n"
          '        // sample.yaml:7  tap: Close\n'
          "        optionalAt('sample.yaml:7');\n"
          "        await \$(shownText('Close')).tap();\n"
          '        // sample.yaml:8  repeat: { times: 2, steps: [{ tap: Next }] }\n'
          "        optionalAt('sample.yaml:8');\n"
          '        for (var repeatIndex = 0; repeatIndex < 2; repeatIndex++) {\n'
          '          // sample.yaml:8  tap: Next\n'
          "          optionalAt('sample.yaml:8');\n"
          "          await \$(shownText('Next')).tap();\n"
          '        }\n'
          '      });\n'
          '      // sample.yaml:9  see: Home\n'
          "      await expectVisible(\$(shownText('Home')));\n",
        ),
      );
    });

    test('a nested optional marks its own steps', () {
      final dart = code('''
      - optional:
          - optional:
              - tap: Close
          - tap: Next
''');
      expect(
        dart,
        contains(
          "        optionalAt('sample.yaml:7');\n"
          "        await runOptional(\$.log, 'sample.yaml:7', (optionalAt) async {\n"
          '          // sample.yaml:8  tap: Close\n'
          "          optionalAt('sample.yaml:8');\n"
          "          await \$(shownText('Close')).tap();\n"
          '        });\n'
          '        // sample.yaml:9  tap: Next\n'
          "        optionalAt('sample.yaml:9');\n",
        ),
      );
    });

    test('onPlatform calls the runtime helper with one branch each', () {
      final dart = code('''
      - onPlatform:
          android:
            - pressBack
          ios:
            - goBack
''');
      expect(
        dart,
        contains(
          '      await onPlatform(\n'
          '        android: () async {\n'
          '          // sample.yaml:8  pressBack\n'
          '          await \$.platform.android.pressBack();\n'
          '        },\n'
          '        ios: () async {\n'
          '          // sample.yaml:10  goBack\n'
          '          await goBack(\$);\n'
          '        },\n'
          '      );\n',
        ),
      );
    });

    test('steps under a platform key are checked for that platform', () {
      expect(
        messages('''
      - onPlatform:
          ios: [pressBack]
          web: [nativeTap: Allow]
          android: [platform: enableWifi, nativeTap: Allow]
'''),
        [
          ja.platformOnlyStep('pressBack', 'android'),
          ja.nativeNotOnPlatform('nativeTap', 'web'),
        ],
      );
    });

    test('a platform the scenario excludes is a warning', () {
      expect(
        messages(
          '''
      - onPlatform:
          android: [pressBack]
          web: [tap: Allow]
''',
          head: 'platforms: [web]',
          severity: Severity.warning,
        ),
        [ja.onPlatformExcluded('android')],
      );
    });

    test('onPlatform needs a platform key', () {
      expect(
        messages('''
      - onPlatform: {}
      - onPlatform: { androd: [goBack] }
'''),
        [ja.onPlatformEmpty, ja.unknownKey('androd', '"onPlatform"')],
      );
    });

    test('a device setting changed in a nested step is checked', () {
      expect(
        messages('''
      - onPlatform:
          android: [platform: disableWifi]
''', severity: Severity.warning),
        [ja.deviceSettingNotRestored('disableWifi', 'Wifi')],
      );
      expect(
        messages(
          '''
      - onPlatform:
          android: [platform: disableWifi]
''',
          head: 'teardown:\n  - optional: [platform: enableWifi]',
          severity: Severity.warning,
        ),
        isEmpty,
      );
    });

    test('control-flow steps are no longer planned', () {
      for (final name in ['repeat', 'ifVisible', 'onPlatform', 'optional']) {
        expect(messages('      - $name'), [
          ja.stepNeedsValue(name, builtInSteps[name]!.example),
        ]);
      }
    });
  });

  group('test names too long for Android (#32)', () {
    late Directory dir;
    final out = IOSink(_Discard());
    const ja = JaMessages();

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('scenario_patrol_');
      File(p.join(dir.path, 'pubspec.yaml')).writeAsStringSync('''
name: widget_lab
patrol:
  app_name: Widget Lab
  android:
    package_name: jp.nimi.widget_lab
''');
      await runCli(['init'], root: dir.path, out: out, err: out);
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('names groups as patrol_cli does', () {
      expect(
        patrolGroupName(
          'patrol_test',
          'patrol_test/generated/shop/cart_test.dart',
        ),
        'generated.shop.cart_test',
      );
      expect(
        patrolGroupName(
          'patrol_test/',
          'patrol_test/generated/my-flow_test.dart',
        ),
        'generated.my_flow_test',
      );
      expect(
        patrolGroupName('patrol_test', 'patrol_test/1st_test.dart'),
        '_1st_test',
      );
    });

    const feature = '書き手の試し（検索・説明シート・プロパティ・Dismissible）';
    const crashed = 'Padding の余白を切ると既定値のコードになり、既定に戻すと元のコードに戻る';
    const ran = 'Dismissible の項目を 3 つとも消すと元に戻すが出て、押すと 3 つ戻る';

    test('matches the names that crashed and ran in #10', () {
      final names = AndroidTestNames(
        testDirectory: 'patrol_test',
        package: 'jp.nimi.widget_lab',
      );
      const path = 'patrol_test/generated/writer_trial_test.dart';
      expect(names.fileNameBytes(path, feature, crashed), 266);
      expect(names.fileNameBytes(path, feature, ran), 252);
    });

    test('reads the test directory and package from pubspec.yaml', () {
      final other = Directory.systemTemp.createTempSync('scenario_patrol_');
      addTearDown(() => other.deleteSync(recursive: true));
      File(p.join(other.path, 'pubspec.yaml')).writeAsStringSync('''
name: shop
patrol:
  test_directory: e2e_tests
  android:
    package_name: com.example.shop
''');
      final names = AndroidTestNames.forProject(other.path);
      expect(names.package, 'com.example.shop');
      expect(names.testDirectory, 'e2e_tests');
    });

    test('assumes Patrol\'s test directory without a setting', () {
      final names = AndroidTestNames.forProject(dir.path);
      expect(names.package, 'jp.nimi.widget_lab');
      expect(names.testDirectory, 'patrol_test');
    });

    List<String> warnings(String yaml) {
      File(
        p.join(dir.path, 'e2e', 'scenarios', 'writer_trial.yaml'),
      ).writeAsStringSync(yaml);
      final result = runPipeline(dir.path);
      expect(
        result.ok,
        isTrue,
        reason: '${result.diags.all.map((d) => d.message)}',
      );
      return [
        for (final d in result.diags.all)
          if (d.severity == Severity.warning) d.message,
      ];
    }

    test('warns about the name over the limit only', () {
      final found = warnings('''
feature: $feature
scenarios:
  - name: $crashed
    steps:
      - launch
  - name: $ran
    steps:
      - launch
''');
      expect(found, [ja.testNameTooLong(266, androidTestFileNameLimit)]);
    });

    test('checks the names made from examples (#42)', () {
      final found = warnings('''
feature: $feature
scenarios:
  - name: "\${example.name}"
    examples:
      - { name: $crashed }
      - { name: $ran }
    steps:
      - launch
''');
      expect(found, [ja.testNameTooLong(266, androidTestFileNameLimit)]);
    });

    test('does not warn for a scenario that never runs on Android', () {
      final found = warnings('''
feature: $feature
platforms: [ios]
scenarios:
  - name: $crashed
    steps:
      - launch
''');
      expect(found, isEmpty);
    });
  });

  group('identifiers missing from the catalog (#33)', () {
    late Directory dir;
    final out = IOSink(_Discard());
    const ja = JaMessages();

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('scenario_patrol_');
      File(p.join(dir.path, 'pubspec.yaml')).writeAsStringSync('name: shop\n');
      await runCli(['init'], root: dir.path, out: out, err: out);
      File(p.join(dir.path, 'e2e', 'test_ids.yaml')).writeAsStringSync('''
auth:
  login_submit: Login button
''');
    });
    tearDown(() => dir.deleteSync(recursive: true));

    Diagnostic error(String step) {
      File(
        p.join(dir.path, 'e2e', 'scenarios', 'sample.yaml'),
      ).writeAsStringSync('''
feature: Sample
scenarios:
  - name: one
    steps:
      - launch
      - $step
''');
      final errors = [
        for (final d in runPipeline(dir.path).diags.all)
          if (d.severity == Severity.error) d,
      ];
      expect(errors, hasLength(1));
      return errors.single;
    }

    test('says how to add a new identifier, then the text form', () {
      final d = error('tap: detail_about_button');
      expect(d.suggestions, isEmpty);
      expect(
        d.hint,
        ja.newIdentifierHint(
          'detail_about_button',
          'e2e/test_ids.yaml',
          orText: true,
        ),
      );
    });

    test('leaves out the text form for an explicit id', () {
      final d = error('tap: { id: detail_about_button }');
      expect(
        d.hint,
        ja.newIdentifierHint(
          'detail_about_button',
          'e2e/test_ids.yaml',
          orText: false,
        ),
      );
      expect(d.hint, isNot(contains('{ text:')));
    });

    test('suggests a close match for a typo', () {
      final d = error('tap: login_sumbit');
      expect(d.suggestions, ['login_submit']);
      expect(d.hint, ja.textLooksLikeIdentifier('login_sumbit'));
    });
  });

  group('validate summary', () {
    late Directory dir;
    const ja = JaMessages();

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('scenario_patrol_');
      File(p.join(dir.path, 'pubspec.yaml')).writeAsStringSync('name: shop\n');
      await runCli(
        ['init'],
        root: dir.path,
        out: IOSink(_Discard()),
        err: IOSink(_Discard()),
      );
    });
    tearDown(() => dir.deleteSync(recursive: true));

    Future<(int, String)> validate() async {
      final out = _Collect();
      final sink = IOSink(out);
      final code = await runCli(
        ['validate'],
        root: dir.path,
        out: sink,
        err: IOSink(_Discard()),
      );
      await sink.flush();
      return (code, out.text);
    }

    test('says there are no problems when there are none', () async {
      final (code, out) = await validate();
      expect(code, 0);
      expect(out.trim(), ja.validated(1));
    });

    test('does not say "no problems" when there are warnings', () async {
      // screenshot does nothing on iOS with patrol 4, so this warns.
      File(
        p.join(dir.path, 'e2e', 'scenarios', 'sample.yaml'),
      ).writeAsStringSync('''
feature: Sample
platforms: [ios]
scenarios:
  - name: one
    steps:
      - launch
      - screenshot: home
''');
      final (code, out) = await validate();
      expect(code, 0);
      expect(out.trim(), ja.validated(1, warnings: 1));
      expect(out, isNot(contains('問題はありません')));
    });
  });

  group('presets (given, #43)', () {
    late Directory dir;
    const ja = JaMessages();

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('scenario_patrol_');
      File(p.join(dir.path, 'pubspec.yaml')).writeAsStringSync('name: shop\n');
      await runCli(
        ['init'],
        root: dir.path,
        out: IOSink(_Discard()),
        err: IOSink(_Discard()),
      );
    });
    tearDown(() => dir.deleteSync(recursive: true));

    void presets(String body) =>
        File(
          p.join(dir.path, 'patrol_test', 'steps', 'presets.dart'),
        ).writeAsStringSync('''
import 'package:scenario_patrol/annotations.dart';
import 'package:scenario_patrol/runtime.dart';

$body
''');

    const signedIn = '''
@ScenarioPreset('signed_in', description: 'Signed in')
Future<void> signedIn(PresetContext ctx) async {
  ctx.wrapApp((app) => app);
}
''';
    const seeded = '''
@ScenarioPreset('seeded')
Future<void> seeded(PresetContext ctx) async {}
''';

    GenerationResult run(String yaml, {String? config}) {
      if (config != null) {
        File(
          p.join(dir.path, 'scenario_patrol.yaml'),
        ).writeAsStringSync(config);
      }
      File(
        p.join(dir.path, 'e2e', 'scenarios', 'sample.yaml'),
      ).writeAsStringSync(yaml);
      return runPipeline(dir.path);
    }

    List<String> errors(GenerationResult r) => [
      for (final d in r.diags.all)
        if (d.severity == Severity.error) d.message,
    ];

    test('applies the file\'s presets, then the scenario\'s', () {
      presets('$signedIn\n$seeded');
      final result = run('''
feature: Sample
given: signed_in
scenarios:
  - name: one
    given: [seeded]
    steps:
      - launch
''');
      expect(errors(result), isEmpty);
      final code = result.tests.values.single;
      expect(
        code.indexOf('presets.signedIn('),
        lessThan(code.indexOf('presets.seeded(')),
      );
      expect(code, contains('context.expectWrapped();'));
    });

    test('teardown can launch in a file that uses presets', () {
      presets(seeded);
      final result = run('''
feature: Sample
teardown:
  - launch
scenarios:
  - name: one
    given: [seeded]
    steps:
      - launch
''');
      expect(errors(result), isEmpty);
      final code = result.tests.values.single;
      expect(
        code,
        contains(
          'Future<void> teardown(\n'
          '      PatrolIntegrationTester \$,\n'
          '      LaunchContext Function() launchContext,\n',
        ),
      );
      expect(code, contains('await teardown(\$, launchContext);'));
    });

    test('a scenario without presets launches with a new context', () {
      presets(seeded);
      final code = run('''
feature: Sample
background:
  - launch
scenarios:
  - name: with
    given: [seeded]
    steps:
      - launch
  - name: without
    steps:
      - launch
''').tests.values.single;
      final without = code.substring(code.indexOf("'without'"));
      expect(
        without,
        contains('LaunchContext launchContext() => LaunchContext();'),
      );
      expect(without, isNot(contains('presetContext')));
    });

    test('a preset file can also hold the app widget', () {
      presets('''
$seeded
class App {
  const App();
}
''');
      final result = run(
        '''
feature: Sample
scenarios:
  - name: one
    given: [seeded]
    steps:
      - launch
''',
        config: '''
app:
  launch: widget
  import: ../steps/presets.dart
  widget: const App()
''',
      );
      expect(errors(result), isEmpty);
      final code = result.tests.values.single;
      // The same file, once with the preset's prefix, once as configured.
      expect(code, contains("import '../steps/presets.dart';"));
      expect(code, contains("import '../steps/presets.dart' as presets;"));
    });

    test('wrapApp.call and a tear-off count as using it', () {
      presets('''
@ScenarioPreset('via_call')
Future<void> viaCall(PresetContext ctx) async {
  ctx.wrapApp.call((app) => app);
}

@ScenarioPreset('via_tear_off')
Future<void> viaTearOff(PresetContext ctx) async {
  register(ctx.wrapApp);
}

@ScenarioPreset('via_cascade')
Future<void> viaCascade(PresetContext ctx) async {
  ctx..wrapApp((app) => app);
}
''');
      final result = run(
        '''
feature: Sample
scenarios:
  - name: one
    given: [via_call, via_tear_off, via_cascade]
    steps:
      - launch
''',
        config: '''
app:
  launch: main
  import: package:shop/main.dart
''',
      );
      expect(errors(result), [
        ja.presetWrapsAppWithMain('via_call'),
        ja.presetWrapsAppWithMain('via_tear_off'),
        ja.presetWrapsAppWithMain('via_cascade'),
      ]);
    });

    test('wrapApp in a string does not count as a call', () {
      presets('''
@ScenarioPreset('quiet')
Future<void> quiet(PresetContext ctx) async {
  print('wrapApp is not used');
  const wrapApp = 'a local of the same name';
  print(wrapApp);
}
''');
      final result = run(
        '''
feature: Sample
scenarios:
  - name: one
    given: [quiet]
    steps:
      - launch
''',
        config: '''
app:
  launch: main
  import: package:shop/main.dart
''',
      );
      expect(errors(result), isEmpty);
      // A call made elsewhere is still caught at run time.
      expect(
        result.tests.values.single,
        contains('launchContext().expectWrapped();'),
      );
    });

    test('reports an unknown preset with a close name', () {
      presets(signedIn);
      final result = run('''
feature: Sample
scenarios:
  - name: one
    given: [signed_on]
    steps:
      - launch
''');
      final d = result.diags.all.singleWhere(
        (d) => d.message == ja.unknownPreset('signed_on'),
      );
      expect(d.suggestions, ['signed_in']);
    });

    test('rejects a value that is not a name or a list', () {
      presets(signedIn);
      final result = run('''
feature: Sample
scenarios:
  - name: one
    given: { signed_in: true }
    steps:
      - launch
''');
      expect(errors(result), [ja.givenValue]);
    });

    test('checks the preset function', () {
      presets('''
@ScenarioPreset('bad')
Future<void> bad(PatrolIntegrationTester \$) async {}

@ScenarioPreset('BadName')
Future<void> badName(PresetContext ctx) async {}

$seeded
@ScenarioPreset('seeded')
Future<void> seededAgain(PresetContext ctx) async {}
''');
      final messages = errors(
        run('''
feature: Sample
scenarios:
  - name: one
    given: [bad]
    steps:
      - launch
'''),
      );
      expect(
        messages,
        containsAll([
          ja.presetSignature,
          ja.presetNameFormat('BadName'),
          contains('"seeded"'),
        ]),
      );
      // Already reported where it is defined.
      expect(messages, isNot(contains(ja.unknownPreset('bad'))));
    });

    test('a preset that wraps the app cannot be used with launch: main', () {
      presets('$signedIn\n$seeded');
      const config = '''
app:
  launch: main
  import: package:shop/main.dart
''';
      final wraps = run('''
feature: Sample
scenarios:
  - name: one
    given: [signed_in]
    steps:
      - launch
''', config: config);
      expect(errors(wraps), [ja.presetWrapsAppWithMain('signed_in')]);
      final plain = run('''
feature: Sample
scenarios:
  - name: one
    given: [seeded]
    steps:
      - launch
''', config: config);
      expect(errors(plain), isEmpty);
    });
  });

  group('launch arguments (app.args, #45)', () {
    late Directory dir;
    const ja = JaMessages();

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('scenario_patrol_');
      File(p.join(dir.path, 'pubspec.yaml')).writeAsStringSync('name: shop\n');
      await runCli(
        ['init'],
        root: dir.path,
        out: IOSink(_Discard()),
        err: IOSink(_Discard()),
      );
    });
    tearDown(() => dir.deleteSync(recursive: true));

    GenerationResult run(String yaml, {String? config}) {
      if (config != null) {
        File(
          p.join(dir.path, 'scenario_patrol.yaml'),
        ).writeAsStringSync(config);
      }
      File(
        p.join(dir.path, 'e2e', 'scenarios', 'sample.yaml'),
      ).writeAsStringSync(yaml);
      return runPipeline(dir.path);
    }

    List<String> errors(GenerationResult r) => [
      for (final d in r.diags.all)
        if (d.severity == Severity.error) d.message,
    ];

    test('a scenario\'s arguments win over the file\'s, key by key', () {
      final result = run('''
feature: Sample
app:
  args: { flavor: staging, retries: 3 }
scenarios:
  - name: one
    app:
      args: { retries: 0, offline: true }
    steps:
      - launch
''');
      expect(errors(result), isEmpty);
      expect(
        result.tests.values.single,
        contains("args: {'flavor': 'staging', 'retries': 0, 'offline': true}"),
      );
    });

    test('presets register on the context that carries the arguments', () {
      File(
        p.join(dir.path, 'patrol_test', 'steps', 'presets.dart'),
      ).writeAsStringSync('''
import 'package:scenario_patrol/annotations.dart';
import 'package:scenario_patrol/runtime.dart';

@ScenarioPreset('seeded')
Future<void> seeded(PresetContext ctx) async {}
''');
      final result = run('''
feature: Sample
scenarios:
  - name: one
    given: seeded
    app: { args: { flavor: staging } }
    steps:
      - launch
''');
      expect(errors(result), isEmpty);
      final code = result.tests.values.single;
      expect(code, contains("args: {'flavor': 'staging'}"));
      expect(code, contains('PresetContext(presetContext)'));
    });

    test('a file without arguments or presets is generated as before', () {
      final code = run('''
feature: Sample
app: {}
scenarios:
  - name: one
    steps:
      - launch
''').tests.values.single;
      expect(code, isNot(contains('launchContext')));
      expect(code, contains('launch.launchApp(\$, LaunchContext());'));
    });

    test('env values in arguments are required at run time', () {
      final code = run('''
feature: Sample
scenarios:
  - name: one
    app: { args: { token: "\${env.API_TOKEN}" } }
    steps:
      - launch
''').tests.values.single;
      expect(
        code,
        contains("const _env_API_TOKEN = String.fromEnvironment('API_TOKEN');"),
      );
      expect(code, contains("requireEnv({'API_TOKEN': _env_API_TOKEN});"));
      expect(code, contains("args: {'token': _env_API_TOKEN}"));
    });

    for (final (mode, extra) in [
      ('main', ''),
      ('widget', '  widget: const App()\n'),
    ]) {
      test('arguments cannot be used with app.launch: $mode', () {
        final result = run(
          '''
feature: Sample
app:
  args: { flavor: staging }
scenarios:
  - name: one
    steps:
      - launch
''',
          config:
              'app:\n  launch: $mode\n  import: package:shop/main.dart\n$extra',
        );
        expect(errors(result), [ja.appArgsNeedFunction(mode)]);
      });

      test('values are still checked with app.launch: $mode', () {
        final result = run(
          '''
feature: Sample
app:
  args: { retries: [1], token: }
scenarios:
  - name: one
    steps:
      - launch
''',
          config:
              'app:\n  launch: $mode\n  import: package:shop/main.dart\n$extra',
        );
        expect(errors(result), [
          ja.appArgsNeedFunction(mode),
          ja.appArgValue('retries'),
          ja.appArgValue('token'),
        ]);
      });
    }
  });

  group('flows (include, #41)', () {
    late Directory dir;
    const ja = JaMessages();

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('scenario_patrol_');
      File(p.join(dir.path, 'pubspec.yaml')).writeAsStringSync('name: shop\n');
      await runCli(
        ['init'],
        root: dir.path,
        out: IOSink(_Discard()),
        err: IOSink(_Discard()),
      );
      File(p.join(dir.path, 'e2e', 'test_ids.yaml')).writeAsStringSync('''
auth:
  login_email: Email
  login_password: Password
  login_submit: Log in
''');
      File(p.join(dir.path, 'e2e', 'scenarios', 'sample.yaml')).deleteSync();
    });
    tearDown(() => dir.deleteSync(recursive: true));

    void write(String path, String content) {
      final file = File(p.join(dir.path, path));
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(content);
    }

    void flow(String name, String content) =>
        write('e2e/flows/$name.yaml', content);

    GenerationResult run(Map<String, String> scenarios) {
      for (final MapEntry(:key, :value) in scenarios.entries) {
        write('e2e/scenarios/$key.yaml', value);
      }
      return runPipeline(dir.path);
    }

    List<String> errors(GenerationResult r) => [
      for (final d in r.diags.all)
        if (d.severity == Severity.error) d.message,
    ];
    List<String> warnings(GenerationResult r) => [
      for (final d in r.diags.all)
        if (d.severity == Severity.warning) d.message,
    ];

    const signIn = r'''
flow: sign_in
params: [email, password]
steps:
  - enterText: { target: login_email, text: "${email}" }
  - enterText: { target: login_password, text: "${password}" }
  - tap: "${email}"
''';

    test('generates each flow once per file and calls it', () {
      flow('sign_in', signIn);
      final result = run({
        'a': '''
feature: A
scenarios:
  - name: one
    steps:
      - include: { flow: sign_in, email: a@example.com, password: x }
  - name: two
    steps:
      - include: { flow: sign_in, email: b@example.com, password: y }
''',
        'b': '''
feature: B
scenarios:
  - name: one
    steps:
      - include: { flow: sign_in, email: c@example.com, password: z }
''',
      });
      expect(errors(result), isEmpty);
      expect(result.tests, hasLength(2));
      for (final code in result.tests.values) {
        expect('Future<void> _flow_sign_in('.allMatches(code), hasLength(1));
      }
      final a = result.tests['patrol_test/generated/a_test.dart']!;
      expect(a, contains(r"await _flow_sign_in($, 'a@example.com', 'x');"));
      expect(a, contains(r"await _flow_sign_in($, 'b@example.com', 'y');"));
      // No caller passes an env value, so the text is not treated as one.
      expect(a, contains(r'await $(shownText(_p_email)).tap();'));
    });

    test('a parameter that carries an env value is kept out of logs', () {
      flow('sign_in', signIn);
      flow('wrapper', r'''
flow: wrapper
params: [user]
steps:
  - include: { flow: sign_in, email: "${user}", password: x }
''');
      final result = run({
        'a': r'''
feature: A
scenarios:
  - name: one
    steps:
      - include: { flow: wrapper, user: "${env.EMAIL}" }
''',
      });
      expect(errors(result), isEmpty);
      final code = result.tests.values.single;
      expect(code, contains(r'$(secretText(_p_email)).tap()'));
      expect(code, contains('await hideSecrets('));
      expect(code, contains("requireEnv({'EMAIL': _env_EMAIL});"));
      expect(code, contains(r'await _flow_wrapper($, _env_EMAIL);'));
      expect(code, contains(r"await _flow_sign_in($, _p_user, 'x');"));
    });

    test('env values read inside a flow are required by its callers', () {
      flow('home', r'''
flow: home
steps:
  - see: "${env.GREETING}"
''');
      final code = run({
        'a': '''
feature: A
scenarios:
  - name: uses it
    steps:
      - include: home
  - name: does not
    steps:
      - tap: login_submit
''',
      }).tests.values.single;
      expect(
        code,
        contains("const _env_GREETING = String.fromEnvironment('GREETING');"),
      );
      expect(
        "requireEnv({'GREETING': _env_GREETING});".allMatches(code),
        hasLength(1),
      );
    });

    test('a flow in a file with presets passes the launch context on', () {
      write('patrol_test/steps/presets.dart', '''
import 'package:scenario_patrol/annotations.dart';
import 'package:scenario_patrol/runtime.dart';

@ScenarioPreset('seeded')
Future<void> seeded(PresetContext ctx) async {}
''');
      flow('start', 'flow: start\nsteps:\n  - launch\n');
      final result = run({
        'a': '''
feature: A
given: seeded
scenarios:
  - name: one
    steps:
      - include: start
''',
      });
      expect(errors(result), isEmpty);
      final code = result.tests.values.single;
      expect(
        code,
        contains(
          'Future<void> _flow_start(\n'
          '  PatrolIntegrationTester \$,\n'
          '  LaunchContext Function() launchContext,\n',
        ),
      );
      expect(code, contains(r'await _flow_start($, launchContext);'));
    });

    test('a flow in a file with launch arguments passes the context on', () {
      flow('start', 'flow: start\nsteps:\n  - launch\n');
      final result = run({
        'a': '''
feature: A
scenarios:
  - name: one
    app:
      args: { flavor: staging }
    steps:
      - include: start
''',
      });
      expect(errors(result), isEmpty);
      final code = result.tests.values.single;
      expect(code, contains('LaunchContext Function() launchContext,'));
      expect(code, contains(r'await _flow_start($, launchContext);'));
    });

    test('steps in a flow are checked against the including scenarios', () {
      flow('back', 'flow: back\nsteps:\n  - pressBack\n');
      final android = run({
        'a': '''
feature: A
platforms: [android]
scenarios:
  - name: one
    steps:
      - include: back
''',
      });
      expect(errors(android), isEmpty);
      File(p.join(dir.path, 'e2e', 'scenarios', 'a.yaml')).deleteSync();
      final both = run({
        'b': '''
feature: B
scenarios:
  - name: android
    platforms: [android]
    steps:
      - include: back
  - name: ios
    platforms: [ios]
    steps:
      - include: back
''',
      });
      expect(errors(both), [ja.platformOnlyStep('pressBack', 'android')]);
    });

    test('nested flows reach the platforms of the scenario', () {
      flow('back', 'flow: back\nsteps:\n  - pressBack\n');
      flow('outer', 'flow: outer\nsteps:\n  - include: back\n');
      final result = run({
        'a': '''
feature: A
platforms: [ios]
scenarios:
  - name: one
    steps:
      - include: outer
''',
      });
      expect(errors(result), [ja.platformOnlyStep('pressBack', 'android')]);
    });

    test('a problem in a flow is reported once for all its callers', () {
      flow('broken', 'flow: broken\nsteps:\n  - tap: login_sumbit\n');
      final result = run({
        for (final name in ['a', 'b'])
          name:
              'feature: $name\nscenarios:\n  - name: s\n    steps:\n'
              '      - include: broken\n',
      });
      expect(errors(result), [
        ja.unknownIdentifier('login_sumbit', 'e2e/test_ids.yaml'),
      ]);
      expect(result.tests, isEmpty);
    });

    test('a parameter named like a file variable wins, with a warning', () {
      flow('greet', r'''
flow: greet
params: [name]
steps:
  - see: "Hello ${name}"
''');
      final result = run({
        'a': '''
feature: A
vars:
  name: Var
scenarios:
  - name: one
    steps:
      - include: { flow: greet, name: Param }
''',
      });
      expect(errors(result), isEmpty);
      expect(warnings(result), [
        ja.flowParamShadowsVar('name', 'greet', 'e2e/flows/greet.yaml'),
      ]);
      expect(
        result.tests.values.single,
        contains(r"$(shownText('Hello ${_p_name}'))"),
      );
    });

    test('a flow reads the variables of the file that includes it', () {
      flow('greet', 'flow: greet\nsteps:\n  - see: "\${greeting}"\n');
      final result = run({
        'a': '''
feature: A
vars:
  greeting: Welcome
scenarios:
  - name: one
    steps:
      - include: greet
''',
      });
      expect(errors(result), isEmpty);
      expect(result.tests.values.single, contains(r"$(shownText('Welcome'))"));
    });

    test('a scenario for some platforms is checked even if another is not', () {
      flow('native', 'flow: native\nsteps:\n  - nativeTap: Allow\n');
      final result = run({
        'a': '''
feature: A
scenarios:
  - name: everywhere
    steps:
      - include: native
  - name: web
    platforms: [web]
    steps:
      - include: native
''',
      });
      expect(errors(result), [ja.nativeNotOnPlatform('nativeTap', 'web')]);
    });

    test('flow is not a parameter name', () {
      flow('odd', 'flow: odd\nparams: [flow]\nsteps:\n  - launch\n');
      final result = run({
        'a':
            'feature: A\nscenarios:\n  - name: s\n    steps:\n'
            '      - include: { flow: odd }\n',
      });
      expect(errors(result), [ja.flowParamReserved('flow')]);
    });

    test('scenarios under the flows directory are still scenarios', () {
      write('scenario_patrol.yaml', '''
paths:
  scenarios: e2e/flows/cases
  flows: e2e/flows
''');
      flow('start', 'flow: start\nsteps:\n  - launch\n');
      write(
        'e2e/flows/cases/a.yaml',
        'feature: A\nscenarios:\n  - name: s\n    steps:\n'
            '      - include: start\n',
      );
      final result = runPipeline(dir.path);
      expect(errors(result), isEmpty);
      expect(warnings(result), isEmpty);
      expect(result.tests.keys, ['patrol_test/generated/a_test.dart']);
    });

    test('examples pass their values to a flow, row by row', () {
      flow('sign_in', signIn);
      final result = run({
        'a': r'''
feature: A
scenarios:
  - name: "signs in as ${example.who}"
    examples:
      - { who: a member, email: member@example.com }
      - { who: a guest, email: guest@example.com }
    steps:
      - include: { flow: sign_in, email: "${example.email}", password: x }
''',
      });
      expect(errors(result), isEmpty);
      final code = result.tests.values.single;
      expect('Future<void> _flow_sign_in('.allMatches(code), hasLength(1));
      expect(
        code,
        contains(r"await _flow_sign_in($, 'member@example.com', 'x');"),
      );
      expect(
        code,
        contains(r"await _flow_sign_in($, 'guest@example.com', 'x');"),
      );
    });

    test('a flow cannot read example values itself', () {
      flow('greet', 'flow: greet\nsteps:\n  - see: "\${example.name}"\n');
      final result = run({
        'a': r'''
feature: A
scenarios:
  - name: "greets ${example.name}"
    examples:
      - { name: Ann }
    steps:
      - include: greet
''',
      });
      expect(errors(result), [ja.exampleOutsideExamples('name')]);
    });

    test('an env value with whitespace that trim removes is still secret', () {
      flow('sign_in', signIn);
      // \N is U+0085 (next line), which String.trim removes but \s does not
      // match.
      final result = run({
        'a': r'''
feature: A
scenarios:
  - name: one
    steps:
      - include: { flow: sign_in, email: "${\Nenv.EMAIL\N}", password: x }
''',
      });
      expect(errors(result), isEmpty);
      final code = result.tests.values.single;
      expect(code, contains(r'$(secretText(_p_email)).tap()'));
      expect(code, contains(r"await _flow_sign_in($, _env_EMAIL, 'x');"));
    });

    test('include works inside control-flow steps, and flows can use them', () {
      flow('home', r'''
flow: home
steps:
  - repeat:
      times: 2
      steps:
        - see: "${env.GREETING}"
''');
      final result = run({
        'a': '''
feature: A
scenarios:
  - name: one
    steps:
      - optional:
          - include: home
''',
      });
      expect(errors(result), isEmpty);
      final code = result.tests.values.single;
      expect(code, contains(r'await _flow_home($, optionalAt);'));
      expect(code, contains('for (var repeatIndex = 0;'));
      // The env value read in the flow is required by the scenario.
      expect(code, contains("requireEnv({'GREETING': _env_GREETING});"));
    });

    test('a flow under onPlatform is checked for that platform alone', () {
      flow('back', 'flow: back\nsteps:\n  - pressBack\n');
      final ok = run({
        'a': '''
feature: A
platforms: [android, ios]
scenarios:
  - name: one
    steps:
      - onPlatform:
          android:
            - include: back
          ios:
            - goBack
''',
      });
      expect(errors(ok), isEmpty);
      File(p.join(dir.path, 'e2e', 'scenarios', 'a.yaml')).deleteSync();
      final wrong = run({
        'b': '''
feature: B
platforms: [android, ios]
scenarios:
  - name: one
    steps:
      - onPlatform:
          ios:
            - include: back
''',
      });
      expect(errors(wrong), [ja.platformOnlyStep('pressBack', 'android')]);
    });

    test('inside optional, a failure in a flow names the flow\'s step', () {
      flow('inner', 'flow: inner\nsteps:\n  - tap: login_submit\n');
      flow('outer', '''
flow: outer
steps:
  - include: inner
  - optional:
      - tap: login_email
''');
      flow('plain', 'flow: plain\nsteps:\n  - tap: login_password\n');
      final result = run({
        'a': '''
feature: A
scenarios:
  - name: one
    steps:
      - optional:
          - include: outer
      - include: plain
''',
      });
      expect(errors(result), isEmpty);
      final code = result.tests.values.single;
      // The optional step passes its function on, through `outer`, to
      // `inner`, whose step reports its own location.
      expect(code, contains(r'await _flow_outer($, optionalAt);'));
      expect(
        code,
        contains(
          'Future<void> _flow_outer(\n'
          '  PatrolIntegrationTester \$, [\n'
          '  void Function(String step)? optionalAt,\n'
          ']) async {',
        ),
      );
      expect(code, contains(r'await _flow_inner($, optionalAt);'));
      expect(code, contains("optionalAt?.call('inner.yaml:3');"));
      // A flow's own optional reports to its own function.
      expect(code, contains("    optionalAt('outer.yaml:5');"));
      // A flow never run inside optional is unchanged.
      expect(
        code,
        contains('Future<void> _flow_plain(PatrolIntegrationTester \$) async'),
      );
      expect(code, contains(r'await _flow_plain($);'));
    });

    test('circular includes are an error', () {
      flow('a', 'flow: a\nsteps:\n  - include: a\n');
      final result = run({
        'x':
            'feature: X\nscenarios:\n  - name: s\n    steps:\n'
            '      - include: a\n',
      });
      expect(errors(result), [ja.circularInclude('a → a')]);
    });

    test('a flow nothing includes is reported, but not checked', () {
      flow('spare', 'flow: spare\nsteps:\n  - tap: login_sumbit\n');
      final result = run({
        'a':
            'feature: A\nscenarios:\n  - name: s\n    steps:\n      - launch\n',
      });
      expect(errors(result), isEmpty);
      expect(warnings(result), [ja.flowNotIncluded('spare')]);
    });

    test('flow files under the scenarios directory are not scenarios', () {
      write('scenario_patrol.yaml', '''
paths:
  scenarios: e2e/scenarios
  flows: e2e/scenarios/flows
''');
      write(
        'e2e/scenarios/flows/start.yaml',
        'flow: start\nsteps:\n  - launch\n',
      );
      final result = run({
        'a':
            'feature: A\nscenarios:\n  - name: s\n    steps:\n'
            '      - include: start\n',
      });
      expect(errors(result), isEmpty);
      expect(result.tests.keys, ['patrol_test/generated/a_test.dart']);
    });

    test('flows cannot share the scenarios directory', () {
      write('scenario_patrol.yaml', '''
paths:
  scenarios: e2e/scenarios
  flows: e2e/scenarios
''');
      final result = run({
        'a':
            'feature: A\nscenarios:\n  - name: s\n    steps:\n      - launch\n',
      });
      expect(errors(result), [ja.flowsDirIsScenarios('e2e/scenarios')]);
    });

    test('schema and steps offer flows and their parameters', () async {
      flow('sign_in', 'description: Signs in\n$signIn');
      flow('home', 'flow: home\nsteps:\n  - launch\n');
      final project = loadProjectSteps(dir.path);
      final schema = JsonSchema.create(project.schema!);
      Object? json(String yaml) => jsonDecode(jsonEncode(loadYaml(yaml)));
      List<Object?> check(String step) => schema
          .validate(
            json(
              'feature: F\nscenarios:\n  - name: s\n    steps:\n'
              '      - $step\n',
            ),
          )
          .errors;
      expect(check('include: home'), isEmpty);
      expect(
        check('include: { flow: sign_in, email: a, password: b }'),
        isEmpty,
      );
      expect(check('include: sign_in'), isNotEmpty);
      expect(check('include: { flow: sign_in, email: a }'), isNotEmpty);
      expect(check('include: { flow: nope }'), isNotEmpty);
      // Flow files use the same schema.
      expect(schema.validate(json(signIn)).errors, isEmpty);
      expect(
        schema.validate(json('flow: x\nfeature: F\nsteps: []\n')).errors,
        isNotEmpty,
      );
      expect(
        schema.validate(json('feature: F\nsteps: []\nscenarios: []\n')).errors,
        isNotEmpty,
      );

      final collect = _Collect();
      final sink = IOSink(collect);
      await runCli(['steps'], root: dir.path, out: sink, err: sink);
      await sink.flush();
      expect(collect.text, contains(ja.stepsFlows));
      expect(collect.text, contains('sign_in (email, password)'));
      expect(collect.text, contains('Signs in'));
    });

    test('the same flows always yield the same code', () {
      flow('sign_in', signIn);
      flow('home', 'flow: home\nsteps:\n  - launch\n');
      final scenarios = {
        'a': '''
feature: A
scenarios:
  - name: s
    steps:
      - include: { flow: sign_in, email: a, password: b }
      - include: home
''',
      };
      final first = run(scenarios).tests;
      expect(run(scenarios).tests, first);
      final code = first.values.single;
      expect(
        code.indexOf('Future<void> _flow_home('),
        lessThan(code.indexOf('Future<void> _flow_sign_in(')),
      );
    });
  });

  group('file writes (#13)', () {
    late Directory dir;
    late Directory elsewhere;
    final out = IOSink(_Discard());
    const ja = JaMessages();

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('scenario_patrol_');
      elsewhere = Directory.systemTemp.createTempSync('scenario_patrol_out_');
      File(p.join(dir.path, 'pubspec.yaml')).writeAsStringSync('name: shop\n');
      await runCli(['init'], root: dir.path, out: out, err: out);
    });
    tearDown(() {
      dir.deleteSync(recursive: true);
      elsewhere.deleteSync(recursive: true);
    });

    File file(String path) => File(p.join(dir.path, path));

    /// Runs the CLI and returns its exit code and what it wrote to stderr.
    Future<(int, String)> run(List<String> args) async {
      final err = _Collect();
      final sink = IOSink(err);
      final code = await runCli(args, root: dir.path, out: out, err: sink);
      await sink.flush();
      return (code, err.text);
    }

    for (final key in ['ids', 'ids_dart']) {
      test('paths.$key cannot be the schema file', () {
        file(
          'scenario_patrol.yaml',
        ).writeAsStringSync('paths:\n  $key: .scenario_patrol/schema.json\n');
        final result = runPipeline(dir.path);
        expect(
          result.diags.all.map((d) => d.message),
          contains(
            ja.pathReserved('paths.$key', '.scenario_patrol/schema.json'),
          ),
        );
        expect(result.ok, isFalse);
      });
    }

    test('never writes through a link that leads outside', () async {
      // The generated test directory is a link to a directory elsewhere.
      Link(
        p.join(dir.path, 'patrol_test', 'generated'),
      ).createSync(elsewhere.path, recursive: true);
      final (code, err) = await run(['generate']);
      expect(code, 1);
      // The directory itself is reported, before anything in it is read.
      expect(err, contains(ja.outputOutsideProject('patrol_test/generated')));
      expect(elsewhere.listSync(), isEmpty);
      expect(file('lib/test_ids.g.dart').existsSync(), isFalse);
    });

    test('never writes the schema through a link that leads outside', () async {
      Link(p.join(dir.path, '.scenario_patrol')).createSync(elsewhere.path);
      final theirs = File(p.join(elsewhere.path, 'schema.json'))
        ..writeAsStringSync('not ours');
      final (code, err) = await run(['schema']);
      expect(code, 1);
      expect(err, contains(ja.outputOutsideProject(schemaPath)));
      // Not even read: its owner is not checked.
      expect(err, isNot(contains(ja.notGeneratedFile(schemaPath))));
      expect(theirs.readAsStringSync(), 'not ours');
    });

    test('never deletes a linked test as stale', () async {
      expect((await run(['generate'])).$1, 0);
      final outside = File(p.join(elsewhere.path, 'old_test.dart'))
        ..writeAsStringSync('$generatedMarker old\n');
      Link(
        p.join(dir.path, 'patrol_test', 'generated', 'old_test.dart'),
      ).createSync(outside.path);
      expect((await run(['generate'])).$1, 0);
      expect(outside.existsSync(), isTrue);
    });

    test('never overwrites a schema it did not write', () async {
      final mine = file(schemaPath)
        ..createSync(recursive: true)
        ..writeAsStringSync('{"title": "my schema"}\n');
      for (final command in ['generate', 'schema']) {
        final (code, err) = await run([command]);
        expect(code, 1, reason: command);
        expect(err, contains(ja.notGeneratedFile(schemaPath)));
        expect(mine.readAsStringSync(), '{"title": "my schema"}\n');
      }
      expect(
        file('patrol_test/generated/sample_test.dart').existsSync(),
        isFalse,
      );

      // A schema an earlier version wrote is replaced.
      mine.writeAsStringSync('{"title": "$schemaTitle"}\n');
      expect((await run(['generate'])).$1, 0);
      expect(mine.readAsStringSync(), contains('definitions'));
    });

    test('a failed write undoes the changes made before it', () async {
      // The identifier constants are written after the tests; a directory
      // in their place makes that write fail.
      Directory(
        p.join(dir.path, 'lib', 'test_ids.g.dart'),
      ).createSync(recursive: true);
      final (code, err) = await run(['generate']);
      expect(code, 1);
      expect(err, contains('lib/test_ids.g.dart'));
      expect(err, contains(ja.outputRestored));
      expect(
        file('patrol_test/generated/sample_test.dart').existsSync(),
        isFalse,
      );
      expect(file(schemaPath).existsSync(), isFalse);

      // An existing test gets its old content back.
      Directory(p.join(dir.path, 'lib', 'test_ids.g.dart')).deleteSync();
      expect((await run(['generate'])).$1, 0);
      final test = file('patrol_test/generated/sample_test.dart');
      final before = test.readAsStringSync();
      file('lib/test_ids.g.dart').deleteSync();
      Directory(p.join(dir.path, 'lib', 'test_ids.g.dart')).createSync();
      file('e2e/scenarios/sample.yaml').writeAsStringSync('''
feature: Changed
scenarios:
  - name: changed
    steps:
      - launch
''');
      expect((await run(['generate'])).$1, 1);
      expect(test.readAsStringSync(), before);
    });

    test('two outputs that are the same file through a link', () async {
      Directory(p.join(dir.path, '.scenario_patrol')).createSync();
      Link(
        p.join(dir.path, 'alias'),
      ).createSync(p.join(dir.path, '.scenario_patrol'));
      file(
        'scenario_patrol.yaml',
      ).writeAsStringSync('paths:\n  ids_dart: alias/schema.json\n');
      final (code, err) = await run(['generate']);
      expect(code, 1);
      expect(err, contains(ja.outputSameFile(schemaPath, 'alias/schema.json')));
      expect(file(schemaPath).existsSync(), isFalse);
      expect(
        file('patrol_test/generated/sample_test.dart').existsSync(),
        isFalse,
      );
    });

    test('a stale test that is a planned output through a link', () async {
      expect((await run(['generate'])).$1, 0);
      final old = file('patrol_test/generated/old_test.dart')
        ..writeAsStringSync('$generatedMarker old\n');
      Link(
        p.join(dir.path, 'alias'),
      ).createSync(p.join(dir.path, 'patrol_test', 'generated'));
      file(
        'scenario_patrol.yaml',
      ).writeAsStringSync('paths:\n  ids_dart: alias/old_test.dart\n');
      final (code, err) = await run(['generate']);
      expect(code, 1);
      expect(
        err,
        contains(
          ja.outputSameFile(
            'patrol_test/generated/old_test.dart',
            'alias/old_test.dart',
          ),
        ),
      );
      expect(old.readAsStringSync(), '$generatedMarker old\n');
    });

    test('an output that cannot be read is an error, not a crash', () async {
      expect((await run(['generate'])).$1, 0);
      final ids = file('lib/test_ids.g.dart');
      Process.runSync('chmod', ['000', ids.path]);
      addTearDown(() => Process.runSync('chmod', ['644', ids.path]));
      final (code, err) = await run(['generate']);
      expect(code, 1);
      expect(err, contains('lib/test_ids.g.dart'));
    });

    test('a config that cannot be read is an error, not a crash', () async {
      final config = file('scenario_patrol.yaml');
      Process.runSync('chmod', ['000', config.path]);
      addTearDown(() => Process.runSync('chmod', ['644', config.path]));
      final result = runPipeline(dir.path);
      expect(result.ok, isFalse);
      expect(
        result.diags.all.single.message,
        startsWith('設定ファイル scenario_patrol.yaml を読めませんでした'),
      );
      file('.vscode/extensions.json').deleteSync();
      final (code, _) = await run(['init']);
      expect(code, 0);
      expect(file('.vscode/extensions.json').existsSync(), isTrue);
    });

    test('a plan undoes its writes when reading a later file fails', () {
      final plan = OutputPlan(dir.path);
      final locked = file('locked.txt')..writeAsStringSync('old');
      Process.runSync('chmod', ['000', locked.path]);
      addTearDown(() => Process.runSync('chmod', ['644', locked.path]));
      final before = file('e2e/test_ids.yaml').readAsStringSync();
      plan.writes['new.txt'] = 'new';
      plan.writes['e2e/test_ids.yaml'] = 'changed';
      plan.writes['locked.txt'] = 'new';
      expect(
        plan.apply,
        throwsA(
          isA<OutputFailure>()
              .having((e) => e.path, 'path', 'locked.txt')
              .having((e) => e.notRestored, 'notRestored', isEmpty),
        ),
      );
      expect(file('new.txt').existsSync(), isFalse);
      expect(file('e2e/test_ids.yaml').readAsStringSync(), before);
    });

    group('(#29)', () {
      test('--check reports a test it cannot read', () async {
        file(
          'scenario_patrol.yaml',
        ).writeAsStringSync('commit:\n  tests: true\n');
        expect((await run(['generate'])).$1, 0);
        final locked = file('patrol_test/generated/locked_test.dart')
          ..writeAsStringSync('$generatedMarker old\n');
        Process.runSync('chmod', ['000', locked.path]);
        addTearDown(() => Process.runSync('chmod', ['644', locked.path]));
        final (code, err) = await run(['generate', '--check']);
        expect(code, 1);
        expect(
          err,
          contains(
            ja.checkUnreadable('patrol_test/generated/locked_test.dart'),
          ),
        );
      });

      test('--check reports a planned test it cannot read', () async {
        file(
          'scenario_patrol.yaml',
        ).writeAsStringSync('commit:\n  tests: true\n');
        expect((await run(['generate'])).$1, 0);
        final planned = file('patrol_test/generated/sample_test.dart');
        expect(planned.existsSync(), isTrue);
        Process.runSync('chmod', ['000', planned.path]);
        addTearDown(() => Process.runSync('chmod', ['644', planned.path]));
        final (code, err) = await run(['generate', '--check']);
        expect(code, 1);
        expect(
          err,
          contains(
            ja.checkUnreadable('patrol_test/generated/sample_test.dart'),
          ),
        );
      });

      test('a copy left by a stopped run is reported', () {
        const copy =
            'patrol_test/generated/.old_test.dart.scenario_patrol-undo';
        file(copy)
          ..createSync(recursive: true)
          ..writeAsStringSync('$generatedMarker old\n');
        final warnings = [
          for (final d in runPipeline(dir.path).diags.all)
            if (d.severity == Severity.warning) d.message,
        ];
        expect(warnings, contains(ja.leftoverCopy(copy)));
      });

      test('the copy hint names the file it was', () {
        const copy =
            'patrol_test/generated/.old_test.dart.scenario_patrol-undo2';
        file(copy)
          ..createSync(recursive: true)
          ..writeAsStringSync('$generatedMarker old\n');
        final d = runPipeline(
          dir.path,
        ).diags.all.singleWhere((d) => d.message == ja.leftoverCopy(copy));
        expect(
          d.hint,
          ja.leftoverCopyHint('patrol_test/generated/old_test.dart'),
        );
      });

      test('a folder in the output that cannot be listed', () async {
        file(
          'scenario_patrol.yaml',
        ).writeAsStringSync('commit:\n  tests: true\n');
        expect((await run(['generate'])).$1, 0);
        final locked = Directory(
          p.join(dir.path, 'patrol_test', 'generated', 'locked'),
        )..createSync();
        Process.runSync('chmod', ['000', locked.path]);
        addTearDown(() => Process.runSync('chmod', ['755', locked.path]));
        // Validation does not stop on it.
        expect((await run(['validate'])).$1, 0);
        // generate leaves it alone, and says so: stale tests in it would
        // still run.
        final (written, warned) = await run(['generate']);
        expect(written, 0);
        expect(
          warned,
          contains(ja.outputUnreadable('patrol_test/generated/locked')),
        );
        // The check cannot pass without knowing what it holds.
        final (code, err) = await run(['generate', '--check']);
        expect(code, 1);
        expect(
          err,
          contains(ja.checkUnreadable('patrol_test/generated/locked')),
        );
      });

      test('discovery skips a search directory under build/', () {
        file(
          'scenario_patrol.yaml',
        ).writeAsStringSync('paths:\n  output: build/patrol/generated\n');
        const step = '''
import 'package:patrol/patrol.dart';
import 'package:scenario_patrol/annotations.dart';

@ScenarioStep('add_item', description: 'x')
Future<void> addItem(PatrolIntegrationTester \$) async {}
''';
        file('patrol_test/steps/items.dart').writeAsStringSync(step);
        file('build/patrol/cached.dart')
          ..createSync(recursive: true)
          ..writeAsStringSync(step);
        final messages = runPipeline(
          dir.path,
        ).diags.all.map((d) => d.message).toList();
        expect(messages.where((m) => m.contains('add_item')), isEmpty);
      });

      test('discovery takes the same path every time', () {
        const step = '''
import 'package:patrol/patrol.dart';
import 'package:scenario_patrol/annotations.dart';

@ScenarioStep('add_item', description: 'x')
Future<void> addItem(PatrolIntegrationTester \$) async {}
''';
        file('patrol_test/steps/items.dart').writeAsStringSync(step);
        // A second way to the same directory.
        Link(
          p.join(dir.path, 'patrol_test', 'alias'),
        ).createSync(p.join(dir.path, 'patrol_test', 'steps'));
        file('e2e/scenarios/sample.yaml').writeAsStringSync('''
feature: Sample
scenarios:
  - name: one
    steps:
      - launch
      - step: add_item
''');
        String imports() {
          final result = runPipeline(dir.path);
          expect(result.ok, isTrue);
          return result.tests.values.single
              .split('\n')
              .where((l) => l.contains('items.dart'))
              .join('\n');
        }

        final first = imports();
        expect(first, isNotEmpty);
        for (var i = 0; i < 5; i++) {
          expect(imports(), first);
        }
      });

      test('a copy that cannot be deleted afterwards is reported', () {
        final old = file('patrol_test/generated/old_test.dart')
          ..createSync(recursive: true)
          ..writeAsStringSync('$generatedMarker old\n');
        final out = p.join(dir.path, 'patrol_test', 'generated');
        final plan = OutputPlan(dir.path)
          ..deletes.add('patrol_test/generated/old_test.dart');
        // Moved aside, then its directory becomes read-only.
        plan.afterChange = (_) => Process.runSync('chmod', ['555', out]);
        addTearDown(() => Process.runSync('chmod', ['755', out]));
        plan.apply();
        expect(old.existsSync(), isFalse);
        expect(plan.leftAside, hasLength(1));
        expect(
          p.basename(plan.leftAside.single),
          '.old_test.dart.scenario_patrol-undo',
        );
      });

      test('discovery does not enter an output directory outside', () {
        Link(
          p.join(dir.path, 'patrol_test', 'generated'),
        ).createSync(elsewhere.path, recursive: true);
        final locked = Directory(p.join(elsewhere.path, 'locked'))
          ..createSync();
        Process.runSync('chmod', ['000', locked.path]);
        addTearDown(() => Process.runSync('chmod', ['755', locked.path]));
        // Listing it would have thrown before the error was reported.
        final messages = runPipeline(
          dir.path,
        ).diags.all.map((d) => d.message).toList();
        expect(
          messages,
          contains(ja.outputOutsideProject('patrol_test/generated')),
        );
      });

      test('discovery follows a link to a parent without looping', () {
        Link(
          p.join(dir.path, 'patrol_test', 'steps', 'loop'),
        ).createSync(p.join(dir.path, 'patrol_test'));
        expect(runPipeline(dir.path).ok, isTrue);
      });
    });

    group('(#21)', () {
      test('an output directory outside is reported before it is read', () {
        Link(
          p.join(dir.path, 'patrol_test', 'generated'),
        ).createSync(elsewhere.path, recursive: true);
        File(
          p.join(elsewhere.path, 'old_test.dart'),
        ).writeAsStringSync('$generatedMarker old\n');
        // No scenario: the leftover check would list the directory.
        file('e2e/scenarios/sample.yaml').deleteSync();
        final messages = runPipeline(
          dir.path,
        ).diags.all.map((d) => d.message).toList();
        expect(
          messages,
          contains(ja.outputOutsideProject('patrol_test/generated')),
        );
        expect(messages.where((m) => m.contains('old_test')), isEmpty);
      });

      test('custom steps are not looked for through it either', () {
        Link(
          p.join(dir.path, 'patrol_test', 'generated'),
        ).createSync(elsewhere.path, recursive: true);
        final locked = File(p.join(elsewhere.path, 'steps.dart'))
          ..writeAsStringSync('// ScenarioStep\n');
        Process.runSync('chmod', ['000', locked.path]);
        addTearDown(() => Process.runSync('chmod', ['644', locked.path]));
        final messages = runPipeline(
          dir.path,
        ).diags.all.map((d) => d.message).toList();
        expect(
          messages,
          contains(ja.outputOutsideProject('patrol_test/generated')),
        );
        // Reading it would have warned that it cannot be read.
        expect(messages.where((m) => m.contains('steps.dart')), isEmpty);
      });

      test('the rest of the project is still checked', () {
        Link(
          p.join(dir.path, 'patrol_test', 'generated'),
        ).createSync(elsewhere.path, recursive: true);
        file(
          'scenario_patrol.yaml',
        ).writeAsStringSync('paths:\n  scenarios: e2e/missing\n');
        final messages = runPipeline(
          dir.path,
        ).diags.all.map((d) => d.message).toList();
        expect(
          messages,
          containsAll([
            ja.outputOutsideProject('patrol_test/generated'),
            ja.scenariosDirMissing('e2e/missing'),
          ]),
        );
      });

      test('a test that cannot be read is left alone', () async {
        expect((await run(['generate'])).$1, 0);
        final locked = file('patrol_test/generated/locked_test.dart')
          ..writeAsStringSync('$generatedMarker old\n');
        Process.runSync('chmod', ['000', locked.path]);
        addTearDown(() => Process.runSync('chmod', ['644', locked.path]));
        expect((await run(['generate'])).$1, 0);
        expect(locked.existsSync(), isTrue);
      });

      /// A plan whose last write fails: a directory is where it writes.
      OutputPlan failingPlan() {
        Directory(p.join(dir.path, 'blocked')).createSync();
        return OutputPlan(dir.path);
      }

      test('undo leaves a file that changed meanwhile', () {
        final plan = failingPlan()
          ..writes['e2e/test_ids.yaml'] = 'ours'
          ..writes['blocked'] = 'fails';
        plan.afterChange = (path) {
          if (path == 'e2e/test_ids.yaml') {
            file(path).writeAsStringSync('theirs');
          }
        };
        expect(
          plan.apply,
          throwsA(
            isA<OutputFailure>().having((e) => e.notRestored, 'notRestored', [
              'e2e/test_ids.yaml',
            ]),
          ),
        );
        expect(file('e2e/test_ids.yaml').readAsStringSync(), 'theirs');
      });

      test('undo does not follow a path that now leads elsewhere', () {
        final plan = failingPlan()
          ..writes['out/a.txt'] = 'ours'
          ..writes['blocked'] = 'fails';
        plan.afterChange = (path) {
          if (path != 'out/a.txt') return;
          // The directory is swapped for a link to somewhere else.
          Directory(
            p.join(dir.path, 'out'),
          ).renameSync(p.join(dir.path, 'moved'));
          Link(p.join(dir.path, 'out')).createSync(elsewhere.path);
          File(p.join(elsewhere.path, 'a.txt')).writeAsStringSync('ours');
        };
        expect(
          plan.apply,
          throwsA(
            isA<OutputFailure>().having((e) => e.notRestored, 'notRestored', [
              'out/a.txt',
            ]),
          ),
        );
        expect(File(p.join(elsewhere.path, 'a.txt')).existsSync(), isTrue);
      });

      test('undo puts a deleted file back as it was', () {
        final old = file('patrol_test/generated/old_test.dart')
          ..createSync(recursive: true)
          ..writeAsStringSync('$generatedMarker old\n');
        Process.runSync('chmod', ['600', old.path]);
        // The second delete fails: there is nothing to delete.
        final plan = OutputPlan(dir.path)
          ..deletes.add('patrol_test/generated/old_test.dart')
          ..deletes.add('patrol_test/generated/missing_test.dart');
        expect(
          plan.apply,
          throwsA(
            isA<OutputFailure>().having(
              (e) => e.notRestored,
              'notRestored',
              isEmpty,
            ),
          ),
        );
        expect(old.readAsStringSync(), '$generatedMarker old\n');
        expect(old.statSync().modeString(), 'rw-------');
        expect(
          Directory(
            p.join(dir.path, 'patrol_test', 'generated'),
          ).listSync().map((e) => p.basename(e.path)),
          isNot(contains(startsWith('.old_test.dart'))),
        );
      });

      test('undo reports a file it could not restore', () {
        Directory(p.join(dir.path, 'out')).createSync();
        final plan = failingPlan()
          ..writes['out/a.txt'] = 'ours'
          ..writes['blocked'] = 'fails';
        // The new file cannot be removed again from a read-only directory.
        plan.afterChange = (path) {
          if (path == 'out/a.txt') {
            Process.runSync('chmod', ['555', p.join(dir.path, 'out')]);
          }
        };
        addTearDown(
          () => Process.runSync('chmod', ['755', p.join(dir.path, 'out')]),
        );
        expect(
          plan.apply,
          throwsA(
            isA<OutputFailure>().having((e) => e.notRestored, 'notRestored', [
              'out/a.txt',
            ]),
          ),
        );
      });

      test('undo removes the directories a write created', () {
        final plan = failingPlan()
          ..writes['new/deep/a.txt'] = 'a'
          ..writes['blocked'] = 'fails';
        expect(
          plan.apply,
          throwsA(
            isA<OutputFailure>().having(
              (e) => e.notRestored,
              'notRestored',
              isEmpty,
            ),
          ),
        );
        expect(Directory(p.join(dir.path, 'new')).existsSync(), isFalse);
      });

      test('a successful run removes the files it moved aside', () {
        final old = file('patrol_test/generated/old_test.dart')
          ..createSync(recursive: true)
          ..writeAsStringSync('$generatedMarker old\n');
        OutputPlan(dir.path)
          ..deletes.add('patrol_test/generated/old_test.dart')
          ..apply();
        expect(old.existsSync(), isFalse);
        expect(
          Directory(
            p.join(dir.path, 'patrol_test', 'generated'),
          ).listSync().map((e) => p.basename(e.path)),
          isNot(contains(startsWith('.old_test.dart'))),
        );
      });
    });

    group('an unreadable file in the patrol package', () {
      late File locked;

      setUp(() {
        final lib = Directory(
          p.join(dir.path, 'patrol_pkg', 'lib', 'src', 'platform'),
        )..createSync(recursive: true);
        locked = File(p.join(lib.path, 'mobile_automator.dart'))
          ..writeAsStringSync('abstract class MobileAutomator {}\n');
        Process.runSync('chmod', ['000', locked.path]);
        File(
          p.join(dir.path, 'patrol_pkg', 'pubspec.yaml'),
        ).writeAsStringSync('name: patrol\nversion: 4.12.0\n');
        File(p.join(dir.path, '.dart_tool', 'package_config.json'))
          ..createSync(recursive: true)
          ..writeAsStringSync(
            jsonEncode({
              'configVersion': 2,
              'packages': [
                {'name': 'patrol', 'rootUri': '../patrol_pkg'},
              ],
            }),
          );
      });
      tearDown(() => Process.runSync('chmod', ['644', locked.path]));

      test('is a warning for the schema', () async {
        for (final command in ['generate', 'schema']) {
          final (code, err) = await run([command]);
          expect(code, 0, reason: command);
          expect(err, contains(locked.path));
        }
        expect(file(schemaPath).existsSync(), isTrue);
      });

      test('is an error at a step that needs it', () {
        file('e2e/scenarios/sample.yaml').writeAsStringSync('''
feature: Wifi
platforms: [android]
scenarios:
  - name: wifi
    steps:
      - platform: enableWifi
''');
        final messages = runPipeline(dir.path).diags.all.map((d) => d.message);
        expect(messages.where((m) => m.contains(locked.path)), hasLength(1));
      });
    });
  });

  group('init with a config that cannot be read (#13)', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('scenario_patrol_'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('shows why and skips the VS Code settings', () async {
      File(
        p.join(dir.path, 'scenario_patrol.yaml'),
      ).writeAsStringSync('paths: [\n');
      final err = _Collect();
      final sink = IOSink(err);
      final out = _Collect();
      final outSink = IOSink(out);
      expect(
        await runCli(
          ['init', '--locale', 'ja'],
          root: dir.path,
          out: outSink,
          err: sink,
        ),
        0,
      );
      await sink.flush();
      await outSink.flush();
      expect(err.text, contains('scenario_patrol.yaml'));
      expect(
        out.text,
        contains(const JaMessages().initVscodeSkipped('scenario_patrol.yaml')),
      );
      final settings = File(p.join(dir.path, '.vscode/settings.json'));
      expect(settings.existsSync(), isFalse);

      // Once the config reads, init writes them for its scenario directory.
      File(
        p.join(dir.path, 'scenario_patrol.yaml'),
      ).writeAsStringSync('paths:\n  scenarios: specs\n');
      await runCli(['init'], root: dir.path, out: outSink, err: sink);
      expect(settings.readAsStringSync(), contains('specs/**/*.yaml'));
    });

    test('a path that is not allowed skips them too', () async {
      File(
        p.join(dir.path, 'scenario_patrol.yaml'),
      ).writeAsStringSync('paths:\n  scenarios: ../elsewhere\n');
      final out = IOSink(_Discard());
      await runCli(['init'], root: dir.path, out: out, err: out);
      expect(
        File(p.join(dir.path, '.vscode/settings.json')).existsSync(),
        isFalse,
      );
      expect(
        File(p.join(dir.path, '.vscode/extensions.json')).existsSync(),
        isTrue,
      );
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

class _Discard implements StreamConsumer<List<int>> {
  @override
  Future<void> addStream(Stream<List<int>> stream) => stream.drain();
  @override
  Future<void> close() async {}
}

/// [generator.runPipeline] with Japanese messages: these tests compare
/// messages with `ja`, written when Japanese was the default.
GenerationResult runPipeline(
  String root, {
  String? messagesLocale = 'ja',
  bool partial = false,
}) => generator.runPipeline(
  root,
  messagesLocale: messagesLocale,
  partial: partial,
);

/// [generator.runCli] with Japanese messages, like [runPipeline]. `init`
/// takes its language from `--locale` instead.
Future<int> runCli(
  List<String> args, {
  String? root,
  IOSink? out,
  IOSink? err,
  String? messagesLocale = 'ja',
}) => generator.runCli(
  args,
  root: root,
  out: out,
  err: err,
  messagesLocale: messagesLocale,
);
