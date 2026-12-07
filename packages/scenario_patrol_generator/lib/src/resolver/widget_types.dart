import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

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
      final package = _packageName(root);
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

String? _packageName(String root) {
  final pubspec = File(p.join(root, 'pubspec.yaml'));
  if (!pubspec.existsSync()) return null;
  final m = RegExp(
    r'^name:\s*([A-Za-z_]\w*)\s*$',
    multiLine: true,
  ).firstMatch(pubspec.readAsStringSync());
  return m?.group(1);
}

/// A top-level class declaration: its modifiers, name and whether type
/// parameters follow. Matched on text without comments.
final _classPattern = RegExp(
  r'^[ \t]*((?:(?:abstract|base|final|interface|sealed|mixin)\s+)*)class\s+([A-Za-z$][\w$]*)\s*(<)?',
  multiLine: true,
);

final _exportPattern = RegExp(
  r'''^[ \t]*(export|part)\s+(?:'([^']*)'|"([^"]*)")([^;]*);''',
  multiLine: true,
);

/// The package of an `import 'package:name/...'` directive.
final _importPattern = RegExp(
  r'''^[ \t]*import\s+['"]package:(\w+)/''',
  multiLine: true,
);

final _partOfPattern = RegExp(
  r'''^[ \t]*part\s+of\s+(?:'([^']*)'|"([^"]*)"|[\w.]+)\s*;''',
  multiLine: true,
);

/// [source] without comments, with line breaks kept so lines still count.
/// Strings are not parsed: a comment marker inside one is rare enough in
/// declaration files.
String _stripComments(String source) => source
    .replaceAllMapped(
      RegExp(r'/\*[\s\S]*?\*/'),
      (m) => m[0]!.replaceAll(RegExp(r'[^\n]'), ''),
    )
    .replaceAll(RegExp(r'^[ \t]*//.*$', multiLine: true), '');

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

List<_Class> _classes(String text) {
  final result = <_Class>[];
  var line = 1;
  var counted = 0;
  for (final m in _classPattern.allMatches(text)) {
    line += '\n'.allMatches(text.substring(counted, m.start)).length;
    counted = m.start;
    if (m[2]!.startsWith('_')) continue;
    result.add(
      _Class(
        m[2]!,
        line,
        isAbstract: RegExp(r'\b(abstract|sealed)\b').hasMatch(m[1]!),
        isGeneric: m[3] != null,
      ),
    );
  }
  return result;
}

/// Follows the exports of Flutter's libraries, honoring `show` and `hide`,
/// and collects the public classes they export.
class _FlutterReader {
  _FlutterReader(this.packages);
  final Map<String, String> packages;
  final _parsed = <String, (List<_Class>, List<RegExpMatch>)?>{};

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
      if (!f.existsSync()) return null;
      final text = _stripComments(f.readAsStringSync());
      return (_classes(text), _exportPattern.allMatches(text).toList());
    });
    if (parsed == null) return;
    final (classes, exports) = parsed;
    for (final c in classes) {
      if (filter.allows(c.name)) out.putIfAbsent(c.name, () => (file, c));
    }
    for (final m in exports) {
      final uri = m[2] ?? m[3]!;
      final target = _resolve(uri, file);
      if (target == null) continue;
      final child = m[1] == 'part' ? filter : filter.then(_Filter.parse(m[4]!));
      _collect(target, child, out, visiting);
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

  static _Filter parse(String combinators) {
    Set<String>? show;
    final hide = <String>{};
    for (final m in RegExp(
      r'\b(show|hide)\s+([\w$\s,]+)',
    ).allMatches(combinators)) {
      final names = {for (final n in m[2]!.split(',')) n.trim()}..remove('');
      // `show` and `hide` keep their own words out of the names.
      names.removeWhere((n) => n.contains(RegExp(r'\s')));
      if (m[1] == 'show') {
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
          .where(
            (path) => !p.posix
                .split(path)
                .any((s) => s.startsWith('.') || s == 'build'),
          )
          .toList()
        ..sort();
  for (final path in files) {
    final text = _stripComments(
      File(p.join(lib.path, p.joinAll(path.split('/')))).readAsStringSync(),
    );
    for (final m in _importPattern.allMatches(text)) {
      imports.add(m[1]!);
    }
    var library = path;
    if (_partOfPattern.firstMatch(text) case final m?) {
      final owner = m[1] ?? m[2];
      // `part of my.library;` names a library, not a file: it cannot be
      // told which file to import.
      if (owner == null) continue;
      library = p.posix.normalize(p.posix.join(p.posix.dirname(path), owner));
    }
    for (final c in _classes(text)) {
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
