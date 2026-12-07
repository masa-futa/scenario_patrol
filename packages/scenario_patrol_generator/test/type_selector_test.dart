// The `type` selector (#46): which classes it can name, the library
// generated code imports for each, and the mistakes validation reports.
//
// Each test is a project in a temporary directory, with a small stand-in
// for the Flutter package listed in its `.dart_tool/package_config.json`.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:scenario_patrol_generator/scenario_patrol_generator.dart';
import 'package:scenario_patrol_generator/src/validator/en_messages.dart';
import 'package:test/test.dart';

void main() {
  late Directory dir;
  const en = EnMessages();

  void write(String path, String content) {
    final file = File(p.join(dir.path, p.joinAll(path.split('/'))));
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(content);
  }

  /// A `flutter` package with widgets, Material and Cupertino libraries,
  /// and optionally `material_ui`.
  void packages({bool flutter = true, bool materialUi = false}) {
    write(
      '.dart_tool/package_config.json',
      jsonEncode({
        'configVersion': 2,
        'packages': [
          if (flutter)
            {
              'name': 'flutter',
              'rootUri': '../sdk/flutter',
              'packageUri': 'lib/',
            },
          if (materialUi)
            {
              'name': 'material_ui',
              'rootUri': '../sdk/material_ui',
              'packageUri': 'lib/',
            },
        ],
      }),
    );
    write('sdk/flutter/lib/widgets.dart', '''
/// Widgets.
library widgets;

export 'src/widgets/framework.dart';
export 'src/widgets/basic.dart' hide Hidden;
export 'foundation.dart' show UniqueKey;
''');
    write('sdk/flutter/lib/foundation.dart', '''
export 'src/foundation/key.dart';
''');
    write('sdk/flutter/lib/src/foundation/key.dart', '''
class UniqueKey {}
class ValueKey {}
''');
    write('sdk/flutter/lib/src/widgets/framework.dart', '''
abstract class Widget {}
abstract class StatelessWidget extends Widget {}
''');
    write('sdk/flutter/lib/src/widgets/basic.dart', '''
// class Commented {}
/* class Blocked {} */
class Text extends StatelessWidget {}
class Hidden extends StatelessWidget {}
class _Private extends StatelessWidget {}
''');
    write('sdk/flutter/lib/material.dart', '''
@Deprecated('Use package:material_ui/material_ui.dart instead.')
library material;

export 'widgets.dart';
export 'src/material/buttons.dart';
export 'src/material/chips.dart' show Chip, FilterChip hide FilterChip;
''');
    write('sdk/flutter/lib/src/material/chips.dart', '''
class Chip extends StatelessWidget {}
class FilterChip extends StatelessWidget {}
class InputChip extends StatelessWidget {}
''');
    write('sdk/flutter/lib/src/material/buttons.dart', '''
part 'buttons_extra.dart';

sealed class ButtonStyleButton extends StatelessWidget {}
class ElevatedButton extends StatelessWidget {}
class DropdownButton<T> extends StatelessWidget {}
''');
    write('sdk/flutter/lib/src/material/buttons_extra.dart', '''
part of 'buttons.dart';

final class TextButton extends StatelessWidget {}
''');
    write('sdk/flutter/lib/cupertino.dart', '''
export 'widgets.dart';
export 'src/cupertino/button.dart';
''');
    write('sdk/flutter/lib/src/cupertino/button.dart', '''
class CupertinoButton extends StatelessWidget {}
''');
    if (materialUi) {
      write('sdk/material_ui/lib/material_ui.dart', '''
export 'package:flutter/widgets.dart';
export 'src/buttons.dart';
''');
      write('sdk/material_ui/lib/src/buttons.dart', '''
class ElevatedButton extends StatelessWidget {}
''');
    }
  }

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('scenario_patrol_');
    write('pubspec.yaml', 'name: shop\n');
    await runCli(
      ['init'],
      root: dir.path,
      out: IOSink(_Discard()),
      err: IOSink(_Discard()),
    );
    write(
      'scenario_patrol.yaml',
      'app:\n  launch: function\nmessages:\n  locale: en\n',
    );
  });
  tearDown(() => dir.deleteSync(recursive: true));

  /// Runs the pipeline on a scenario with [steps].
  GenerationResult run(String steps) {
    write('e2e/scenarios/sample.yaml', '''
feature: Sample
scenarios:
  - name: sample
    steps:
      - launch
$steps
''');
    return runPipeline(dir.path, messagesLocale: 'en');
  }

  String generated(GenerationResult result) {
    final problems = [for (final d in result.diags.sorted) d.message];
    expect(result.ok, isTrue, reason: problems.join('\n'));
    return result.tests.values.single;
  }

  List<String> errors(GenerationResult result) => [
    for (final d in result.diags.sorted)
      if (d.severity == Severity.error) d.message,
  ];

  group('generated code', () {
    test('a widget of the widgets library is imported from it', () {
      packages();
      final code = generated(run('      - see: { type: Text }'));
      expect(code, contains("import 'package:flutter/widgets.dart';"));
      expect(code, contains(r'await expectVisible($(Text));'));
      expect(code, isNot(contains('material.dart')));
    });

    test('Material and Cupertino widgets, with the deprecation ignored', () {
      packages();
      final code = generated(
        run('''
      - tap: { type: ElevatedButton, index: 1 }
      - tap: { type: TextButton }
      - see: { type: CupertinoButton, within: { type: Text } }
'''),
      );
      expect(
        code,
        contains(
          '// ignore: deprecated_member_use\n'
          "import 'package:flutter/cupertino.dart';\n"
          '// ignore: deprecated_member_use\n'
          "import 'package:flutter/material.dart';\n"
          "import 'package:flutter_test/flutter_test.dart';",
        ),
      );
      // Material and Cupertino export the widgets library.
      expect(code, isNot(contains('widgets.dart')));
      expect(code, contains(r'await $(ElevatedButton).at(1).tap();'));
      expect(code, contains(r'await $(TextButton).tap();'));
      expect(code, contains(r'$(Text).$(CupertinoButton)'));
    });

    test('material_ui is used when the app imports it', () {
      packages(materialUi: true);
      write('lib/main.dart', '''
import 'package:material_ui/material_ui.dart';
''');
      final code = generated(run('      - tap: { type: ElevatedButton }'));
      expect(code, contains("import 'package:material_ui/material_ui.dart';"));
      expect(code, isNot(contains('deprecated_member_use')));
    });

    test('material_ui is not used when only resolved, not imported', () {
      packages(materialUi: true);
      final code = generated(run('      - tap: { type: ElevatedButton }'));
      expect(code, contains("import 'package:flutter/material.dart';"));
    });

    test('a class of the app is imported from its file with a prefix', () {
      packages();
      write('lib/widgets/product_card.dart', '''
part 'badge.dart';

/// class Documented {}
class ProductCard extends StatelessWidget {}
''');
      write('lib/widgets/badge.dart', '''
part of 'product_card.dart';

class SaleBadge extends StatelessWidget {}
''');
      write('lib/text.dart', 'class Banner {}\n');
      final code = generated(
        run('''
      - see: { type: ProductCard, containing: { type: SaleBadge }, index: 0 }
      - see: { type: Banner }
'''),
      );
      expect(
        code,
        contains(
          "import 'package:shop/text.dart' as text;\n"
          "import 'package:shop/widgets/product_card.dart' as product_card;",
        ),
      );
      expect(
        code,
        contains(
          r'$(product_card.ProductCard).containing($(product_card.SaleBadge)),',
        ),
      );
      expect(code, contains(r'$(text.Banner)'));
    });

    test('declarations are read from the syntax tree', () {
      packages();
      write('pubspec.yaml', "name: 'shop' # the app\n");
      // An annotation on the same line, a directory named build, and a
      // part that names its library rather than a file.
      write('lib/tagged.dart', '@immutable class Tagged {}\n');
      write('lib/build/built.dart', 'class Built {}\n');
      write('lib/cards.dart', "library shop.cards;\n\npart 'badge.dart';\n");
      write('lib/badge.dart', 'part of shop.cards;\n\nclass Badge {}\n');
      // A class written in a string is not declared.
      write('lib/templates.dart', "const t = '''\nclass Tagged {}\n''';\n");
      final code = generated(
        run('''
      - see: { type: Tagged }
      - see: { type: Built }
      - see: { type: Badge }
      - see: { type: Chip }
'''),
      );
      expect(code, contains("import 'package:shop/tagged.dart' as tagged;"));
      expect(
        code,
        contains("import 'package:shop/build/built.dart' as built;"),
      );
      expect(code, contains("import 'package:shop/cards.dart' as cards;"));
      expect(code, contains(r'$(cards.Badge)'));
      expect(code, contains(r'$(Chip)'));
    });
  });

  group('validation', () {
    test('a misspelled name suggests the class', () {
      packages();
      final result = run('      - tap: { type: ElevatedButon }');
      expect(errors(result), [en.unknownWidgetType('ElevatedButon')]);
      final d = result.diags.sorted.single;
      expect(d.suggestions, ['ElevatedButton']);
      expect(d.hint, en.unknownWidgetTypeHint);
    });

    test('names left out by show / hide, private or commented out', () {
      packages();
      for (final name in ['Hidden', 'ValueKey', 'Commented', 'Blocked']) {
        expect(errors(run('      - see: { type: $name }')), [
          en.unknownWidgetType(name),
        ], reason: name);
      }
      expect(generated(run('      - see: { type: UniqueKey }')), isNotEmpty);
    });

    test('a name that is not a class name', () {
      packages();
      for (final name in ['DropdownButton<String>', '_Private', 'my.Widget']) {
        expect(errors(run('      - see: { type: "$name" }')), [
          en.invalidTypeName(name),
        ], reason: name);
      }
    });

    test('an abstract or sealed class never matches', () {
      packages();
      expect(errors(run('      - see: { type: StatelessWidget }')), [
        en.abstractWidgetType(
          'StatelessWidget',
          'package:flutter/src/widgets/framework.dart:2',
        ),
      ]);
      expect(errors(run('      - see: { type: ButtonStyleButton }')), [
        en.abstractWidgetType(
          'ButtonStyleButton',
          'package:flutter/src/material/buttons.dart:3',
        ),
      ]);
    });

    test('a generic class needs type arguments, which type cannot write', () {
      packages();
      expect(errors(run('      - see: { type: DropdownButton }')), [
        en.genericWidgetType(
          'DropdownButton',
          'package:flutter/src/material/buttons.dart:5',
        ),
      ]);
    });

    test('a name declared in Flutter and the app, or twice in the app', () {
      packages();
      write('lib/a.dart', 'class Text {}\nclass Tile {}\n');
      write('lib/b.dart', 'class Tile {}\n');
      expect(errors(run('      - see: { type: Text }')), [
        en.ambiguousWidgetType('Text', [
          'package:flutter/src/widgets/basic.dart:3',
          'lib/a.dart:1',
        ]),
      ]);
      expect(errors(run('      - see: { type: Tile }')), [
        en.ambiguousWidgetType('Tile', ['lib/a.dart:2', 'lib/b.dart:1']),
      ]);
    });

    test('an app class cannot be imported without a package name', () {
      packages();
      write('pubspec.yaml', 'description: no name\n');
      write('lib/card.dart', 'class ProductCard {}\n');
      expect(errors(run('      - see: { type: ProductCard }')), [
        en.widgetTypeNoPackage('ProductCard', 'lib/card.dart:1'),
      ]);
    });

    test('without the Flutter package, type cannot be checked', () {
      packages(flutter: false);
      expect(errors(run('      - see: { type: ElevatedButton }')), [
        en.flutterNotFound,
      ]);
    });

    test('type is one of the base keys', () {
      packages();
      expect(errors(run('      - see: { type: Text, text: Hello }')), [
        en.selectorConflict(['text', 'type']),
      ]);
    });

    test('a name an export leaves out with show and hide together', () {
      packages();
      for (final name in ['FilterChip', 'InputChip']) {
        expect(errors(run('      - see: { type: $name }')), [
          en.unknownWidgetType(name),
        ], reason: name);
      }
    });
  });
}

class _Discard implements StreamConsumer<List<int>> {
  @override
  Future<void> addStream(Stream<List<int>> stream) => stream.drain<void>();
  @override
  Future<void> close() async {}
}
