import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

/// A class the `type` selector can name.
class WidgetType {
  WidgetType({
    required this.name,
    required this.library,
    required this.location,
    required this.isAbstract,
    required this.isGeneric,
    required this.fromFlutter,
  });

  final String name;

  /// The library generated code imports for it:
  /// `package:flutter/material.dart` and the like, or the app file that
  /// declares it
  /// (`package:my_app/widgets/product_card.dart`). Null for an app class
  /// when the app's package name is unknown.
  final String? library;

  /// Where it is declared, for messages (`lib/widgets/card.dart:12`).
  final String location;

  /// An abstract class is never the exact type of a widget, which is what
  /// finding by type matches.
  final bool isAbstract;

  /// A generic class is matched with its exact type arguments, which the
  /// selector cannot write.
  final bool isGeneric;

  /// Exported by Flutter's widgets, Material or Cupertino library (imported
  /// without a prefix); otherwise declared in the app's `lib/`.
  final bool fromFlutter;
}

/// The classes the `type` selector can name: those exported by Flutter's
/// widgets, Material and Cupertino libraries, and those declared in the
/// app's `lib/`.
///
/// Read from the source text (no type resolution), like the patrol API, so
/// whether a class is a widget is not known.
class WidgetTypes {
  WidgetTypes({required this.flutter, required this.app, this.appPackage});

  /// Flutter's classes by name, each with the library it is imported from:
  /// `package:flutter/widgets.dart` when that exports it, then Material,
  /// then Cupertino.
  final Map<String, WidgetType> flutter;

  /// The app's classes by name; more than one when several files declare
  /// the same name.
  final Map<String, List<WidgetType>> app;

  /// The app's package name from its `pubspec.yaml`, null if unknown.
  final String? appPackage;

  /// Every class of that name, Flutter's first.
  List<WidgetType> named(String name) => [?flutter[name], ...?app[name]];

  Iterable<String> get names => {...flutter.keys, ...app.keys};
}

/// The project's [WidgetTypes], read on first use.
class WidgetTypeSource {
  WidgetTypeSource(this._load);

  /// The Flutter SDK resolved for the project at [root], and its `lib/`.
  WidgetTypeSource.forProject(String root)
    : this(() => locateWidgetTypes(root));

  final WidgetTypes? Function() _load;
  var _loaded = false;
  WidgetTypes? _types;
  FileSystemException? _readError;

  /// Null when the Flutter package cannot be found or read.
  WidgetTypes? get types {
    if (!_loaded) {
      _loaded = true;
      try {
        _types = _load();
      } on FileSystemException catch (e) {
        _readError = e;
      }
    }
    return _types;
  }

  /// Why [types] is null although Flutter was found: a file could not be
  /// read.
  FileSystemException? get readError {
    types;
    return _readError;
  }
}

/// Reads the classes for the project at [root]. Packages are found through
/// `.dart_tool/package_config.json` in [root] or the nearest directory
/// above it (a pub workspace keeps it at the workspace root). Null when
/// there is none or it has no `flutter` package.
WidgetTypes? locateWidgetTypes(String root) {
  var dir = p.absolute(root);
  while (true) {
    final config = File(p.join(dir, '.dart_tool', 'package_config.json'));
    if (config.existsSync()) {
      final packages = _packages(config);
      final flutterLib = packages['flutter'];
      if (flutterLib == null || !Directory(flutterLib).existsSync()) {
        return null;
      }
      final package = packageNameOf(root);
      final app = _readApp(root, package);
      return WidgetTypes(
        flutter: _FlutterReader(packages).read([
          'package:flutter/widgets.dart',
          _library(app.imports, packages, 'material'),
          _library(app.imports, packages, 'cupertino'),
        ]),
        app: app.classes,
        appPackage: package,
      );
    }
    final parent = p.dirname(dir);
    if (parent == dir) return null;
    dir = parent;
  }
}

/// Material and Cupertino are moving out of Flutter into the `material_ui`
/// and `cupertino_ui` packages, which hold their own copies of the widgets.
/// The library is the package one when the app imports it, so that the
/// class found is the one the app builds; otherwise Flutter's own.
String _library(
  Set<String> appImports,
  Map<String, String> packages,
  String name,
) => appImports.contains('${name}_ui') && packages.containsKey('${name}_ui')
    ? 'package:${name}_ui/${name}_ui.dart'
    : 'package:flutter/$name.dart';

/// Flutter's libraries that newer Flutter versions deprecate in favor of
/// `material_ui` / `cupertino_ui`. Generated code that imports one ignores
/// the deprecation, as apps that support older Flutter versions do.
const deprecatedFlutterLibraries = {
  'package:flutter/material.dart',
  'package:flutter/cupertino.dart',
};

/// The Material and Cupertino libraries, which all export
/// `package:flutter/widgets.dart`: a file that imports one of them does not
/// import that too, which the analyzer would report as unnecessary.
const flutterUiLibraries = {
  ...deprecatedFlutterLibraries,
  'package:material_ui/material_ui.dart',
  'package:cupertino_ui/cupertino_ui.dart',
};

/// Package name → its `lib/` directory.
Map<String, String> _packages(File config) {
  try {
    final json = jsonDecode(config.readAsStringSync());
    final packages = (json as Map<String, dynamic>)['packages'] as List;
    final base = Uri.directory(p.dirname(config.path));
    return {
      for (final entry in packages.cast<Map<String, dynamic>>())
        entry['name'] as String: p.normalize(
          p.join(
            base.resolve(entry['rootUri'] as String).toFilePath(),
            (entry['packageUri'] as String?) ?? 'lib/',
          ),
        ),
    };
  } on FormatException {
    return const {};
  } on TypeError {
    return const {};
  }
}

/// The package name in the `pubspec.yaml` at [root], or null.
String? packageNameOf(String root) {
  final pubspec = File(p.join(root, 'pubspec.yaml'));
  if (!pubspec.existsSync()) return null;
  try {
    final yaml = loadYaml(pubspec.readAsStringSync());
    final name = yaml is YamlMap ? yaml['name'] : null;
    return name is String && RegExp(r'^[A-Za-z_]\w*$').hasMatch(name)
        ? name
        : null;
  } on YamlException {
    return null;
  }
}

class _Class {
  _Class(
    this.name,
    this.line, {
    required this.isAbstract,
    required this.isGeneric,
  });
  final String name;
  final int line;
  final bool isAbstract;
  final bool isGeneric;
}

/// An `export` or `part` directive: the URI and, for an export, the names
/// its `show` / `hide` combinators pass on.
class _Link {
  _Link(this.uri, this.filter);
  final String uri;
  final _Filter filter;
}

/// What one Dart file declares and refers to, read from its syntax tree
/// (no type resolution), so text in comments and strings is never taken
/// for a declaration.
class _DartFile {
  _DartFile({
    required this.classes,
    required this.exports,
    required this.parts,
    required this.imports,
    required this.partOf,
    required this.isPart,
  });

  /// Public classes.
  final List<_Class> classes;
  final List<_Link> exports;

  /// URIs of the `part` directives.
  final List<String> parts;

  /// URIs of the `import` directives.
  final List<String> imports;

  /// The URI of `part of '...'`; null for `part of name;` or no part.
  final String? partOf;
  final bool isPart;

  /// A class header up to its body: modifiers, name, type parameters.
  static final _header = RegExp(
    r'^((?:\w+\s+)*?)class\s+([A-Za-z$][\w$]*)\s*(<)?',
  );

  static _DartFile parse(String source) {
    final unit = parseString(content: source, throwIfDiagnostics: false).unit;
    final classes = <_Class>[];
    for (final decl in unit.declarations.whereType<ClassDeclaration>()) {
      // Read from the source text, which every analyzer version gives the
      // same way; annotations and the doc comment are skipped.
      final start = decl.firstTokenAfterCommentAndMetadata.offset;
      final brace = source.indexOf('{', start);
      final header = source.substring(
        start,
        brace < 0 || brace > decl.end ? decl.end : brace,
      );
      final m = _header.firstMatch(header.trim());
      if (m == null || m[2]!.startsWith('_')) continue;
      final modifiers = m[1]!.split(RegExp(r'\s+'));
      classes.add(
        _Class(
          m[2]!,
          unit.lineInfo.getLocation(start).lineNumber,
          isAbstract:
              modifiers.contains('abstract') || modifiers.contains('sealed'),
          isGeneric: m[3] != null,
        ),
      );
    }
    final exports = <_Link>[];
    final parts = <String>[];
    final imports = <String>[];
    String? partOf;
    var isPart = false;
    for (final d in unit.directives) {
      switch (d) {
        case ExportDirective(:final uri, :final combinators):
          final value = uri.stringValue;
          if (value != null) {
            exports.add(
              _Link(
                value,
                _Filter.parse([for (final c in combinators) c.toSource()]),
              ),
            );
          }
        case PartDirective(:final uri):
          if (uri.stringValue case final value?) parts.add(value);
        case ImportDirective(:final uri):
          if (uri.stringValue case final value?) imports.add(value);
        case PartOfDirective(:final uri):
          isPart = true;
          partOf = uri?.stringValue;
        default:
      }
    }
    return _DartFile(
      classes: classes,
      exports: exports,
      parts: parts,
      imports: imports,
      partOf: partOf,
      isPart: isPart,
    );
  }
}

/// Follows the exports of Flutter's libraries, honoring `show` and `hide`,
/// and collects the public classes they export.
class _FlutterReader {
  _FlutterReader(this.packages);
  final Map<String, String> packages;
  final _parsed = <String, _DartFile?>{};

  /// The public classes [libraries] export, each from the first library
  /// that exports it.
  Map<String, WidgetType> read(List<String> libraries) {
    final result = <String, WidgetType>{};
    for (final uri in libraries) {
      final file = _resolve(uri, '');
      if (file == null) continue;
      final exported = <String, (String, _Class)>{};
      _collect(file, _Filter.all, exported, <String>{});
      for (final MapEntry(key: name, value: (file, c)) in exported.entries) {
        result.putIfAbsent(
          name,
          () => WidgetType(
            name: name,
            library: uri,
            location: '${_display(file)}:${c.line}',
            isAbstract: c.isAbstract,
            isGeneric: c.isGeneric,
            fromFlutter: true,
          ),
        );
      }
    }
    return result;
  }

  String _display(String file) {
    for (final MapEntry(key: name, value: lib) in packages.entries) {
      // A prefix check: `p.isWithin` is slow for thousands of classes.
      if (file.startsWith('$lib${p.separator}')) {
        return 'package:$name/${p.relative(file, from: lib).replaceAll(r'\', '/')}';
      }
    }
    return file;
  }

  void _collect(
    String file,
    _Filter filter,
    Map<String, (String, _Class)> out,
    Set<String> visiting,
  ) {
    // One file can be reached twice with different filters; a cycle is
    // cut off.
    final key = '$file|${filter.key}';
    if (!visiting.add(key)) return;
    final parsed = _parsed.putIfAbsent(file, () {
      final f = File(file);
      return f.existsSync() ? _DartFile.parse(f.readAsStringSync()) : null;
    });
    if (parsed == null) return;
    for (final c in parsed.classes) {
      if (filter.allows(c.name)) out.putIfAbsent(c.name, () => (file, c));
    }
    final links = [
      for (final part in parsed.parts) _Link(part, _Filter.all),
      ...parsed.exports,
    ];
    for (final link in links) {
      final target = _resolve(link.uri, file);
      if (target == null) continue;
      _collect(target, filter.then(link.filter), out, visiting);
    }
  }

  String? _resolve(String uri, String from) {
    if (uri.startsWith('dart:')) return null;
    if (uri.startsWith('package:')) {
      final rest = uri.substring('package:'.length);
      final slash = rest.indexOf('/');
      if (slash < 0) return null;
      final lib = packages[rest.substring(0, slash)];
      if (lib == null) return null;
      return p.joinAll([lib, ...rest.substring(slash + 1).split('/')]);
    }
    return p.normalize(p.join(p.dirname(from), p.joinAll(uri.split('/'))));
  }
}

/// The names an export passes on: `show` / `hide` combinators, combined
/// along a chain of exports.
class _Filter {
  const _Filter({this.show, this.hide = const {}});
  static const all = _Filter();

  /// Null for every name.
  final Set<String>? show;
  final Set<String> hide;

  String get key =>
      '${(show?.toList()?..sort())?.join(',')}/'
      '${(hide.toList()..sort()).join(',')}';

  bool allows(String name) =>
      (show == null || show!.contains(name)) && !hide.contains(name);

  /// The filter of an export's combinators, each given as its source
  /// (`show A, B`, `hide C`).
  static _Filter parse(List<String> combinators) {
    Set<String>? show;
    final hide = <String>{};
    for (final combinator in combinators) {
      final words = combinator.trim().split(RegExp(r'[\s,]+'));
      final names = {...words.skip(1)}..remove('');
      if (words.first == 'show') {
        show = show == null ? names : show.intersection(names);
      } else {
        hide.addAll(names);
      }
    }
    return _Filter(show: show, hide: hide);
  }

  /// This filter combined with [inner], the combinators of an export
  /// inside an exported file: a name passes only if both let it through.
  _Filter then(_Filter inner) => _Filter(
    show: show == null
        ? inner.show
        : inner.show == null
        ? show
        : show!.intersection(inner.show!),
    hide: {...hide, ...inner.hide},
  );
}

/// The public classes declared in the app's `lib/`, each with the library
/// that declares it (the file itself, or the library a part belongs to),
/// and the packages the app's files import.
({Map<String, List<WidgetType>> classes, Set<String> imports}) _readApp(
  String root,
  String? package,
) {
  final lib = Directory(p.join(root, 'lib'));
  final result = <String, List<WidgetType>>{};
  final imports = <String>{};
  if (!lib.existsSync()) return (classes: result, imports: imports);
  final files =
      lib
          .listSync(recursive: true, followLinks: false)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .map((f) => p.relative(f.path, from: lib.path).replaceAll(r'\', '/'))
          .where((path) => !p.posix.split(path).any((s) => s.startsWith('.')))
          .toList()
        ..sort();
  final parsed = {
    for (final path in files)
      path: _DartFile.parse(
        File(p.join(lib.path, p.joinAll(path.split('/')))).readAsStringSync(),
      ),
  };
  // A part belongs to the library that names it in a `part` directive,
  // which also covers `part of my.library;`, written without a file.
  String? inLib(String uri, String from) {
    if (uri.startsWith('package:')) {
      final prefix = 'package:$package/';
      return package != null && uri.startsWith(prefix)
          ? uri.substring(prefix.length)
          : null;
    }
    if (uri.contains(':')) return null;
    return p.posix.normalize(p.posix.join(p.posix.dirname(from), uri));
  }

  final owners = <String, String>{};
  for (final MapEntry(key: path, value: file) in parsed.entries) {
    if (file.isPart) continue;
    for (final part in file.parts) {
      if (inLib(part, path) case final partPath?) owners[partPath] = path;
    }
  }
  for (final MapEntry(key: path, value: file) in parsed.entries) {
    for (final uri in file.imports) {
      if (RegExp(r'^package:(\w+)/').firstMatch(uri) case final m?) {
        imports.add(m[1]!);
      }
    }
    var library = path;
    if (file.isPart) {
      final owner =
          owners[path] ??
          (file.partOf == null ? null : inLib(file.partOf!, path));
      // A part no library in lib/ names cannot be imported.
      if (owner == null) continue;
      library = owner;
    }
    for (final c in file.classes) {
      (result[c.name] ??= []).add(
        WidgetType(
          name: c.name,
          library: package == null ? null : 'package:$package/$library',
          location: 'lib/$path:${c.line}',
          isAbstract: c.isAbstract,
          isGeneric: c.isGeneric,
          fromFlutter: false,
        ),
      );
    }
  }
  return (classes: result, imports: imports);
}
