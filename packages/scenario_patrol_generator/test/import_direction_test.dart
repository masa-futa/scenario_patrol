/// Checks the import direction in `docs/design.md` ("Import direction").
library;

import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// The directories and files of `lib/src`, then the public libraries. Each
/// may import only from the layers before its own, not from its neighbours.
const layers = [
  {
    'generated_files.dart',
    'model',
    'project_paths.dart',
    'validator',
    'version.dart',
  },
  {'parser'},
  {'config'},
  {'resolver'},
  {'steps'},
  {'emitter', 'schema'},
  {'scenario_resolver.dart'},
  {'generator.dart'},
  {'builder', 'cli'},
  {publicLibraries},
];

/// The libraries directly in `lib`, which apps and tools import.
const publicLibraries = 'lib/*.dart';

const _package = 'package:scenario_patrol_generator/';

/// The entry of [layers] the file at [path] (relative to `lib`) belongs to.
String unitOf(String path) {
  final parts = p.posix.split(path);
  if (parts.length == 1) return publicLibraries;
  return parts.first == 'src' ? parts[1] : 'lib/${parts.first}';
}

/// What breaks the rule in [files] (path relative to `lib` → source).
List<String> violations(Map<String, String> files) {
  final layerOf = {
    for (final (i, layer) in layers.indexed)
      for (final unit in layer) unit: i,
  };
  final problems = <String>[
    for (final unit in {...files.keys.map(unitOf)})
      if (!layerOf.containsKey(unit)) '$unit is not in the layers',
  ];
  for (final MapEntry(key: path, value: source) in files.entries) {
    final from = unitOf(path);
    final parsed = parseString(
      content: source,
      path: path,
      // Code an older analyzer cannot fully read still has its imports.
      throwIfDiagnostics: false,
    );
    for (final directive
        in parsed.unit.directives.whereType<UriBasedDirective>()) {
      final uris = [
        directive.uri,
        if (directive is NamespaceDirective)
          for (final configuration in directive.configurations)
            configuration.uri,
      ];
      for (final uri in uris) {
        final target = _pathInLib(path, uri.stringValue!);
        if (target == null) continue;
        final to = unitOf(target);
        if (from == to) continue;
        final fromLayer = layerOf[from];
        final toLayer = layerOf[to];
        // A unit without a layer is already reported.
        if (fromLayer == null || toLayer == null) continue;
        if (toLayer < fromLayer) continue;
        final line = parsed.lineInfo.getLocation(uri.offset).lineNumber;
        problems.add('lib/$path:$line: $from must not use $to ($target)');
      }
    }
  }
  return problems;
}

/// The path relative to `lib` that [uri] in the file at [path] names, or
/// null for another package or a `dart:` library.
String? _pathInLib(String path, String uri) {
  final target = '${Uri.parse('$_package$path').resolve(uri)}';
  return target.startsWith(_package) ? target.substring(_package.length) : null;
}

void main() {
  final sources = {
    for (final file in Directory('lib').listSync(recursive: true))
      if (file is File && file.path.endsWith('.dart'))
        p.posix.joinAll(p.split(p.relative(file.path, from: 'lib'))): file
            .readAsStringSync(),
  };

  test('lib follows the import direction', () {
    expect(
      violations(sources),
      isEmpty,
      reason: 'See "Import direction" in docs/design.md.',
    );
  });

  test('every layer entry exists', () {
    expect(
      layers.expand((layer) => layer),
      unorderedEquals({...sources.keys.map(unitOf)}),
    );
  });

  test('docs/design.md lists the same layers', () {
    final section = File('../../docs/design.md')
        .readAsStringSync()
        .split('### Import direction\n')
        .last
        .split('\n### ')
        .first;
    final documented = {
      for (final row in RegExp(
        r'^\| (\d+) \| ([^|]*) \|',
        multiLine: true,
      ).allMatches(section))
        int.parse(row[1]!): {
          for (final name in RegExp('`([^`]*)`').allMatches(row[2]!))
            name[1]!.replaceFirst(RegExp(r'/$'), ''),
        },
    };
    expect(documented, {for (final (i, layer) in layers.indexed) i + 1: layer});
  });

  group('reports', () {
    void expectViolation(String path, String source, String problem) =>
        expect(violations({path: source}), [problem]);

    test('an import from a later layer', () {
      expectViolation(
        'src/resolver/x.dart',
        "import 'dart:io';\nimport '../cli/output.dart';",
        'lib/src/resolver/x.dart:2: resolver must not use cli '
            '(src/cli/output.dart)',
      );
    });

    test('a package: import', () {
      expectViolation(
        'src/model/x.dart',
        "import '${_package}src/emitter/test_emitter.dart';",
        'lib/src/model/x.dart:1: model must not use emitter '
            '(src/emitter/test_emitter.dart)',
      );
    });

    test('an export', () {
      expectViolation(
        'src/config/x.dart',
        "export '../steps/registry.dart' show stepRegistry;",
        'lib/src/config/x.dart:1: config must not use steps '
            '(src/steps/registry.dart)',
      );
    });

    test('a conditional import', () {
      expectViolation(
        'src/parser/x.dart',
        "import '../model/model.dart'\n"
            "    if (dart.library.io) '../config/config.dart';",
        'lib/src/parser/x.dart:2: parser must not use config '
            '(src/config/config.dart)',
      );
    });

    test('an import from the same layer', () {
      expectViolation(
        'src/schema/x.dart',
        "import '../emitter/test_emitter.dart';",
        'lib/src/schema/x.dart:1: schema must not use emitter '
            '(src/emitter/test_emitter.dart)',
      );
    });

    test('an import of a public library', () {
      expectViolation(
        'src/cli/x.dart',
        "import '${_package}builder.dart';",
        'lib/src/cli/x.dart:1: cli must not use lib/*.dart (builder.dart)',
      );
    });

    test('a directory without a layer', () {
      expectViolation(
        'src/helpers/x.dart',
        "import '../cli/cli.dart';",
        'helpers is not in the layers',
      );
      expectViolation(
        'model/x.dart',
        "import '../src/cli/cli.dart';",
        'lib/model is not in the layers',
      );
    });
  });
}
