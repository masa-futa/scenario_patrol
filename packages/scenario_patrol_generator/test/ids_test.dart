// `ids` and `ids --check` (#58): the catalog listing, and which identifiers
// the app's code never gives a widget as its key.
//
// test/fixtures/ids_check is an app that uses its keys in every way the
// check knows about; its text output is compared with ids_check.txt
// (Japanese) and ids_check.en.txt (English) next to its YAML. Run with UPDATE_GOLDENS=1 to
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
        final golden = File(p.join(_fixture, 'ids_check$suffix.txt'));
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

    test('a key type other than String is not what a scenario finds', () async {
      write('lib/main.dart', '''
final a = ValueKey<Object>('home_title');
final b = ValueKey<String?>('home_title');
final c = ValueKey<String>('home_menu');
''');
      final (_, doc) = await _json(['ids', '--check'], dir.path);
      expect(_usage(doc), {'home_title': 'unused', 'home_menu': 'used'});
    });

    test('names are looked up as Dart does, and a value that can change is '
        'not known', () async {
      write('pubspec.yaml', 'name: shop\n');
      // Another library's private constant is not the `_id` used here, and
      // this library's `_id` can change.
      write('lib/a.dart', '''
var _id = 'x';
final a = Key(_id);
void change(String id) => _id = id;
''');
      write('lib/b.dart', "const _id = 'home_title';\n");
      var (_, doc) = await _json(['ids', '--check'], dir.path);
      expect(_usage(doc), {'home_title': 'unknown', 'home_menu': 'unknown'});

      // A public constant counts only from a file that imports it, and a
      // part shares its library's private names.
      write('lib/a.dart', '''
import 'package:shop/consts.dart';
import 'other.dart' as other;
part 'a_part.dart';
final a = Key(title);
final b = Key(other.menu);
''');
      write('lib/a_part.dart', '''
part of 'a.dart';
const _menu = 'home_menu';
final c = Key(_menu);
''');
      write('lib/consts.dart', "const title = 'home_title';\n");
      write('lib/other.dart', "const menu = 'home_menu';\n");
      write('lib/b.dart', "const unrelated = 'home_menu';\n");
      (_, doc) = await _json(['ids', '--check'], dir.path);
      expect(_usage(doc), {'home_title': 'used', 'home_menu': 'used'});

      // Not imported: `title` might be from any package.
      write('lib/a.dart', 'final a = Key(title);\n');
      write('lib/a_part.dart', '');
      (_, doc) = await _json(['ids', '--check'], dir.path);
      expect(_usage(doc), {'home_title': 'unknown', 'home_menu': 'unknown'});
    });

    test('a conditional import may be any of its files', () async {
      write('lib/a.dart', '''
import 'ids_web.dart' if (dart.library.io) 'ids_io.dart';
final a = Key(id);
''');
      write('lib/ids_web.dart', "const id = 'home_title';\n");
      write('lib/ids_io.dart', "const id = 'home_menu';\n");
      var (_, doc) = await _json(['ids', '--check'], dir.path);
      expect(_usage(doc), {'home_title': 'used', 'home_menu': 'used'});

      // A file of another package might give it any value.
      write('lib/a.dart', '''
import 'ids_web.dart' if (dart.library.io) 'package:other/ids.dart';
final a = Key(id);
''');
      (_, doc) = await _json(['ids', '--check'], dir.path);
      expect(_usage(doc), {'home_title': 'used', 'home_menu': 'unknown'});
    });

    test('a parameter hides an import prefix of the same name', () async {
      write('lib/a.dart', '''
import 'consts.dart' as data;
class Model { Model(this.id); final String id; }
Widget a(Model data) => SizedBox(key: Key(data.id));
final b = Key(data.menu);
''');
      write('lib/consts.dart', '''
const id = 'home_title';
const menu = 'home_menu';
''');
      final (_, doc) = await _json(['ids', '--check'], dir.path);
      expect(_usage(doc), {'home_title': 'unknown', 'home_menu': 'used'});
    });

    test(
      'a pubspec.yaml that cannot be read does not stop the check',
      () async {
        write('lib/a.dart', '''
import 'package:shop/consts.dart';
final a = Key(title);
''');
        write('lib/consts.dart', "const title = 'home_title';\n");
        final pubspec = p.join(dir.path, 'pubspec.yaml');
        write('pubspec.yaml', 'name: shop\n');
        if (_lock(pubspec)) return;
        final (code, doc) = await _json(['ids', '--check'], dir.path);
        expect(code, 0);
        // The package import is not followed: `title` might be anything.
        expect(_usage(doc), {'home_title': 'unknown', 'home_menu': 'unknown'});
      },
      testOn: '!windows',
    );

    group('what cannot be made sure of is never unused:', () {
      Future<Map<String, Object?>> check(String code) async {
        write('lib/main.dart', code);
        final (_, doc) = await _json(['ids', '--check'], dir.path);
        return _usage(doc);
      }

      test('Key.new is the unnamed constructor', () async {
        expect(
          await check('''
final a = Key.new('home_title');
const b = ValueKey<String>.new('home_menu');
'''),
          {'home_title': 'used', 'home_menu': 'used'},
        );
        // `const Key.new(...)` reads as a type named `Key.new`.
        expect(await check("const c = Key.new('home_menu');\n"), {
          'home_title': 'unused',
          'home_menu': 'used',
        });
      });

      test("String's own constructors", () async {
        expect(
          await check('''
final a = Key(const String.fromEnvironment('ID', defaultValue: 'x'));
'''),
          {'home_title': 'unknown', 'home_menu': 'unknown'},
        );
      });

      test('a type the app does not declare as a class', () async {
        expect(
          await check('''
typedef ScreenId = String;
Widget a(ScreenId id) => SizedBox(key: Key(id));
'''),
          {'home_title': 'unknown', 'home_menu': 'unknown'},
        );
        // An enum of the app is never a string.
        expect(
          await check('''
enum Screen { home }
Widget a(Screen s) => SizedBox(key: ValueKey(s));
const c = ValueKey<Screen>(Screen.home);
'''),
          {'home_title': 'unused', 'home_menu': 'unused'},
        );
      });

      test('a pattern variable hides a constant of the same name', () async {
        expect(
          await check('''
const id = 'home_title';
Widget a(Object v) => switch (v) {
  final String id => SizedBox(key: Key(id)),
  _ => const SizedBox(),
};
'''),
          {'home_title': 'unknown', 'home_menu': 'unknown'},
        );
      });

      test('+ after a value that may not be a string', () async {
        expect(
          await check(r'''
Widget a(bool f) => SizedBox(key: Key((f ? 'other_' : 1) + 'x'));
'''),
          {'home_title': 'unknown', 'home_menu': 'unknown'},
        );
      });

      test('show and hide decide what a prefix gives', () async {
        write('lib/a.dart', "const id = 'home_title';\n");
        write('lib/b.dart', "const id = 'home_menu';\n");
        expect(
          await check('''
import 'a.dart' as data hide id;
import 'b.dart' as data;
final k = Key(data.id);
'''),
          {'home_title': 'unused', 'home_menu': 'used'},
        );
        expect(
          await check('''
import 'a.dart' as data show id;
final k = Key(data.id);
'''),
          {'home_title': 'used', 'home_menu': 'unused'},
        );
      });
    });

    // Each improvement of #82 comes with the case next to it that must
    // stay "could not check".
    group('followed further (#82):', () {
      Future<Map<String, Object?>> check(String code) async {
        write('lib/main.dart', code);
        final (_, doc) = await _json(['ids', '--check'], dir.path);
        return _usage(doc);
      }

      test('a type alias stands for its type', () async {
        expect(
          await check('''
typedef Count = int;
Widget a(Count n) => SizedBox(key: ValueKey(n));
const b = ValueKey<Count>(1);
'''),
          {'home_title': 'unused', 'home_menu': 'unused'},
        );
        // An alias of String, or of an alias of String, may be any text;
        // an alias of Object makes `ValueKey<Id>` another type.
        expect(
          await check('''
typedef ScreenId = String;
typedef Id = ScreenId;
typedef Any = Object;
Widget a(Id id) => SizedBox(key: ValueKey(id));
const b = ValueKey<Any>('home_menu');
const c = ValueKey<ScreenId>('home_title');
'''),
          {'home_title': 'used', 'home_menu': 'unknown'},
        );
      });

      test('an enum value is not a string', () async {
        expect(
          await check('''
enum Screen { home, menu }
final a = ValueKey(Screen.home);
'''),
          {'home_title': 'unused', 'home_menu': 'unused'},
        );
        // A static getter of a class may be any text.
        expect(
          await check('''
class Screen { static String get home => readId(); }
final a = ValueKey(Screen.home);
'''),
          {'home_title': 'unknown', 'home_menu': 'unknown'},
        );
      });

      test('a name exported by another file is followed', () async {
        write('lib/consts.dart', '''
const title = 'home_title';
const menu = 'home_menu';
''');
        write('lib/ids.dart', '''
export 'consts.dart' hide menu;
part 'ids_part.dart';
''');
        write('lib/ids_part.dart', '''
part of 'ids.dart';
const other = 'home_menu';
''');
        expect(
          await check('''
import 'ids.dart';
final a = Key(title);
'''),
          {'home_title': 'used', 'home_menu': 'unused'},
        );
        // Hidden by the export, or exported from a file that was not read
        // by a conditional export: not known.
        expect(
          await check('''
import 'ids.dart';
final a = Key(menu);
'''),
          {'home_title': 'unknown', 'home_menu': 'unknown'},
        );
        write(
          'lib/ids.dart',
          "export 'consts.dart' if (dart.library.io) 'package:x/ids.dart';\n",
        );
        expect(
          await check('''
import 'ids.dart';
final a = Key(title);
'''),
          {'home_title': 'used', 'home_menu': 'unknown'},
        );
        // A part's declarations come with its library.
        write('lib/ids.dart', "part 'ids_part.dart';\n");
        expect(
          await check('''
import 'ids.dart';
final a = Key(other);
'''),
          {'home_title': 'unused', 'home_menu': 'used'},
        );
      });

      test(
        'pattern and catch variables of a type that is not a string',
        () async {
          expect(
            await check('''
const id = 'home_title';
Widget a(Object v) => switch (v) {
  final int id when id > 0 => SizedBox(key: ValueKey(id)),
  (final int id, _) => SizedBox(key: ValueKey(id)),
  _ => SizedBox(key: ValueKey(id)),
};
Widget b(Object v) {
  if (v case final int id) return SizedBox(key: ValueKey(id));
  final (int n, _) = (1, 2);
  try {
    return SizedBox(key: ValueKey(n));
  } on Exception catch (id, stack) {
    return Column(children: [
      SizedBox(key: ValueKey(id)),
      SizedBox(key: ValueKey(stack)),
    ]);
  }
}
'''),
            {'home_title': 'used', 'home_menu': 'unused'},
          );
          // A string, a value without a type, or anything thrown: any text.
          // A shared `switch` body that not every case declares it in is
          // any text too, and the `else` of an `if case` sees the constant.
          expect(
            await check('''
const menu = 'home_menu';
Widget a(Object v) {
  switch (v) {
    case final String s:
      return SizedBox(key: ValueKey(s));
    case (final int menu, _):
    case (_, final String menu):
      return SizedBox(key: ValueKey(menu));
  }
  if (v case final int menu) {
    return SizedBox(key: ValueKey(menu));
  } else {
    return SizedBox(key: ValueKey(menu));
  }
}
'''),
            {'home_title': 'unknown', 'home_menu': 'used'},
          );
          expect(
            await check('''
Widget a(Object v) {
  try {
    return const SizedBox();
  } catch (e) {
    return SizedBox(key: ValueKey(e));
  }
}
'''),
            {'home_title': 'unknown', 'home_menu': 'unknown'},
          );
          // The pattern variable hides a local of the same name around it.
          expect(
            await check('''
Widget a(Object v) {
  final int id = 1;
  return switch (v) {
    final String id => SizedBox(key: Key(id)),
    _ => SizedBox(key: ValueKey(id)),
  };
}
'''),
            {'home_title': 'unknown', 'home_menu': 'unknown'},
          );
        },
      );

      // Following a field through the calls of its constructors needs the
      // types the analyzer's element model gives (#82).
      test('a field is not followed', () async {
        for (final code in [
          '''
class Ids { final title = 'home_title'; }
Widget a(Ids ids) => SizedBox(key: Key(ids.title));
''',
          '''
class Ids {
  final title = 'home_title';
  Widget build() => SizedBox(key: Key(this.title));
}
''',
          '''
class Tile extends StatelessWidget {
  const Tile(this.id);
  final String id;
  Widget build(BuildContext context) => SizedBox(key: Key(id));
}
final a = Tile('other');
''',
          '''
class Tile extends StatefulWidget {
  const Tile(this.id);
  final String id;
  State<Tile> createState() => _TileState();
}
class _TileState extends State<Tile> {
  Widget build(BuildContext context) => SizedBox(key: Key(widget.id));
}
final a = Tile('other');
''',
        ]) {
          expect(await check(code), {
            'home_title': 'unknown',
            'home_menu': 'unknown',
          }, reason: code);
        }
        // A field of the class whose type is not a string is not a key.
        expect(
          await check('''
class Item {
  final int n = 1;
  Widget build() => SizedBox(key: ValueKey(n));
}
'''),
          {'home_title': 'unused', 'home_menu': 'unused'},
        );
      });

      test('the key type from the declared type', () async {
        expect(
          await check('''
final ValueKey<Object> a = ValueKey('home_title');
final ValueKey c = ValueKey('home_title');
ValueKey<String?> b(bool f) => f ? ValueKey('home_menu') : (ValueKey('home_menu'));
'''),
          {'home_title': 'unused', 'home_menu': 'unused'},
        );
        // `Key`, a type that does not fix the type argument, and an
        // `async` function's return type leave it a `ValueKey<String>`.
        expect(
          await check('''
final ValueKey<Object> a = Key('home_title');
final LocalKey b = ValueKey('home_menu');
Future<ValueKey<Object>> c() async => ValueKey('home_menu');
'''),
          {'home_title': 'used', 'home_menu': 'used'},
        );
      });

      test('a getter of the class hides a constant of the same name', () async {
        // Members declared in the class come before the library's names;
        // the value of a getter is not known.
        expect(
          await check('''
const title = 'other';
class A extends StatelessWidget {
  String get title => readId();
  Widget build(BuildContext context) => SizedBox(key: Key(title));
}
'''),
          {'home_title': 'unknown', 'home_menu': 'unknown'},
        );
        // A conditional import is any of its files; `hide` leaves one out.
        write('lib/a.dart', "const id = 'home_title';\n");
        write('lib/b.dart', "const id = 'home_menu';\n");
        expect(
          await check('''
import 'a.dart' if (dart.library.io) 'b.dart';
final k = Key(id);
'''),
          {'home_title': 'used', 'home_menu': 'used'},
        );
        expect(
          await check('''
import 'a.dart' hide id;
import 'b.dart';
final k = Key(id);
'''),
          {'home_title': 'unused', 'home_menu': 'used'},
        );
      });

      test('a var that is never assigned keeps its value', () async {
        expect(
          await check('''
var _title = 'home_title';
class Ids {
  static var _menu = 'other';
  Widget a() => SizedBox(key: Key(_menu));
}
Widget a() {
  var menu = 'other';
  return Column(children: [
    SizedBox(key: Key(_title)),
    SizedBox(key: Key(menu)),
  ]);
}
'''),
          {'home_title': 'used', 'home_menu': 'unused'},
        );
        // Assigned anywhere in its scope (in a closure, with `+=`, `++` or
        // a pattern), or public, it is not known.
        for (final code in [
          '''
Widget a() {
  var title = 'home_';
  void change() => title = readId();
  return SizedBox(key: Key(title));
}
''',
          '''
Widget a() {
  var title = 'home_';
  title += readId();
  return SizedBox(key: Key(title));
}
''',
          '''
var _title = 'home_';
Widget a() => SizedBox(key: Key(_title));
void change() => _title = readId();
''',
          '''
Widget a() {
  var title = 'home_';
  (title, _) = (readId(), 1);
  return SizedBox(key: Key(title));
}
''',
          '''
var title = 'home_';
final k = Key(title);
''',
          '''
class Ids {
  static var _title = 'home_';
  static void change() => _title = readId();
  Widget a() => SizedBox(key: Key(_title));
}
''',
        ]) {
          expect(await check(code), {
            'home_title': 'unknown',
            'home_menu': 'unknown',
          }, reason: code);
        }
      });
    });

    // Programs where a key with `home_title` exists at run time: none may
    // make it unused. Each was a false "unused" found in review.
    test('what Dart does that the lookup must not miss', () async {
      const cases = <String, Map<String, String>>{
        // `for (id in ...)` assigns `id`.
        'for-in over a var': {
          'lib/main.dart': '''
Widget f() {
  var id = 'other';
  for (id in ['home_title']) { return SizedBox(key: Key(id)); }
  return SizedBox();
}
''',
        },
        'for-in over a private top-level var': {
          'lib/main.dart': '''
var _id = 'other';
void load() { for (_id in ['home_title']) {} }
final k = Key(_id);
''',
        },
        'a static getter hiding an imported enum value': {
          'lib/a.dart': 'enum Screen { home }\n',
          'lib/main.dart': '''
import 'a.dart';
class Screen { static String get home => 'home_title'; }
final k = ValueKey(Screen.home);
''',
        },
        'a top-level getter hiding an imported constant': {
          'lib/a.dart': "const id = 'other';\n",
          'lib/main.dart': '''
import 'a.dart';
String get id => 'home_title';
final k = Key(id);
''',
        },
        // `Item` here is the type parameter, not the class.
        'a type parameter named like a class': {
          'lib/main.dart': '''
class Item {}
class Cell<Item> {
  const Cell(this.value);
  final Item value;
  Widget build() => SizedBox(key: ValueKey(value));
}
final c = Cell<String>('home_title');
''',
        },
        // The list a for-in loops over does not see its variable.
        'a for-in variable in its own iterable': {
          'lib/main.dart': '''
const id = 'home_title';
final l = [for (final Widget id in [SizedBox(key: Key(id))]) id];
''',
        },
        // `_` does not bind in newer Dart, and does in older.
        'a wildcard parameter': {
          'lib/main.dart': '''
const _ = 'home_title';
final f = (BuildContext _) => SizedBox(key: Key(_));
''',
        },
        'key: .new(...)': {
          'lib/main.dart': "final w = SizedBox(key: .new('home_title'));\n",
        },
      };
      for (final MapEntry(key: name, value: files) in cases.entries) {
        final lib = Directory(p.join(dir.path, 'lib'));
        if (lib.existsSync()) lib.deleteSync(recursive: true);
        files.forEach(write);
        final (_, doc) = await _json(['ids', '--check'], dir.path);
        expect(_usage(doc)['home_title'], isNot('unused'), reason: name);
      }
      // A dot shorthand given as a key is any text unless it is
      // `.new('...')` with a string written in full.
      write('lib/main.dart', '''
final a = SizedBox(key: .new('home_title'));
final b = SizedBox(key: .new('home_' 'menu'));
''');
      final (_, doc) = await _json(['ids', '--check'], dir.path);
      expect(_usage(doc), {'home_title': 'used', 'home_menu': 'unknown'});
    });

    // What the parser cannot see (another library, a directory not read,
    // a form of call it does not know) leaves the value unknown.
    group('only what was read settles a value (#85):', () {
      Future<Map<String, Object?>> check([List<String> dirs = const []]) async {
        final (_, doc) = await _json([
          'ids',
          '--check',
          for (final d in dirs) ...['--dir', d],
        ], dir.path);
        return _usage(doc);
      }

      test('a type alias counts only where it is seen', () async {
        write('lib/other.dart', '''
typedef String = int;
typedef Count = int;
''');
        write('lib/main.dart', '''
Widget a(String id) => SizedBox(key: Key(id));
Widget b(Count n) => SizedBox(key: ValueKey(n));
''');
        expect(await check(), {
          'home_title': 'unknown',
          'home_menu': 'unknown',
        });
        // Imported, the aliases are `int`, also with a prefix.
        write('lib/main.dart', '''
import 'other.dart';
import 'other.dart' as o;
Widget a(String id) => SizedBox(key: Key(id));
Widget b(o.Count n) => SizedBox(key: ValueKey(n));
''');
        expect(await check(), {'home_title': 'unused', 'home_menu': 'unused'});
      });

      test('a value the parser had to make up is not known', () async {
        write('lib/main.dart', '''
const id = 'home_' + ;
final k = Key(id);
''');
        expect(await check(), {
          'home_title': 'unknown',
          'home_menu': 'unknown',
        });
      });

      test('a type of a library not read is not Dart\'s own', () async {
        // `alias.Object` may be any type, `String` too.
        write('lib/main.dart', '''
import 'package:other/other.dart' as alias;
final a = ValueKey<alias.Object>('home_title');
Widget b(alias.Locale id) => SizedBox(key: ValueKey(id));
final c = ValueKey<alias.Object?>('home_menu');
''');
        expect(await check(), {'home_title': 'used', 'home_menu': 'unknown'});
        // Without a prefix, it is Dart's own.
        write('lib/main.dart', '''
final a = ValueKey<Object>('home_title');
Widget b(Locale id) => SizedBox(key: ValueKey(id));
''');
        expect(await check(), {'home_title': 'unused', 'home_menu': 'unused'});
      });

      test('a dot shorthand .new(...) may be a key anywhere', () async {
        write('lib/main.dart', '''
final Key a = .new('home_title');
Widget b(bool f) => SizedBox(key: f ? .new('home_menu') : null);
''');
        expect(await check(), {'home_title': 'used', 'home_menu': 'used'});
        // Another value is any text; a number, a named argument or two
        // arguments are not a key.
        write('lib/main.dart', '''
final Key a = .new(readId());
''');
        expect(await check(), {
          'home_title': 'unknown',
          'home_menu': 'unknown',
        });
        write('lib/main.dart', '''
final Thing a = .new(1);
final Thing b = .new(id: 'home_title');
final Thing c = .new('home_title', 'home_menu');
final EdgeInsets d = .all(8);
''');
        expect(await check(), {'home_title': 'unused', 'home_menu': 'unused'});
      });

      // A name is settled only if nothing that was not read can give it
      // instead in the library's scope.
      test('an import not read may give any name it shows', () async {
        const locale = 'Widget b(Locale id) => SizedBox(key: ValueKey(id));\n';
        for (final import in [
          "import 'package:other/other.dart' show Locale;",
          "import 'package:other/other.dart';",
        ]) {
          write('lib/main.dart', '$import\n$locale');
          expect(await check(), {
            'home_title': 'unknown',
            'home_menu': 'unknown',
          }, reason: import);
        }
        // Flutter's and Dart's own libraries give Flutter's `Locale`; an
        // import that shows other names or hides it gives nothing.
        for (final import in [
          "import 'package:flutter/material.dart';",
          "import 'package:other/other.dart' show Thing;",
          "import 'package:other/other.dart' hide Locale;",
        ]) {
          write('lib/main.dart', '$import\n$locale');
          expect(await check(), {
            'home_title': 'unused',
            'home_menu': 'unused',
          }, reason: import);
        }
        // `Locale` is declared in `dart:ui`, which loses to a library's
        // own `Locale`: Flutter's import does not settle it when another
        // library that was not read may give it.
        write('lib/main.dart', '''
import 'package:flutter/material.dart';
import 'package:other/other.dart';
$locale''');
        expect(await check(), {
          'home_title': 'unknown',
          'home_menu': 'unknown',
        });
        // A name a file read gives is settled even then: two imported
        // declarations of a name used are a compile error.
        write('lib/ids.dart', '''
const title = 'home_title';
abstract final class Ids { static const menu = 'other'; }
''');
        write('lib/main.dart', '''
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'ids.dart';
final a = Key(title);
final b = ValueKey(Ids.menu);
''');
        expect(await check(), {'home_title': 'used', 'home_menu': 'unused'});
        // Unless a conditional import may take a file that was not read
        // instead.
        write('lib/main.dart', '''
import 'ids.dart' if (dart.library.io) 'package:other/ids.dart';
final a = Key(title);
''');
        expect(await check(), {'home_title': 'used', 'home_menu': 'unknown'});
        // The identifier constants scenario_patrol wrote are read for the
        // names they give, though not searched for keys.
        write('lib/test_ids.g.dart', '''
// GENERATED by scenario_patrol
abstract final class TestIds {
  static const homeTitle = ValueKey('home_title');
}
''');
        write('lib/main.dart', '''
import 'package:flutter/material.dart';
import 'test_ids.g.dart';
import 'ids.dart';
final k = Key(title);
''');
        expect(await check(), {'home_title': 'used', 'home_menu': 'unused'});
      });

      test('each file of a conditional import stands alone', () async {
        // `native.dart` has a part that was not read, which may declare
        // `Screen` with a value; `fallback.dart` giving an enum does not
        // settle it.
        write('lib/fallback.dart', 'enum Screen { home }\n');
        write('lib/native.dart', "part 'native.g.dart';\n");
        write('lib/main.dart', '''
import 'fallback.dart' if (dart.library.io) 'native.dart';
final k = ValueKey(Screen.home);
''');
        expect(await check(), {
          'home_title': 'unknown',
          'home_menu': 'unknown',
        });
        // Both files read in full: each gives its own `Screen`.
        write('lib/native.g.dart', '''
part of 'native.dart';
abstract final class Screen { static const home = 'home_title'; }
''');
        expect(await check(), {'home_title': 'used', 'home_menu': 'unused'});
        write('lib/native.g.dart', '''
part of 'native.dart';
enum Screen { home }
''');
        expect(await check(), {'home_title': 'unused', 'home_menu': 'unused'});
      });

      test('a part not read may declare the name', () async {
        write('lib/consts.dart', "const id = 'home_title';\n");
        write('lib/ids.dart', "export 'consts.dart';\n");
        write('lib/main.dart', '''
import 'ids.dart';
part 'main.g.dart';
final k = Key(id);
''');
        expect(await check(), {
          'home_title': 'unknown',
          'home_menu': 'unknown',
        });
        // Also a part of the library that exports it.
        write('lib/main.dart', '''
import 'ids.dart';
final k = Key(id);
''');
        write('lib/ids.dart', "export 'consts.dart';\npart 'ids.g.dart';\n");
        expect(await check(), {
          'home_title': 'unknown',
          'home_menu': 'unknown',
        });
        // Read, and without the name: the exported value.
        write('lib/ids.g.dart', "part of 'ids.dart';\nconst other = 1;\n");
        expect(await check(), {'home_title': 'used', 'home_menu': 'unused'});
      });

      test("the library's own getter hides an imported enum", () async {
        write('lib/a.dart', 'enum Screen { home }\n');
        write('lib/main.dart', '''
import 'a.dart';
Object get Screen => readScreen();
final k = ValueKey(Screen.home);
''');
        expect(await check(), {
          'home_title': 'unknown',
          'home_menu': 'unknown',
        });
        write('lib/main.dart', '''
import 'a.dart';
final k = ValueKey(Screen.home);
''');
        expect(await check(), {'home_title': 'unused', 'home_menu': 'unused'});
      });

      test('a comma in type arguments does not split .new(...)', () async {
        for (final code in [
          "final Key k = .new(make<int, String>('x'));\n",
          'final Key k = .new(a < b, c > d);\n',
        ]) {
          write('lib/main.dart', code);
          expect(await check(), {
            'home_title': 'unknown',
            'home_menu': 'unknown',
          }, reason: code);
        }
        write('lib/main.dart', 'final Thing k = .new(a, b);\n');
        expect(await check(), {'home_title': 'unused', 'home_menu': 'unused'});
      });

      test("a library's own name hides one it exports", () async {
        write('lib/consts.dart', "const title = 'home_title';\n");
        write('lib/ids.dart', '''
export 'consts.dart';
const title = 'home_menu';
''');
        write('lib/main.dart', '''
import 'ids.dart';
final a = Key(title);
''');
        expect(await check(), {'home_title': 'unused', 'home_menu': 'used'});
      });
    });

    test('+ joins texts only when the left side is a string', () async {
      write('lib/main.dart', r'''
class Builder {}
Widget a(Builder b, String s) => SizedBox(key: Key(b + '_menu'));
''');
      var (_, doc) = await _json(['ids', '--check'], dir.path);
      expect(_usage(doc), {'home_title': 'unknown', 'home_menu': 'unknown'});
      write('lib/main.dart', r'''
Widget a(String s) => SizedBox(key: Key('home_' + s));
Widget b(int i) => SizedBox(key: ValueKey(1 + i));
''');
      (_, doc) = await _json(['ids', '--check'], dir.path);
      expect(_usage(doc), {'home_title': 'unknown', 'home_menu': 'unknown'});
      write('lib/main.dart', r'''
Widget a(String s) => SizedBox(key: Key('other_' + s));
''');
      (_, doc) = await _json(['ids', '--check'], dir.path);
      expect(_usage(doc), {'home_title': 'unused', 'home_menu': 'unused'});
    });

    test('a long chain of constants that branch stays fast', () async {
      final lines = [
        "const s0 = 'home_';",
        'const f = bool.fromEnvironment("f");',
      ];
      for (var i = 1; i <= 60; i++) {
        lines.add("final s$i = f ? s${i - 1} + 'a' : s${i - 1} + 'b';");
      }
      lines.add('final k = Key(s60);');
      write('lib/main.dart', lines.join('\n'));
      final watch = Stopwatch()..start();
      final (code, doc) = await _json(['ids', '--check'], dir.path);
      expect(watch.elapsed, lessThan(const Duration(seconds: 10)));
      expect(code, 0);
      expect(_usage(doc), {'home_title': 'unknown', 'home_menu': 'unknown'});
    });

    test('--dir takes a path with a comma as it is', () async {
      write('app,v2/lib/main.dart', "final a = Key('home_title');\n");
      final (code, doc) = await _json([
        'ids',
        '--check',
        '--dir',
        'app,v2/lib',
      ], dir.path);
      expect(code, 0);
      expect((doc['result']! as Map)['dirs'], ['app,v2/lib']);
      expect(_usage(doc)['home_title'], 'used');
    });

    test('a folder that cannot be listed leaves the rest unchecked', () async {
      write('lib/main.dart', "final a = Key('home_title');\n");
      write('lib/private/b.dart', "final b = Key('home_menu');\n");
      final private = p.join(dir.path, 'lib', 'private');
      if (_lock(private)) return;
      final (code, doc) = await _json([
        'ids',
        '--check',
        '--fatal-unused',
      ], dir.path);
      expect(code, 0);
      expect(_usage(doc), {'home_title': 'used', 'home_menu': 'unknown'});
      final diagnostics = doc['diagnostics']! as List;
      expect(
        [for (final d in diagnostics) (d as Map)['file']],
        ['lib/private'],
      );
    }, testOn: '!windows');

    test(
      'scenario folders that cannot be listed still give the catalog',
      () async {
        write('lib/main.dart', "final a = Key('home_title');\n");
        write('e2e/scenarios/locked/a.yaml', 'feature: A\n');
        final locked = p.join(dir.path, 'e2e', 'scenarios', 'locked');
        if (_lock(locked)) return;
        final (code, doc) = await _json(['ids', '--check'], dir.path);
        expect(code, 0);
        expect(_usage(doc), {'home_title': 'used', 'home_menu': 'unused'});
        final ids = (doc['result']! as Map)['identifiers'] as List;
        expect([for (final id in ids) (id as Map)['scenarios']], [null, null]);
        final diagnostics = doc['diagnostics']! as List;
        expect((diagnostics.first as Map)['file'], 'e2e/scenarios/locked');
        final run = await _run(['ids'], dir.path);
        expect(run.code, 0);
        expect(run.out, isNot(contains(en.idsNoScenario)));
      },
      testOn: '!windows',
    );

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

    test('a directory gone before it is read is not checked', () {
      final scan = scanKeys(dir.path, ['gone'], catalog);
      expect(scan.unreadable.keys, ['gone']);
      expect(
        checkIds(catalog, scan).map((c) => c.usage),
        everyElement(IdUsage.unknown),
      );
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

/// Takes every permission from [path] until the test ends. Returns true,
/// with the test marked skipped, when it can still be read (root, and some
/// file systems, read it anyway): nothing to test then.
bool _lock(String path) {
  final isDirectory = FileSystemEntity.isDirectorySync(path);
  Process.runSync('chmod', ['000', path]);
  addTearDown(
    () => Process.runSync('chmod', [isDirectory ? '755' : '644', path]),
  );
  try {
    isDirectory ? Directory(path).listSync() : File(path).readAsStringSync();
  } on FileSystemException {
    return false;
  }
  markTestSkipped('$path can still be read after chmod 000');
  return true;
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
