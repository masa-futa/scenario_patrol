// `ids` and `ids --check` (#58): the catalog listing, and which identifiers
// the app's code never gives a widget as its key.
//
// test/fixtures/ids_check is an app that uses its keys in every way the
// check knows about; its text output is compared with test/ids/<case>.txt
// (Japanese) and <case>.en.txt (English). Run with UPDATE_GOLDENS=1 to
// rewrite them after an intended change. The other tests write a small
// project to a temporary directory.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:scenario_patrol_generator/scenario_patrol_generator.dart';
import 'package:scenario_patrol_generator/src/resolver/id_catalog.dart';
import 'package:scenario_patrol_generator/src/resolver/key_usage.dart';
import 'package:scenario_patrol_generator/src/validator/en_messages.dart';
import 'package:test/test.dart';

final _update = Platform.environment['UPDATE_GOLDENS'] == '1';

final _fixture = Directory('test/fixtures/ids_check').absolute.path;

/// What one run printed.
typedef _Run = ({int code, String out, String err});

Future<_Run> _run(List<String> args, String root, {String? locale}) async {
  final out = <int>[];
  final err = <int>[];
  final outSink = IOSink(_BytesConsumer(out));
  final errSink = IOSink(_BytesConsumer(err));
  final code = await runCli(
    args,
    root: root,
    out: outSink,
    err: errSink,
    messagesLocale: locale,
  );
  await outSink.flush();
  await errSink.flush();
  return (code: code, out: utf8.decode(out), err: utf8.decode(err));
}

Future<(int, Map<String, Object?>)> _json(
  List<String> args,
  String root,
) async {
  final run = await _run([...args, '--format', 'json'], root);
  return (run.code, jsonDecode(run.out) as Map<String, Object?>);
}

/// `name → app` from a JSON document's identifiers.
Map<String, Object?> _usage(Map<String, Object?> doc) => {
  for (final id in (doc['result']! as Map)['identifiers'] as List)
    (id as Map)['name'] as String: id['app'],
};

void main() {
  group('the fixture app', () {
    for (final (suffix, locale) in [('', 'ja'), ('.en', 'en')]) {
      test('ids --check prints the same text ($locale)', () async {
        final run = await _run(['ids', '--check'], _fixture, locale: locale);
        expect(run.code, 0);
        final text = '${run.err}---\n${run.out}';
        final golden = File(p.join('test', 'ids', 'check$suffix.txt'));
        if (_update) {
          golden
            ..parent.createSync(recursive: true)
            ..writeAsStringSync(text);
          return;
        }
        expect(text, golden.readAsStringSync(), reason: golden.path);
      });
    }

    test('ids lists the catalog without reading the app', () async {
      final run = await _run(['ids'], _fixture);
      expect(run.code, 0);
      expect(run.err, isEmpty);
      expect(run.out, startsWith('auth\n  login_email '));
      expect(run.out, isNot(contains('✓')));
      final (code, doc) = await _json(['ids'], _fixture);
      expect(code, 0);
      final result = doc['result']! as Map;
      expect(result['dirs'], isNull);
      expect((result['identifiers'] as List).first, {
        'name': 'login_email',
        'category': 'auth',
        'description': 'Email field (TestIds.loginEmail)',
        'constant': 'loginEmail',
        'line': 2,
        'scenarios': ['e2e/scenarios/login.yaml'],
        'app': null,
        'keys': null,
      });
    });

    test('every way of using a key is found', () async {
      final (code, doc) = await _json(['ids', '--check'], _fixture);
      expect(code, 0);
      expect(doc['ok'], isTrue);
      expect(doc['summary'], {'errors': 0, 'warnings': 3, 'files': null});
      expect(_usage(doc), {
        'login_email': 'used',
        'login_submit': 'used',
        'login_password': 'used',
        'forgot_password': 'unused',
        'switch': 'used',
        'dark_mode': 'used',
        'legacy_banner': 'unused',
        'item_apple': 'unknown',
        'row_first': 'used',
        'promo_card': 'unused',
      });
      final ids = {
        for (final id in (doc['result']! as Map)['identifiers'] as List)
          (id as Map)['name']: id,
      };
      // A flow's steps count for the flow file.
      expect(ids['switch']!['scenarios'], ['e2e/flows/open_settings.yaml']);
      expect(ids['login_submit']!['keys'], [
        {
          'file': 'lib/main.dart',
          'line': 19,
          'source': 'ids.TestIds.loginSubmit',
        },
      ]);
      expect(ids['item_apple']!['keys'], [
        {
          'file': 'lib/widgets/settings.dart',
          'line': 31,
          'source': r"Key('item_${item.name}')",
        },
      ]);
      final diagnostics = doc['diagnostics']! as List;
      expect([for (final d in diagnostics) (d as Map)['line']], [5, 9, 13]);
      expect((diagnostics.first as Map)['file'], 'e2e/test_ids.yaml');
    });

    test('--fatal-unused makes unused identifiers fail', () async {
      final (code, doc) = await _json([
        'ids',
        '--check',
        '--fatal-unused',
      ], _fixture);
      expect(code, 1);
      expect(doc['ok'], isFalse);
      expect(doc['summary'], {'errors': 0, 'warnings': 3, 'files': null});
    });
  });

  group('a project', () {
    late Directory dir;
    const en = EnMessages();

    void write(String path, String content) {
      final file = File(p.join(dir.path, p.joinAll(path.split('/'))));
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(content);
    }

    setUp(() {
      dir = Directory.systemTemp.createTempSync('scenario_patrol_ids_');
      write('scenario_patrol.yaml', 'messages:\n  locale: en\n');
      write('e2e/test_ids.yaml', '''
home:
  home_title: Title
  home_menu: Menu
''');
      Directory(p.join(dir.path, 'e2e', 'scenarios')).createSync();
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('a key built from data leaves the rest unchecked, '
        'and --fatal-unused passes', () async {
      write('lib/home.dart', '''
import 'package:flutter/widgets.dart';

// An unrelated constant of the same name must not stand for testId.
const testId = 'home_title';

class Tagged extends StatelessWidget {
  const Tagged({super.key, required this.testId});
  final String testId;
  @override
  Widget build(BuildContext context) => SizedBox(key: Key(testId));
}

class Other extends StatelessWidget {
  const Other(this.data, {super.key});
  final Map<String, String> data;
  @override
  Widget build(BuildContext context) => SizedBox(key: ValueKey(widget.data['id']));
}
''');
      final (code, doc) = await _json([
        'ids',
        '--check',
        '--fatal-unused',
      ], dir.path);
      expect(code, 0);
      expect(doc['diagnostics'], isEmpty);
      expect(_usage(doc), {'home_title': 'unknown', 'home_menu': 'unknown'});
    });

    test('a directory that is not there is an error, not "unused"', () async {
      final run = await _run(['ids', '--check'], dir.path);
      expect(run.code, 1);
      expect(run.err, contains(en.idsDirMissing('lib')));
      expect(run.out, isNot(contains('✗')));
      final (code, doc) = await _json(['ids', '--check'], dir.path);
      expect(code, 1);
      expect(_usage(doc).values, everyElement(isNull));
    });

    test('--dir searches the directories given', () async {
      write('lib/main.dart', "final a = Key('home_title');\n");
      write('packages/ui/lib/menu.dart', "final b = Key('home_menu');\n");
      var (code, doc) = await _json(['ids', '--check'], dir.path);
      expect(_usage(doc), {'home_title': 'used', 'home_menu': 'unused'});
      (code, doc) = await _json([
        'ids',
        '--check',
        '--dir',
        'lib',
        '--dir',
        'packages/ui/lib',
      ], dir.path);
      expect(code, 0);
      expect((doc['result']! as Map)['dirs'], ['lib', 'packages/ui/lib']);
      expect(_usage(doc), {'home_title': 'used', 'home_menu': 'used'});
    });

    test('options that need --check are usage errors', () async {
      expect((await _run(['ids', '--fatal-unused'], dir.path)).code, 64);
      expect((await _run(['ids', '--dir', 'src'], dir.path)).code, 64);
    });

    test('an empty catalog', () async {
      write('e2e/test_ids.yaml', '# nothing yet\n');
      final run = await _run(['ids'], dir.path);
      expect(run.code, 0);
      expect(run.out, '${en.idsEmpty('e2e/test_ids.yaml')}\n');
    });

    test('only problems of the catalog and the configuration are '
        'reported', () async {
      write('e2e/test_ids.yaml', 'home:\n  Bad: x\n  home_menu: Menu\n');
      write('e2e/scenarios/a.yaml', 'feature: A\nscenarios: oops\n');
      final (code, doc) = await _json(['ids'], dir.path);
      expect(code, 0);
      final diagnostics = doc['diagnostics']! as List;
      expect(diagnostics, hasLength(1));
      expect((diagnostics.single as Map)['file'], 'e2e/test_ids.yaml');
      expect(_usage(doc).keys, ['home_menu']);
    });
  });

  group('scanKeys', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('scenario_patrol_'));
    tearDown(() => dir.deleteSync(recursive: true));

    final catalog = IdCatalog('e2e/test_ids.yaml', [
      for (final name in [
        'a_one',
        'a_two',
        'b_one',
        'c_one',
        'd_one',
        'e_one',
        'f_one',
        'g_one',
        'h_one',
      ])
        IdEntry(name, '', 'x', 'e2e/test_ids.yaml:1'),
    ]);

    Map<String, IdUsage> usage(String code) {
      File(p.join(dir.path, 'lib', 'a.dart'))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(code);
      final scan = scanKeys(dir.path, ['lib'], catalog);
      return {for (final c in checkIds(catalog, scan)) c.entry.name: c.usage};
    }

    test('values the syntax tells', () {
      final found = usage(r'''
import 'consts.dart' as c;

abstract final class Ids {
  static const b = 'b_one';
}

const d = 'd_' 'one';

Widget build(bool flag, String? name) => Column(children: [
  SizedBox(key: Key(flag ? 'a_one' : 'a_two')),
  SizedBox(key: ValueKey(Ids.b)),
  SizedBox(key: Key(name ?? 'c_one')),
  SizedBox(key: Key(d)),
  SizedBox(key: Key(c.Ids.e)),
  ...List.generate(3, (i) => SizedBox(key: ValueKey(i))),
  SizedBox(key: Key('f_$i')),
]);

// A syntax error does not hide what comes before it.
void broken( {
''');
      expect(found, {
        'a_one': IdUsage.used,
        'a_two': IdUsage.used,
        'b_one': IdUsage.used,
        'c_one': IdUsage.used,
        'd_one': IdUsage.used,
        // `c.Ids.e` is not declared in the app: any string.
        'e_one': IdUsage.unknown,
        'f_one': IdUsage.unknown,
        'g_one': IdUsage.unknown,
        'h_one': IdUsage.unknown,
      });
    });

    test('keys that cannot be strings are left out', () {
      final found = usage(r'''
class Item {}
Widget build(List<Item> items, int count) => Column(children: [
  for (final Item item in items) SizedBox(key: ValueKey(item)),
  SizedBox(key: ValueKey(count)),
  SizedBox(key: ValueKey<int>(1)),
  SizedBox(key: ValueKey(Item())),
  SizedBox(key: GlobalKey()),
  SizedBox(key: ObjectKey('a_one')),
  ListView.separated(
    itemBuilder: (context, index) => SizedBox(key: ValueKey(index)),
    separatorBuilder: (context, index) => SizedBox(key: ValueKey(index)),
    itemCount: count,
  ),
]);
''');
      expect(found.values, everyElement(IdUsage.unused));
    });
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
