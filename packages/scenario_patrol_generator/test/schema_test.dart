import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:json_schema/json_schema.dart';
import 'package:path/path.dart' as p;
import 'package:scenario_patrol_generator/scenario_patrol_generator.dart';
import 'package:scenario_patrol_generator/src/generator.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

/// The schema is a writing aid, so it must accept every scenario that
/// validates, and reject the mistakes completion is meant to catch.
void main() {
  JsonSchema schemaFor(String root) {
    final project = loadProjectSteps(root);
    expect(project.diags.hasErrors, isFalse, reason: '$root has errors');
    return JsonSchema.create(project.schema!);
  }

  Object? yamlToJson(String text) => jsonDecode(jsonEncode(loadYaml(text)));

  List<String> errorsOf(JsonSchema schema, String yaml) => [
    for (final e in schema.validate(yamlToJson(yaml)).errors) e.toString(),
  ];

  final roots = [
    for (final name in [
      'all_steps',
      'app_args',
      'flows',
      'login',
      'launch_main',
      'launch_widget',
      'type_selector',
    ])
      p.join('test', 'fixtures', name),
    p.join('..', '..', 'example'),
  ];
  for (final root in roots) {
    test('accepts every scenario and flow in $root', () {
      final schema = schemaFor(root);
      final files = [
        for (final name in ['scenarios', 'flows'])
          if (Directory(p.join(root, 'e2e', name)) case final dir
              when dir.existsSync())
            ...dir
                .listSync(recursive: true)
                .whereType<File>()
                .where((f) => RegExp(r'\.ya?ml$').hasMatch(f.path)),
      ];
      expect(files, isNotEmpty);
      for (final file in files) {
        expect(
          errorsOf(schema, file.readAsStringSync()),
          isEmpty,
          reason: file.path,
        );
      }
    });
  }

  test('accepts numbers as text, as validate does', () {
    final schema = schemaFor(p.join('test', 'fixtures', 'all_steps'));
    const yaml = '''
feature: 2024
vars:
  quantity: 2
scenarios:
  - name: 1
    steps:
      - enterText: { target: search_field, text: 123456 }
      - seeText: { target: checkout, text: 3000 }
      - tap: 2024
      - see: { text: 10 }
      - log: 42
      - step: { name: add_to_cart, product: 42 }
''';
    expect(errorsOf(schema, yaml), isEmpty);
    final result = runPipeline(p.join('test', 'fixtures', 'all_steps'));
    expect(result.ok, isTrue);
  });

  group('rejects', () {
    late JsonSchema schema;
    setUpAll(() => schema = schemaFor(p.join('test', 'fixtures', 'all_steps')));

    String scenario(String step) =>
        'feature: F\nscenarios:\n  - name: s\n    steps:\n      - $step\n';

    final cases = {
      'an identifier missing from the catalog': 'tap: chekout',
      'an unknown step': 'taps: checkout',
      'a bare step that takes a value': 'tap',
      'two steps in one item': '{ tap: checkout, see: Thanks }',
      'enterText without text': 'enterText: { target: search_field }',
      'an unknown parameter': 'tap: { target: checkout, timeot: 1s }',
      'a duration without a unit': 'pump: 500',
      'a wrong permission answer': 'permission: maybe',
      'a boolean as visible text': 'tap: true',
      'a swipe direction': 'swipe: { target: checkout, direction: diagonal }',
      'the state as an option of see':
          'see: { target: checkout, enabled: false }',
      'an unknown custom step': 'step: add_to_kart',
      'a missing custom step argument': 'step: { name: add_to_cart }',
      'a wrong custom step argument type':
          'step: { name: add_to_cart, product: A, quantity: two }',
      'an unknown platform method': 'platform: enableWiFi',
      'a platform method without its argument':
          'platform: { setMockLocation: { latitude: 1 } }',
      'an unknown native selector field':
          'nativeTap: { android: { resourceNam: x } }',
      'an unknown web selector field': 'platform: { tap: { testid: x } }',
      'a web method argument that is not a list':
          'platform: { pressKeyCombo: { keys: Control } }',
      'type arguments in a type selector': 'see: { type: "List<int>" }',
      'repeat without times': 'repeat: { steps: [tap: checkout] }',
      'repeat zero times': 'repeat: { times: 0, steps: [tap: checkout] }',
      'ifVisible without then': 'ifVisible: { target: checkout }',
      'an unknown onPlatform key': 'onPlatform: { androd: [pressBack] }',
      'onPlatform without a platform': 'onPlatform: {}',
      'an unknown step nested in optional': 'optional: [taps: checkout]',
      'an empty optional': 'optional: []',
      'repeat without steps in the list': 'repeat: { times: 1, steps: [] }',
      'ifVisible with an empty then':
          'ifVisible: { target: checkout, then: [] }',
      'an empty onPlatform branch': 'onPlatform: { ios: [] }',
    };
    for (final MapEntry(:key, :value) in cases.entries) {
      test(key, () {
        expect(errorsOf(schema, scenario(value)), isNotEmpty);
      });
    }

    test('examples that are not rows of text or numbers', () {
      String withExamples(String examples) =>
          'feature: F\nscenarios:\n  - name: s\n    examples: $examples\n'
          '    steps: [launch]\n';
      expect(errorsOf(schema, withExamples('[{ a: 1, b: x }]')), isEmpty);
      expect(errorsOf(schema, withExamples('[]')), isNotEmpty);
      expect(errorsOf(schema, withExamples('[just text]')), isNotEmpty);
      expect(errorsOf(schema, withExamples('[{ a: true }]')), isNotEmpty);
      expect(errorsOf(schema, withExamples('[{ a: [1] }]')), isNotEmpty);
    });

    test('app keys other than args, and args that are not values', () {
      String app(String value) =>
          'feature: F\napp: $value\nscenarios:\n  - name: s\n    steps: [launch]\n';
      expect(
        errorsOf(schema, app('{ args: { flavor: dev, n: 1, on: true } }')),
        isEmpty,
      );
      expect(errorsOf(schema, app('{ launch: main }')), isNotEmpty);
      expect(errorsOf(schema, app('{ args: { list: [1] } }')), isNotEmpty);
      expect(errorsOf(schema, app('{ args: { none: null } }')), isNotEmpty);
      expect(errorsOf(schema, app('{ args: { "": true } }')), isNotEmpty);
    });

    test('unknown top-level and scenario keys', () {
      expect(errorsOf(schema, 'feature: F\nscenario: []\n'), isNotEmpty);
      expect(
        errorsOf(schema, 'feature: F\nscenarios:\n  - name: s\n    step: []\n'),
        isNotEmpty,
      );
    });
  });

  test('carries descriptions for completion', () {
    final schema = loadProjectSteps(
      p.join('test', 'fixtures', 'all_steps'),
    ).schema!;
    final defs = schema['definitions']! as Map<String, Object?>;
    final ids = (defs['identifier']! as Map)['anyOf'] as List;
    expect(
      ids,
      contains(
        equals({'const': 'checkout', 'description': 'Checkout button (shop)'}),
      ),
    );
    final step = (defs['step']! as Map)['else'] as Map;
    final valued = step['properties'] as Map;
    expect((valued['tap'] as Map)['description'], contains('Tap an element'));
  });

  test('steps lists built-in, custom and platform steps', () async {
    final out = _Capture();
    final code = await runCli(
      ['steps'],
      root: p.join('test', 'fixtures', 'all_steps'),
      out: out.sink,
      err: out.sink,
    );
    expect(code, 0);
    final text = await out.text;
    expect(text, contains('tap '));
    expect(text, contains('add_to_cart (product: String'));
    expect(text, contains('enableWifi'));
    expect(text, contains('pressBack'));
    expect(text, contains('tapMenu'));
    expect(text, contains('pressKeyCombo'));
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
