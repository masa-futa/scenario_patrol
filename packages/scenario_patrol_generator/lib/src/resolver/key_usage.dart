import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:path/path.dart' as p;
import 'package:source_span/source_span.dart';

import '../emitter/test_emitter.dart' show generatedMarker;
import 'dart_discovery.dart' show parameterTypeOf;
import 'id_catalog.dart';
import 'widget_types.dart' show packageNameOf;

/// A place in the app's code that gives a widget a key, or refers to an
/// identifier constant.
class KeySite {
  KeySite(this.file, this.line, this.source);

  /// Relative to the project root, with `/` separators.
  final String file;

  /// From 1; null for a whole file that could not be read.
  final int? line;

  /// The expression as written (`Key('item_$id')`), on one line; null for
  /// a file that could not be read.
  final String? source;

  String get location => line == null ? file : '$file:$line';
}

/// A `Key` / `ValueKey` whose value may be a string, and the strings it can
/// be.
class KeyUse {
  KeyUse(this.site, this.values);

  final KeySite site;

  /// Each alternative is a list of segments, where a null segment stands
  /// for any text: `Key('item_$id')` is `[['item_', null]]`.
  final List<List<String?>> values;

  /// Whether a value has a part built at run time.
  bool get isDynamic => values.any((v) => v.contains(null));

  /// The values known in full: `Key(flag ? 'a' : 'b')` is `a` or `b`.
  Iterable<String> get strings => [
    for (final v in values)
      if (!v.contains(null)) v.join(),
  ];

  /// Whether a value built at run time can be [id].
  bool matches(String id) =>
      values.any((v) => v.contains(null) && _patternOf(v).hasMatch(id));
}

RegExp _patternOf(List<String?> segments) => RegExp(
  '^${segments.map((s) => s == null ? '.*' : RegExp.escape(s)).join()}\$',
  dotAll: true,
);

/// What the app's Dart code does with keys, read from the syntax tree only
/// (no type resolution), like custom step discovery.
class KeyScan {
  KeyScan({
    required this.constants,
    required this.keys,
    required this.unreadable,
  });

  /// Uses of the generated constants (`TestIds.loginSubmit`), by identifier.
  final Map<String, List<KeySite>> constants;

  /// Every `Key` / `ValueKey` whose value may be a string, in file order.
  final List<KeyUse> keys;

  /// Files that could not be read, with the reason; any identifier might be
  /// used in them.
  final Map<String, String> unreadable;

  /// Keys whose value is built at run time, and files that could not be
  /// read: what keeps an identifier from being called unused.
  late final List<KeyUse> dynamicKeys = [
    for (final k in keys)
      if (k.isDynamic) k,
  ];
}

/// How one catalog identifier is used by the app.
enum IdUsage {
  /// A widget is given it as a key, or its constant is used.
  used,

  /// No key with it was found, but a key built at run time (or a file that
  /// could not be read) might be it.
  unknown,

  /// No key in the app is or could be it.
  unused,
}

/// What `ids --check` found for one identifier.
class IdCheck {
  IdCheck(this.entry, this.usage, this.sites);

  final IdEntry entry;
  final IdUsage usage;

  /// For [IdUsage.used], where it is used; for [IdUsage.unknown], the keys
  /// that might be it; empty for [IdUsage.unused].
  final List<KeySite> sites;
}

/// Compares the catalog with what [scan] found.
List<IdCheck> checkIds(IdCatalog catalog, KeyScan scan) {
  final unreadable = [
    for (final file in scan.unreadable.keys) KeySite(file, null, null),
  ];
  return [for (final entry in catalog.entries) _check(entry, scan, unreadable)];
}

IdCheck _check(IdEntry entry, KeyScan scan, List<KeySite> unreadable) {
  final used = [
    ...?scan.constants[entry.name],
    for (final k in scan.keys)
      if (k.strings.contains(entry.name)) k.site,
  ]..sort(_bySite);
  if (used.isNotEmpty) return IdCheck(entry, IdUsage.used, used);
  final maybe = [
    for (final k in scan.dynamicKeys)
      if (k.matches(entry.name)) k.site,
    ...unreadable,
  ]..sort(_bySite);
  if (maybe.isNotEmpty) return IdCheck(entry, IdUsage.unknown, maybe);
  return IdCheck(entry, IdUsage.unused, const []);
}

int _bySite(KeySite a, KeySite b) {
  final byFile = a.file.compareTo(b.file);
  return byFile != 0 ? byFile : (a.line ?? 0).compareTo(b.line ?? 0);
}

/// Reads the Dart files under [dirs] (relative to [root]) for keys. Files
/// written by scenario_patrol (the identifier constants, generated tests)
/// are skipped by their header: the constants hold every identifier.
///
/// [catalog] maps the constants back to identifiers (`TestIds.switchId` is
/// `switch`).
KeyScan scanKeys(String root, List<String> dirs, IdCatalog catalog) {
  final byConstant = {
    for (final e in catalog.entries) testIdConstName(e.name): e.name,
  };
  final files = <String>{};
  final unreadable = <String, String>{};
  for (final dir in dirs) {
    files.addAll(_dartFiles(root, dir, unreadable));
  }
  final sorted = files.toList()..sort();
  String? package;
  try {
    package = packageNameOf(root);
  } on FileSystemException {
    // `package:` imports of the app are then not followed: names from them
    // are any value.
  }
  final program = _Program(package);
  for (final relative in sorted) {
    final String content;
    try {
      content = File(p.join(root, relative)).readAsStringSync();
    } on FileSystemException catch (e) {
      unreadable[relative] = e.osError?.message ?? e.message;
      continue;
    }
    if (content.startsWith(generatedMarker)) continue;
    // A file with syntax errors still gives what could be read of it.
    final unit = parseString(content: content, throwIfDiagnostics: false).unit;
    program.add(relative, unit, SourceFile.fromString(content));
  }
  program.link();

  final constants = <String, List<KeySite>>{};
  final keys = <KeyUse>[];
  for (final file in program.files.values) {
    file.unit.accept(_KeyFinder(file, program, byConstant, constants, keys));
  }
  return KeyScan(
    constants: constants,
    keys: keys,
    unreadable: Map.fromEntries(
      unreadable.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
    ),
  );
}

/// The Dart files under [dir], relative to [root] with `/` separators.
/// Hidden directories and `build/` are skipped; a link is followed, but each
/// directory is entered once. A directory that cannot be listed goes to
/// [unreadable] with the reason: keys in it are not known.
List<String> _dartFiles(
  String root,
  String dir,
  Map<String, String> unreadable,
) {
  final result = <String>[];
  final seen = <String>{};
  String relative(String path) =>
      p.relative(path, from: root).replaceAll(r'\', '/');
  void walk(Directory directory) {
    final String real;
    final List<FileSystemEntity> entries;
    try {
      real = directory.resolveSymbolicLinksSync();
      if (!seen.add(real)) return;
      entries = directory.listSync()..sort((a, b) => a.path.compareTo(b.path));
    } on FileSystemException catch (e) {
      unreadable[relative(directory.path)] = e.osError?.message ?? e.message;
      return;
    }
    for (final entity in entries) {
      final name = p.basename(entity.path);
      if (name.startsWith('.')) continue;
      if (entity is Directory || entity is Link && _isDirectory(entity)) {
        if (name == 'build') continue;
        walk(Directory(entity.path));
      } else if (name.endsWith('.dart')) {
        result.add(relative(entity.path));
      }
    }
  }

  // A directory that is gone by now (moved while the check ran) is
  // recorded like one that cannot be listed.
  walk(Directory(p.join(root, dir)));
  return result;
}

bool _isDirectory(Link link) => FileSystemEntity.isDirectorySync(link.path);

/// What an expression can be, as far as the syntax tells: not a string, or
/// a list of alternatives (see [KeyUse.values]).
typedef _Strings = List<List<String?>>?;

/// Any string: a value built at run time.
const List<List<String?>> _anyString = [
  [null],
];

/// More alternatives than this are not worth listing: any string.
const _maxAlternatives = 64;

/// How many expressions one key's value may be followed through before it
/// is taken as any string, so that long chains of constants that each
/// branch (`final b = f ? a + 'x' : a + 'y'`) stay fast.
const _maxSteps = 2000;

/// A variable that can stand for a value: a top-level variable or a static
/// field. Null [value] when it has none or can change.
typedef _Decl = ({Expression? value});

/// An import of a file: its prefix, the file (null for one that was not
/// read), and whether it shows a name.
typedef _Import = ({
  String? prefix,
  String? path,
  bool Function(String name) shows,
});

/// A parsed Dart file.
class _File {
  _File(this.path, this.unit, this.source);

  final String path;
  final CompilationUnit unit;
  final SourceFile source;

  /// The file of the library this one is part of; itself when it is not a
  /// part, or its library is not among the files read.
  late String library = path;

  /// Top-level variables by name and static fields by `Class.name`.
  final decls = <String, List<_Decl>>{};

  /// Classes, mixins and enums it declares.
  final classes = <String>{};
}

/// The files read, and how their names refer to each other: a name is
/// looked up in its own library (the file and its parts), then in the files
/// it imports, as Dart does. Imports of files that were not read (other
/// packages, `dart:`) are not followed, so a name found nowhere is any
/// value.
class _Program {
  _Program(this.package);

  /// The app's package name, for `package:` imports of its `lib/`.
  final String? package;

  final files = <String, _File>{};
  final _byUnit = Expando<_File>();

  /// Library file → files of the library.
  final _members = <String, List<String>>{};

  /// Library file → imported files that were read, with their prefix and
  /// the names they show.
  /// A null path is a file that was not read.
  final _imports = <String, List<_Import>>{};

  void add(String path, CompilationUnit unit, SourceFile source) {
    final file = _File(path, unit, source);
    files[path] = file;
    _byUnit[unit] = file;
    unit.accept(_Declarations(file.decls));
    for (final member in unit.declarations) {
      if (_className(member) case final name?) file.classes.add(name);
    }
    classes.addAll(file.classes);
  }

  /// Every class, mixin and enum the files read declare. An extension type
  /// is left out: its value may be a string.
  final classes = <String>{};

  /// The name [member] declares if it is a class, mixin or enum.
  static String? _className(CompilationUnitMember member) {
    const modifiers = {
      'abstract',
      'base',
      'final',
      'interface',
      'sealed',
      'macro',
      'augment',
    };
    var t = member.firstTokenAfterCommentAndMetadata;
    while (modifiers.contains(t.lexeme)) {
      t = t.next!;
    }
    if (t.lexeme == 'mixin' && t.next?.lexeme == 'class') t = t.next!;
    if (t.lexeme != 'class' && t.lexeme != 'mixin' && t.lexeme != 'enum') {
      return null;
    }
    return t.next?.lexeme;
  }

  /// Whether a value of Dart [type] may be a string. A name that is not
  /// known (a type alias, a class of another package not listed here) may
  /// be one.
  bool maybeString(String type) {
    final t = type.replaceAll('?', '').trim();
    // A record or a function.
    if (t.startsWith('(') || RegExp(r'\bFunction\b').hasMatch(t)) return false;
    final base = t
        .replaceFirst(RegExp(r'<.*$', dotAll: true), '')
        .split('.')
        .last;
    return !_notStrings.contains(base) && !classes.contains(base);
  }

  /// Whether `ValueKey<type>` is surely another type than `ValueKey<String>`,
  /// which a scenario finds: keys are equal only with the same type.
  bool otherKeyType(String type) {
    final t = type.trim();
    if (t == 'String' || _typeParameter.hasMatch(t)) return false;
    final base = t.replaceAll('?', '');
    return t.endsWith('?') ||
        const {
          'Object',
          'dynamic',
          'Comparable',
          'Pattern',
        }.contains(base.replaceFirst(RegExp(r'<.*$', dotAll: true), '')) ||
        !maybeString(t);
  }

  /// The file [node] is in.
  _File? fileOf(AstNode node) {
    final unit = node.root;
    return unit is CompilationUnit ? _byUnit[unit] : null;
  }

  /// Works out libraries and imports, once every file is added.
  void link() {
    for (final file in files.values) {
      for (final d in file.unit.directives) {
        if (d is! PartDirective) continue;
        final part = _resolve(d.uri.stringValue, file.path);
        if (files[part] case final partFile?) partFile.library = file.path;
      }
    }
    for (final file in files.values) {
      (_members[file.library] ??= []).add(file.path);
      if (file.library != file.path) continue;
      _imports[file.path] = [
        for (final d in file.unit.directives)
          if (d is ImportDirective) ..._importsOf(d, file.path, this),
      ];
    }
  }

  /// The files [d] may import, with its prefix. A conditional import
  /// (`import 'a.dart' if (dart.library.io) 'b.dart'`) may be any of its
  /// files: one that was not read is a null path, whose names are any
  /// value. A plain import of a file not read is left out, as a name found
  /// in a file read cannot also come from it.
  static Iterable<_Import> _importsOf(
    ImportDirective d,
    String from,
    _Program program,
  ) sync* {
    // `show a, b` and `hide c`, read from the source: the nodes differ
    // between analyzer versions.
    final combinators = [
      for (final c in d.combinators)
        (
          show: c.toSource().startsWith('show'),
          names: c
              .toSource()
              .replaceFirst(RegExp(r'^(show|hide)\s*'), '')
              .split(',')
              .map((n) => n.trim())
              .toSet(),
        ),
    ];
    bool shows(String name) =>
        combinators.every((c) => c.show == c.names.contains(name));
    final conditional = d.configurations.isNotEmpty;
    for (final uri in [d.uri, for (final c in d.configurations) c.uri]) {
      final path = program._resolve(uri.stringValue, from);
      if (path != null && program.files.containsKey(path)) {
        yield (prefix: d.prefix?.name, path: path, shows: shows);
      } else if (conditional) {
        yield (prefix: d.prefix?.name, path: null, shows: shows);
      }
    }
  }

  /// The path of the file [uri] in [from] names, relative to the root;
  /// null when it is not a file of the app.
  String? _resolve(String? uri, String from) {
    if (uri == null) return null;
    if (uri.startsWith('package:')) {
      final prefix = 'package:$package/';
      return package != null && uri.startsWith(prefix)
          ? 'lib/${uri.substring(prefix.length)}'
          : null;
    }
    if (uri.contains(':')) return null;
    return p.posix.normalize(p.posix.join(p.posix.dirname(from), uri));
  }

  /// The declarations [key] (`name` or `Class.name`) refers to from [from];
  /// null when the files read do not declare it, so it is not known.
  ///
  /// With [prefix], only the files imported with it are searched.
  List<_Decl>? lookup(String key, _File from, {String? prefix}) {
    final library = from.library;
    final wanted = prefix;
    if (prefix == null) {
      final own = [
        for (final path in _members[library] ?? [from.path])
          ...?files[path]?.decls[key],
      ];
      if (own.isNotEmpty) return own;
    }
    // A private name is never seen from another library.
    if (key.startsWith('_')) return null;
    final imported = <_Decl>[];
    var unread = false;
    // `Class.name` is shown or hidden by its class name.
    final shown = key.split('.').first;
    for (final (:prefix, :path, :shows)
        in _imports[library] ?? const <_Import>[]) {
      if (prefix != wanted || !shows(shown)) continue;
      if (path == null) {
        unread = true;
      } else {
        imported.addAll(files[path]?.decls[key] ?? const []);
      }
    }
    // A file a conditional import may take instead may declare it too.
    if (unread && imported.isNotEmpty) imported.add((value: null));
    return imported.isEmpty ? null : imported;
  }

  /// Whether [name] is an import prefix in [from]'s library, also of an
  /// import of a file that was not read.
  bool isPrefix(String name, _File from) {
    final library = files[from.library] ?? from;
    return library.unit.directives.any(
      (d) => d is ImportDirective && d.prefix?.name == name,
    );
  }
}

/// Collects a file's top-level variables and static fields.
class _Declarations extends RecursiveAstVisitor<void> {
  _Declarations(this.decls);

  final Map<String, List<_Decl>> decls;

  @override
  void visitTopLevelVariableDeclaration(TopLevelVariableDeclaration node) {
    _add(node.variables, '');
    super.visitTopLevelVariableDeclaration(node);
  }

  @override
  void visitFieldDeclaration(FieldDeclaration node) {
    final owner = _ownerName(node);
    if (node.isStatic && owner != null) _add(node.fields, '$owner.');
    super.visitFieldDeclaration(node);
  }

  void _add(VariableDeclarationList list, String owner) {
    final fixed = list.isConst || list.isFinal;
    for (final v in list.variables) {
      (decls['$owner${v.name.lexeme}'] ??= []).add((
        value: fixed ? v.initializer : null,
      ));
    }
  }

  /// The name of the class, mixin, enum or extension [node] is declared
  /// in, read from its tokens: the nodes that hold it differ between
  /// analyzer versions.
  static String? _ownerName(AstNode node) {
    AstNode? owner = node.parent;
    while (owner != null && owner is! CompilationUnitMember) {
      owner = owner.parent;
    }
    if (owner == null) return null;
    const keywords = {'class', 'mixin', 'enum', 'extension'};
    for (
      Token? t = owner.beginToken;
      t != null && t != owner.endToken;
      t = t.next
    ) {
      if (!keywords.contains(t.lexeme)) continue;
      var name = t.next;
      // `extension type Name(...)`.
      if (t.lexeme == 'extension' && name?.lexeme == 'type') name = name!.next;
      // `mixin class Name`.
      if (keywords.contains(name?.lexeme)) continue;
      return name?.lexeme;
    }
    return null;
  }
}

class _KeyFinder extends RecursiveAstVisitor<void> {
  _KeyFinder(
    this.file,
    this.program,
    this.byConstant,
    this.constants,
    this.keys,
  );

  final _File file;
  final _Program program;

  /// Constant name → identifier.
  final Map<String, String> byConstant;
  final Map<String, List<KeySite>> constants;
  final List<KeyUse> keys;

  /// Declarations being followed, so that `const a = b; const b = a;`
  /// ends.
  final _following = <Object>{};

  /// What is left of [_maxSteps] for the key being read.
  var _steps = 0;

  /// Whether a union left out a value that is not a string, since it was
  /// last cleared.
  var _dropped = false;

  KeySite _site(AstNode node) => KeySite(
    file.path,
    file.source.getLine(node.offset) + 1,
    node.toSource().replaceAll(RegExp(r'\s+'), ' '),
  );

  // `TestIds.loginSubmit`, and `ids.TestIds.loginSubmit` with a prefix.
  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    if (node.prefix.name == _constantsClass) {
      _constant(node.identifier.name, node);
    }
    super.visitPrefixedIdentifier(node);
  }

  @override
  void visitPropertyAccess(PropertyAccess node) {
    final target = node.target;
    if (target is PrefixedIdentifier &&
        target.identifier.name == _constantsClass) {
      _constant(node.propertyName.name, node);
    }
    super.visitPropertyAccess(node);
  }

  void _constant(String name, AstNode node) {
    final id = byConstant[name];
    if (id != null) (constants[id] ??= []).add(_site(node));
  }

  // `Key('x')` without `const` or `new` is a method call to the parser.
  @override
  void visitMethodInvocation(MethodInvocation node) {
    final target = node.target;
    final method = node.methodName.name;
    if (method == 'new') {
      // `Key.new('x')` and `foundation.Key.new('x')`: the unnamed
      // constructor.
      final type = switch (target) {
        SimpleIdentifier() => target.name,
        PrefixedIdentifier() => target.identifier.name,
        _ => null,
      };
      if (type != null) {
        _key(type, node.typeArguments, node.argumentList, node);
      }
    } else if (target == null || target is SimpleIdentifier) {
      _key(method, node.typeArguments, node.argumentList, node);
    }
    super.visitMethodInvocation(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final constructor = node.constructorName;
    // `Key.new(...)` is the unnamed constructor too.
    if (constructor.name == null || constructor.name!.name == 'new') {
      final type = constructor.type;
      // `Key`, or `foundation.Key` with a prefix.
      final name = type
          .toSource()
          .replaceFirst(RegExp(r'<.*$', dotAll: true), '')
          .replaceFirst('?', '')
          .split('.')
          .last;
      _key(name, type.typeArguments, node.argumentList, node);
    }
    super.visitInstanceCreationExpression(node);
  }

  /// Records `Key(value)` and `ValueKey(value)`: the keys `$(#name)` finds,
  /// which are `ValueKey<String>`.
  void _key(
    String name,
    TypeArgumentList? typeArguments,
    ArgumentList args,
    AstNode node,
  ) {
    if (name != 'Key' && name != 'ValueKey') return;
    if (args.arguments.length != 1) return;
    final value = args.arguments.single;
    // A named argument is not an expression in newer analyzer versions,
    // and an expression with a label in older ones.
    if (value is! Expression || _namedArgument.hasMatch(value.toSource())) {
      return;
    }
    final types = typeArguments?.arguments;
    // Keys are equal only with the same type: `ValueKey<int>(1)` and
    // `ValueKey<Object>('a')` are never the `ValueKey<String>` a scenario
    // finds. A type parameter (`ValueKey<T>`) may be `String`.
    if (types != null &&
        types.length == 1 &&
        program.otherKeyType(types.single.toSource())) {
      return;
    }
    // `Key(...)` only takes a string; `ValueKey(...)` takes anything, so a
    // value that is not a string is not a key a scenario can name.
    _steps = _maxSteps;
    _dropped = false;
    final strings = _strings(value);
    if (strings == null) return;
    keys.add(KeyUse(_site(node), strings));
  }

  /// The strings [e] can be, or null when it is not a string.
  _Strings _strings(Expression e) {
    if (--_steps < 0) return _anyString;
    switch (e) {
      case SimpleStringLiteral():
        return [
          [e.value],
        ];
      case AdjacentStrings():
        return _concat([for (final s in e.strings) _strings(s)]);
      case StringInterpolation():
        return _concat([
          for (final element in e.elements)
            switch (element) {
              InterpolationString() => [
                [element.value],
              ],
              InterpolationExpression() =>
                _strings(element.expression) ?? _anyString,
            },
        ]);
      case ParenthesizedExpression():
        return _strings(e.expression);
      case ConditionalExpression():
        return _unionOf([
          _strings(e.thenExpression),
          _strings(e.elseExpression),
        ]);
      case BinaryExpression() when e.operator.lexeme == '+':
        final outer = _dropped;
        _dropped = false;
        final left = _strings(e.leftOperand);
        // A branch of the left side that is not a string (`(f ? text :
        // builder) + 'x'`) may run another `+`.
        final mixed = _dropped;
        _dropped = outer || mixed;
        if (mixed && !_isStringLiteral(e.leftOperand)) return _anyString;
        if (left == null) {
          // `1 + i` is a number; a class of the app may define `+` to
          // give anything.
          return _isNumber(e.leftOperand) ? null : _anyString;
        }
        // The left operand decides which `+` runs: only `String`'s joins
        // the texts. A value known in full, or written as a string, is
        // one; anything else may have an `operator +` of its own.
        if (!_isStringLiteral(e.leftOperand) &&
            left.any((v) => v.contains(null))) {
          return _anyString;
        }
        return _concat([left, _strings(e.rightOperand) ?? _anyString]);
      case BinaryExpression() when e.operator.lexeme == '??':
        return _unionOf([_strings(e.leftOperand), _strings(e.rightOperand)]);
      case IntegerLiteral() ||
          DoubleLiteral() ||
          BooleanLiteral() ||
          NullLiteral() ||
          ListLiteral() ||
          SetOrMapLiteral() ||
          RecordLiteral() ||
          SymbolLiteral() ||
          FunctionExpression():
        return null;
      case InstanceCreationExpression():
        // `ValueKey(const Item(...))`: an object of the app's class, not a
        // string; `String.fromEnvironment(...)` or a type alias's
        // constructor may be one.
        final type = e.constructorName.type.toSource().replaceFirst(
          RegExp(r'<.*$', dotAll: true),
          '',
        );
        return program.maybeString(type) ? _anyString : null;
      case MethodInvocation()
          when _capitalized.hasMatch(e.methodName.name) &&
              !program.maybeString(e.methodName.name):
        // `ValueKey(Item(...))` without `const` or `new` is a call to the
        // parser.
        return null;
      case SimpleIdentifier():
        return _named(e.name, e);
      case PrefixedIdentifier():
        final prefix = e.prefix.name;
        final name = e.identifier.name;
        final from = program.fileOf(e);
        // `data.id` where `data` is a parameter or a variable: a field of
        // a value, even if an import has the prefix `data`.
        if (from == null || _isLocal(prefix, e)) return _anyString;
        // `consts.submit`: a top-level constant imported with a prefix.
        if (program.isPrefix(prefix, from)) {
          return _declared(program.lookup(name, from, prefix: prefix));
        }
        // `Ids.submit`: a static constant of the app's class `Ids`;
        // `item.id`: not known.
        return _capitalized.hasMatch(prefix)
            ? _declared(program.lookup('$prefix.$name', from))
            : _anyString;
      case PropertyAccess():
        // `consts.Ids.submit`, with an import prefix.
        final target = e.target;
        final from = program.fileOf(e);
        if (from != null &&
            target is PrefixedIdentifier &&
            !_isLocal(target.prefix.name, e) &&
            program.isPrefix(target.prefix.name, from)) {
          return _declared(
            program.lookup(
              '${target.identifier.name}.${e.propertyName.name}',
              from,
              prefix: target.prefix.name,
            ),
          );
        }
        return _anyString;
      default:
        // A call, a property, ...: the syntax says nothing about its value.
        return _anyString;
    }
  }

  /// The strings a variable named [name] can hold, looked up from the use
  /// outwards: parameters and local variables, then the library and what
  /// it imports.
  _Strings _named(String name, AstNode use) {
    for (AstNode? node = use.parent; node != null; node = node.parent) {
      final local = _local(name, node, use);
      if (local != null) return local.$1;
    }
    // A pattern variable (`case final String id:`), a catch parameter or a
    // declaration this lookup does not follow may hide the library's: its
    // value is not known.
    if (_declaresLocally(name, use)) return _anyString;
    final from = program.fileOf(use);
    return from == null ? _anyString : _declared(program.lookup(name, from));
  }

  /// Whether the top-level declaration [use] is in declares [name] inside
  /// it, anywhere.
  static bool _declaresLocally(String name, AstNode use) {
    AstNode? member = use;
    while (member != null && member is! CompilationUnitMember) {
      member = member.parent;
    }
    if (member == null || member is TopLevelVariableDeclaration) return false;
    final finder = _LocalNames(name);
    member.accept(finder);
    return finder.found;
  }

  /// Whether [name] is declared around [use] (a parameter, a local
  /// variable, a field of the class), hiding an import prefix or a class of
  /// that name.
  bool _isLocal(String name, AstNode use) {
    for (AstNode? node = use.parent; node != null; node = node.parent) {
      if (_local(name, node, use) != null) return true;
    }
    return false;
  }

  /// The strings [decls] can hold: any string when they are not known or
  /// can change. Two declarations (in two imported files) give the values
  /// of both.
  _Strings _declared(List<_Decl>? decls) {
    if (decls == null) return _anyString;
    final values = <_Strings>[];
    for (final d in decls) {
      final value = d.value;
      if (value == null || !_following.add(value)) {
        values.add(_anyString);
        continue;
      }
      try {
        values.add(_strings(value));
      } finally {
        _following.remove(value);
      }
    }
    return _unionOf(values);
  }

  /// A declaration of [name] directly in [scope], if any; the record holds
  /// what it can be.
  (_Strings,)? _local(String name, AstNode scope, AstNode use) {
    FormalParameterList? params;
    switch (scope) {
      case FunctionExpression():
        params = scope.parameters;
      case MethodDeclaration():
        params = scope.parameters;
      case ConstructorDeclaration():
        params = scope.parameters;
      case Block():
        for (final statement in scope.statements) {
          if (statement is VariableDeclarationStatement) {
            final found = _variable(name, statement.variables);
            if (found != null) return found;
          }
        }
      case ForStatement():
        final found = _loop(name, scope.forLoopParts);
        if (found != null) return found;
      // `for` in a collection: `[for (final item in items) ...]`.
      case ForElement():
        final found = _loop(name, scope.forLoopParts);
        if (found != null) return found;
      case ClassDeclaration():
        for (final field in _fields(scope)) {
          final found = _variable(name, field.fields);
          if (found != null) return found;
        }
      default:
        break;
    }
    if (params == null) return null;
    final list = params.parameters;
    for (var i = 0; i < list.length; i++) {
      final param = list[i];
      if (param.name?.lexeme != name) continue;
      final type = parameterTypeOf(param);
      // `this.id`: the field's type is not looked up.
      if (type != null && !type.endsWith('.')) return (_typed(type),);
      // `itemBuilder: (context, index)`: Flutter's builders pass the index
      // as an int, and `List.generate` its first parameter.
      if (_isIndex(scope, i)) return (null,);
      return (_anyString,);
    }
    return null;
  }

  /// What the loop variables of [parts] declare [name] as, if they do.
  (_Strings,)? _loop(String name, ForLoopParts parts) {
    if (parts is ForEachPartsWithDeclaration &&
        parts.loopVariable.name.lexeme == name) {
      return (_typed(parts.loopVariable.type?.toSource()),);
    }
    if (parts is ForPartsWithDeclarations) {
      return _variable(name, parts.variables);
    }
    return null;
  }

  /// What [list] declares [name] as, if it does.
  (_Strings,)? _variable(String name, VariableDeclarationList list) {
    for (final v in list.variables) {
      if (v.name.lexeme != name) continue;
      final type = list.type?.toSource();
      if (type != null && !program.maybeString(type)) return (null,);
      final init = v.initializer;
      // A variable that can change, or has no value here: not known.
      if (init == null || (!list.isConst && !list.isFinal)) {
        return (_anyString,);
      }
      if (!_following.add(init)) return (_anyString,);
      try {
        return (_strings(init),);
      } finally {
        _following.remove(init);
      }
    }
    return null;
  }

  _Strings _typed(String? type) =>
      type == null || program.maybeString(type) ? _anyString : null;

  /// A union that notes when a branch that is not a string was left out,
  /// for `+`.
  _Strings _unionOf(List<_Strings> parts) {
    if (parts.contains(null) && parts.any((p) => p != null)) _dropped = true;
    return _union(parts);
  }

  /// The fields declared in class [node], found without naming the nodes
  /// between, which differ between analyzer versions.
  static Iterable<FieldDeclaration> _fields(AstNode node) sync* {
    for (final child in node.childEntities) {
      if (child is FieldDeclaration) {
        yield child;
      } else if (child is AstNode &&
          child is! FunctionBody &&
          child is! MethodDeclaration &&
          child is! ConstructorDeclaration) {
        yield* _fields(child);
      }
    }
  }

  /// Whether parameter [i] of [scope] is an index Flutter or Dart passes as
  /// an int.
  static bool _isIndex(AstNode scope, int i) {
    if (scope is! FunctionExpression) return false;
    final parent = scope.parent;
    // A named argument: `itemBuilder: (context, index) => ...`.
    if (parent != null &&
        parent is! ArgumentList &&
        parent.beginToken.next?.lexeme == ':') {
      final name = parent.beginToken.lexeme;
      return i == 1 && (name == 'itemBuilder' || name == 'separatorBuilder');
    }
    if (parent is ArgumentList) {
      final call = parent.parent;
      return i == 0 &&
          call is MethodInvocation &&
          call.methodName.name == 'generate' &&
          call.target is SimpleIdentifier &&
          (call.target! as SimpleIdentifier).name == 'List';
    }
    return false;
  }

  static bool _isStringLiteral(Expression e) => switch (e) {
    SimpleStringLiteral() || AdjacentStrings() || StringInterpolation() => true,
    ParenthesizedExpression() => _isStringLiteral(e.expression),
    _ => false,
  };

  static bool _isNumber(Expression e) => switch (e) {
    IntegerLiteral() || DoubleLiteral() => true,
    ParenthesizedExpression() => _isNumber(e.expression),
    _ => false,
  };
}

/// A class name, by Dart's naming convention.
final _capitalized = RegExp(r'^_?[A-Z]');

/// A type parameter's name, by convention one capital letter, maybe with a
/// digit or one more letter (`T`, `K2`).
final _typeParameter = RegExp(r'^[A-Z]\w?$');

/// The start of a named argument's source: `value: ...`.
final _namedArgument = RegExp(r'^[A-Za-z_$][\w$]*\s*:');

/// The class of the generated constants (`emitTestIds`).
const _constantsClass = 'TestIds';

/// Types of Dart and Flutter whose values are never strings.
const _notStrings = {
  'int',
  'double',
  'num',
  'bool',
  'Null',
  'void',
  'Never',
  'List',
  'Map',
  'Set',
  'Iterable',
  'Record',
  'Enum',
  'Type',
  'Symbol',
  'Duration',
  'DateTime',
  'Uri',
  'BigInt',
  'RegExp',
  'Future',
  'Stream',
  'Widget',
  'Color',
  'Key',
  'BuildContext',
};

/// Names of variables declared inside a declaration: parameters, local and
/// pattern variables, loop and catch variables.
class _LocalNames extends GeneralizingAstVisitor<void> {
  _LocalNames(this.name);

  final String name;
  var found = false;

  @override
  void visitNode(AstNode node) {
    if (found) return;
    final declared = switch (node) {
      DeclaredVariablePattern() => node.name,
      CatchClauseParameter() => node.name,
      DeclaredIdentifier() => node.name,
      VariableDeclaration() => node.name,
      FormalParameter() => node.name,
      _ => null,
    };
    if (declared?.lexeme == name) {
      found = true;
      return;
    }
    super.visitNode(node);
  }
}

_Strings _concat(List<_Strings> parts) {
  var result = <List<String?>>[[]];
  for (final part in parts) {
    final alternatives = part ?? _anyString;
    result = [
      for (final r in result)
        for (final a in alternatives) _join(r, a),
    ];
    if (result.length > _maxAlternatives) return _anyString;
  }
  return result;
}

/// [a] followed by [b], with neighbouring wildcards and texts merged.
List<String?> _join(List<String?> a, List<String?> b) {
  final out = [...a];
  for (final s in b) {
    if (out.isNotEmpty) {
      final last = out.last;
      if (s == null && last == null) continue;
      if (s != null && last != null) {
        out[out.length - 1] = last + s;
        continue;
      }
    }
    out.add(s);
  }
  return out;
}

_Strings _union(List<_Strings> parts) {
  final known = [for (final part in parts) ?part];
  if (known.isEmpty) return null;
  final result = [for (final part in known) ...part];
  return result.length > _maxAlternatives ? _anyString : result;
}
