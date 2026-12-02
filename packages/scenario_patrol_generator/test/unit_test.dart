import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:scenario_patrol_generator/scenario_patrol_generator.dart';
import 'package:scenario_patrol_generator/src/config/config.dart';
import 'package:scenario_patrol_generator/src/emitter/emit_context.dart';
import 'package:scenario_patrol_generator/src/emitter/test_emitter.dart';
import 'package:scenario_patrol_generator/src/model/values.dart';
import 'package:scenario_patrol_generator/src/resolver/dart_discovery.dart';
import 'package:scenario_patrol_generator/src/resolver/values.dart';
import 'package:scenario_patrol_generator/src/validator/diagnostic.dart';
import 'package:scenario_patrol_generator/src/validator/messages.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  final ctx = EmitContext(
    config: ScenarioPatrolConfig(root: '/tmp'),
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
    });
  });
}

class _Discard implements StreamConsumer<List<int>> {
  @override
  Future<void> addStream(Stream<List<int>> stream) => stream.drain();
  @override
  Future<void> close() async {}
}
