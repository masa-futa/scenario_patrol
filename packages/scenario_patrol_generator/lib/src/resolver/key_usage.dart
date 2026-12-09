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
    final parsed = parseString(content: content, throwIfDiagnostics: false);
    program.add(relative, parsed.unit, SourceFile.fromString(content));
    // What the parser could not read may hold calls and assignments.
    if (parsed.errors.isNotEmpty) program.files[relative]!.broken = true;
  }
  program.link();
  // Every file of the app's `lib/` was read: no call of a constructor of
  // a class there can be missed.
  program.wholeLib =
      dirs.any((d) {
        final dir = p.posix.normalize(d.replaceAll(r'\', '/'));
        return dir == 'lib' || dir == '.';
      }) &&
      !unreadable.keys.any((k) => k == 'lib' || k.startsWith('lib/')) &&
      !program.files.values.any((f) => f.broken && f.path.startsWith('lib/'));

  final constants = <String, List<KeySite>>{};
  final keys = <KeyUse>[];
  for (final file in program.files.values) {
    file.unit.accept(_KeyFinder(file, program, byConstant, constants, keys));
    keys.addAll(_shorthandKeys(file));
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

/// A variable that can stand for a value: a top-level variable, a static
/// field or an enum value.
///
/// [value] is null when it has none or can change. [notString] marks an
/// enum value. [mutable] is set for a private `var` with a value: the file
/// it is declared in and its name, since it keeps that value unless its
/// library assigns it.
typedef _Decl = ({
  Expression? value,
  bool notString,
  (String file, String name)? mutable,
});

/// A declaration whose value is not known.
const _Decl _unknown = (value: null, notString: false, mutable: null);

/// An import or export of a file: its prefix, the file (null for one that
/// was not read), and whether it shows a name.
typedef _Import = ({
  String? prefix,
  String? path,
  bool Function(String name) shows,
});

/// A name declared around a use: what it can hold, worked out only when
/// asked, and its type as written, if any.
typedef _Local = ({_Strings Function() value, String? type});

/// A call of a constructor, or of what may be one: the class name, the
/// constructor name (null for the unnamed one) and the arguments.
typedef _Creation = ({String type, String? constructor, ArgumentList args});

/// A parsed Dart file.
class _File {
  _File(this.path, this.unit, this.source);

  final String path;
  final CompilationUnit unit;
  final SourceFile source;

  /// The file of the library this one is part of; itself when it is not a
  /// part, or its library is not among the files read.
  late String library = path;

  /// Top-level variables by name, and static fields and enum values by
  /// `Class.name`.
  final decls = <String, List<_Decl>>{};

  /// The classes it declares (not mixins or enums), by name.
  final classInfos = <String, _Class>{};

  /// Every type it declares: classes, mixins, enums, extension types and
  /// type aliases.
  final types = <String>{};

  /// Whether it has syntax errors: the parser may have left out part of it.
  var broken = false;

  /// What the types it declares are, by name, for [_Program.maybeString].
  final typeDecls = <String, _TypeDecl>{};
}

/// A type a file declares: a class, mixin or enum (never a string), an
/// extension type (may be a string), or a type alias of [target].
typedef _TypeDecl = ({bool notString, TypeAnnotation? target});

/// A class declared in a file read.
class _Class {
  _Class(this.name, this.file);

  final String name;
  final _File file;

  /// The class it extends, as written (`State<MyButton>`).
  String? superclass;

  /// Instance fields, by name.
  final fields = <String, (VariableDeclarationList, VariableDeclaration)>{};

  /// Every member it declares: fields, getters, setters and methods.
  final members = <String>{};

  final constructors = <ConstructorDeclaration>[];

  /// The names of its constructors, `new` for the unnamed one.
  Set<String> get constructorNames => {
    for (final c in constructors) c.name?.lexeme ?? 'new',
  };
}

/// The files read, and how their names refer to each other: a name is
/// looked up in its own library (the file and its parts), then in the files
/// it imports and what they export, as Dart does. Imports of files that
/// were not read (other packages, `dart:`) are not followed, so a name
/// found nowhere is any value.
class _Program {
  _Program(this.package);

  /// The app's package name, for `package:` imports of its `lib/`.
  final String? package;

  final files = <String, _File>{};
  final _byUnit = Expando<_File>();
  final _byClass = Expando<_Class>();

  /// Library file → files of the library.
  final _members = <String, List<String>>{};

  /// Library file → imported files, with their prefix and the names they
  /// show. A null path is a file that was not read.
  final _imports = <String, List<_Import>>{};

  /// Library file → exported files, as for [_imports].
  final _exports = <String, List<_Import>>{};

  /// Type aliases (`typedef ScreenId = String;`) → the types they stand
  /// for, from every file read.
  final aliases = <String, List<String>>{};

  /// Names written in an `extends`, `implements`, `with` or `on` clause:
  /// classes that may have subtypes.
  final _supertypes = <String>{};

  /// Calls of constructors, by class name.
  final _creations = <String, List<_Creation>>{};

  /// `Class.name` written without a call (a tear-off such as `Item.new`, or
  /// a static member), by class name.
  final _references = <String, Set<String>>{};

  /// Classes whose constructor is named outside a call (a redirecting
  /// factory, a tear-off).
  final _constructorReferences = <String>{};

  /// Library file → the names its files assign to.
  final _assigned = <String, Set<String>>{};

  void add(String path, CompilationUnit unit, SourceFile source) {
    final file = _File(path, unit, source);
    files[path] = file;
    _byUnit[unit] = file;
    unit.accept(_Declarations(path, file.decls));
    unit.accept(_TypeParameters(typeParameters));
    for (Token? t = unit.beginToken; t != null && !t.isEof; t = t.next) {
      if (_isShorthand(t)) shorthands.add(t.next!.lexeme);
    }
    for (final member in unit.declarations) {
      if (_typeName(member) case final name?) {
        file.types.add(name);
        file.typeDecls[name] = switch (member) {
          GenericTypeAlias() => (notString: false, target: member.type),
          FunctionTypeAlias() => (notString: true, target: null),
          // An extension type may stand for a string.
          _ when _className(member) == null => (notString: false, target: null),
          _ => (notString: true, target: null),
        };
      }
      if (_className(member) case final name?) {
        if (member is ClassDeclaration) {
          final c = _Class(name, file);
          _readClass(c, member);
          file.classInfos[name] = c;
          _byClass[member] = c;
        }
      }
      if (member is GenericTypeAlias) {
        (aliases[member.name.lexeme] ??= []).add(member.type.toSource());
      } else if (member is FunctionTypeAlias) {
        (aliases[member.name.lexeme] ??= []).add('Function');
      }
    }
  }

  /// Names of type parameters declared anywhere (`class Cell<Item>`): such
  /// a name may stand for any type, whatever class has it too.
  final typeParameters = <String>{};

  /// Dot shorthands (`.new(...)`, `.named`) written anywhere: the class
  /// they make is not known, so a class with a constructor of that name
  /// is not followed.
  final shorthands = <String>{};

  /// The name of the type [member] declares, if it declares one.
  static String? _typeName(CompilationUnitMember member) {
    if (_className(member) case final name?) return name;
    if (member is TypeAlias) return member.name.lexeme;
    final t = member.firstTokenAfterCommentAndMetadata;
    if (t.lexeme == 'extension' && t.next?.lexeme == 'type') {
      var name = t.next!.next;
      if (name?.lexeme == 'const') name = name!.next;
      return name?.lexeme;
    }
    return null;
  }

  /// Reads the members of class [node] into [c].
  static void _readClass(_Class c, ClassDeclaration node) {
    for (final member in _classMembers(node)) {
      // Not a `switch`: newer analyzer versions have more kinds of member.
      if (member is FieldDeclaration) {
        for (final v in member.fields.variables) {
          c.members.add(v.name.lexeme);
          if (!member.isStatic) c.fields[v.name.lexeme] = (member.fields, v);
        }
      } else if (member is MethodDeclaration) {
        c.members.add(member.name.lexeme);
      } else if (member is ConstructorDeclaration) {
        c.constructors.add(member);
      }
    }
    c.superclass = _clauseTypes<ExtendsClause>(node).firstOrNull;
  }

  /// The types the [T] clauses of [node] name, as written, without looking
  /// into the class body.
  static Iterable<String> _clauseTypes<T extends AstNode>(AstNode node) sync* {
    for (final child in node.childEntities) {
      if (child is T) {
        for (final type in child.childEntities) {
          if (type is NamedType) yield type.toSource();
        }
      } else if (child is AstNode &&
          child is! ClassMember &&
          child is! FunctionBody) {
        yield* _clauseTypes<T>(child);
      }
    }
  }

  /// The class [node] declares, if it is a class of the files read.
  _Class? classOfNode(AstNode node) => _byClass[node];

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

  /// Whether a value of Dart [type], written at [at], may be a string. The
  /// name is looked up from [at]'s library, as Dart does: a class, mixin or
  /// enum it sees is not a string, a type alias stands for its type. A name
  /// it does not see may be one, unless it is one of Dart's and Flutter's
  /// own types that are not ([_notStrings]); a type parameter's name may be
  /// any type.
  bool maybeString(String type, AstNode at, [int depth = 0]) {
    final t = type.replaceAll('?', '').trim();
    // A record or a function.
    if (t.startsWith('(') || RegExp(r'\bFunction\b').hasMatch(t)) return false;
    final (prefix, name) = _splitType(t);
    if (typeParameters.contains(name)) return true;
    final decls = _typeDecls(name, prefix, at);
    if (decls == null) return true;
    if (decls.isNotEmpty) {
      return decls.any(
        (d) => switch (d.target) {
          final target? =>
            depth > 8 || maybeString(target.toSource(), target, depth + 1),
          null => !d.notString,
        },
      );
    }
    return !_notStrings.contains(name);
  }

  /// Whether `ValueKey<type>`, written at [at], is surely another type than
  /// `ValueKey<String>`, which a scenario finds: keys are equal only with
  /// the same type.
  bool otherKeyType(String type, AstNode at, [int depth = 0]) {
    final t = type.trim();
    final nullable = t.endsWith('?');
    final (prefix, name) = _splitType(t.replaceAll('?', ''));
    // A type parameter (`ValueKey<T>`) may be `String`.
    if (typeParameters.contains(name) || _typeParameter.hasMatch(t)) {
      return false;
    }
    final decls = _typeDecls(name, prefix, at);
    if (decls == null) return false;
    if (decls.isNotEmpty) {
      return depth <= 8 &&
          decls.every(
            (d) => switch (d.target) {
              final target? => otherKeyType(
                nullable ? '${target.toSource()}?' : target.toSource(),
                target,
                depth + 1,
              ),
              // A class of the app, or an extension type, which may stand
              // for `String`.
              null => d.notString,
            },
          );
    }
    if (name == 'String') return nullable;
    return nullable ||
        const {'Object', 'dynamic', 'Comparable', 'Pattern'}.contains(name) ||
        !maybeString(t, at, depth);
  }

  /// The types named [name] that [at]'s library sees, with the import
  /// [prefix] if any; null when a file that was not read may declare it.
  List<_TypeDecl>? _typeDecls(String name, String? prefix, AstNode at) {
    final from = fileOf(at);
    if (from == null) return null;
    final (found, unread) = _visible<_TypeDecl>(
      name,
      from,
      prefix,
      (file) => [?file.typeDecls[name]],
    );
    return unread ? null : found;
  }

  /// The file [node] is in.
  _File? fileOf(AstNode node) {
    final unit = node.root;
    return unit is CompilationUnit ? _byUnit[unit] : null;
  }

  /// Works out libraries, imports, exports and the calls of constructors,
  /// once every file is added.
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
      file.unit.accept(_Uses(this));
      if (file.library != file.path) continue;
      _imports[file.path] = [
        for (final d in file.unit.directives)
          if (d is ImportDirective) ..._namespacesOf(d, file.path),
      ];
      _exports[file.path] = [
        for (final d in file.unit.directives)
          if (d is ExportDirective) ..._namespacesOf(d, file.path),
      ];
    }
  }

  /// The files [d] may import or export, with its prefix. A conditional
  /// import or export (`import 'a.dart' if (dart.library.io) 'b.dart'`)
  /// may be any of its files: one that was not read is a null path, whose
  /// names are any value. A plain import or export of a file not read is
  /// left out, as a name found in a file read cannot also come from it.
  Iterable<_Import> _namespacesOf(NamespaceDirective d, String from) sync* {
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
    final prefix = d is ImportDirective ? d.prefix?.name : null;
    final conditional = d.configurations.isNotEmpty;
    for (final uri in [d.uri, for (final c in d.configurations) c.uri]) {
      final path = _resolve(uri.stringValue, from);
      if (path != null && files.containsKey(path)) {
        yield (prefix: prefix, path: path, shows: shows);
      } else if (conditional) {
        yield (prefix: prefix, path: null, shows: shows);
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

  /// What [from] sees of the name [shown] through [pick]: its own library
  /// first (without [prefix]), then the files imported with [prefix] and
  /// what they export. The flag is set when a conditional import or export
  /// may take a file that was not read instead.
  (List<T>, bool) _visible<T>(
    String shown,
    _File from,
    String? prefix,
    List<T> Function(_File file) pick,
  ) {
    if (prefix == null) {
      final own = [
        for (final path in _members[from.library] ?? [from.path])
          if (files[path] case final file?) ...pick(file),
      ];
      if (own.isNotEmpty) return (own, false);
    }
    // A private name is never seen from another library.
    if (shown.startsWith('_')) return (const [], false);
    final imported = <T>[];
    var unread = false;
    final seen = <String>{};
    for (final i in _imports[from.library] ?? const <_Import>[]) {
      if (i.prefix != prefix || !i.shows(shown)) continue;
      if (i.path case final path?) {
        final (found, maybe) = _exported(path, shown, pick, seen);
        imported.addAll(found);
        unread = unread || maybe;
      } else {
        unread = true;
      }
    }
    return (imported, unread);
  }

  /// What library [library] gives files that import it: its own
  /// declarations (also in its parts) and those of the files it exports.
  (List<T>, bool) _exported<T>(
    String library,
    String shown,
    List<T> Function(_File file) pick,
    Set<String> seen,
  ) {
    if (!seen.add(library)) return (const [], false);
    final found = [
      for (final path in _members[library] ?? [library])
        if (files[path] case final file?) ...pick(file),
    ];
    // The library's own declaration hides an exported one of that name.
    if (found.isNotEmpty) return (found, false);
    var unread = false;
    for (final e in _exports[library] ?? const <_Import>[]) {
      if (!e.shows(shown)) continue;
      if (e.path case final path?) {
        final (more, maybe) = _exported(path, shown, pick, seen);
        found.addAll(more);
        unread = unread || maybe;
      } else {
        unread = true;
      }
    }
    return (found, unread);
  }

  /// The declarations [key] (`name` or `Class.name`) refers to from [from];
  /// null when the files read do not declare it, so it is not known.
  ///
  /// With [prefix], only the files imported with it are searched.
  List<_Decl>? lookup(String key, _File from, {String? prefix}) {
    // `Class.name` is shown or hidden by its class name.
    final (found, unread) = _visible<_Decl>(
      key.split('.').first,
      from,
      prefix,
      (file) => file.decls[key] ?? const [],
    );
    if (found.isEmpty) return null;
    // A file a conditional import may take instead may declare it too.
    return unread ? <_Decl>[...found, _unknown] : found;
  }

  /// The class named [name] from [from], with the import [prefix] if any;
  /// null when it is not one class of the files read.
  _Class? lookupClass(String name, _File from, {String? prefix}) {
    if (typeParameters.contains(name)) return null;
    // An enum, mixin, extension type or alias of the library hides an
    // imported class of the same name.
    if (prefix == null) {
      for (final path in _members[from.library] ?? [from.path]) {
        if (files[path] case final file? when file.types.contains(name)) {
          return file.classInfos[name];
        }
      }
    }
    final (found, unread) = _visible(
      name,
      from,
      prefix,
      (file) => [?file.classInfos[name]],
    );
    return found.length == 1 && !unread ? found.single : null;
  }

  /// Whether [name] is an import prefix in [from]'s library, also of an
  /// import of a file that was not read.
  bool isPrefix(String name, _File from) {
    final library = files[from.library] ?? from;
    return library.unit.directives.any(
      (d) => d is ImportDirective && d.prefix?.name == name,
    );
  }

  /// Whether the whole of the app's `lib/` was read.
  var wholeLib = false;

  /// Whether every file of the library of [path] was read: its library
  /// file and all its parts.
  bool libraryComplete(String path) {
    final library = files[files[path]?.library ?? path];
    if (library == null ||
        library.unit.directives.any((d) => d is PartOfDirective)) {
      return false;
    }
    return library.unit.directives.whereType<PartDirective>().every(
          (d) => files.containsKey(_resolve(d.uri.stringValue, library.path)),
        ) &&
        !(_members[library.path] ?? const []).any(
          (m) => files[m]?.broken ?? true,
        );
  }

  /// Whether private variable [name] of the library of [path] keeps its
  /// first value: every file of the library was read, and none assigns it.
  bool keepsValue(String path, String name) =>
      libraryComplete(path) && !assignedIn(path).contains(name);

  /// Whether every object of [c] is made by a constructor call the files
  /// read show, so that its fields can be followed. Two things must hold.
  /// No other package can use it: it is private, or in the app's own
  /// `lib/`, which nothing imports. And every place that could use it was
  /// read: its whole library for a private class, the whole of `lib/` for
  /// another. Then it must have no subtypes (no class names it in
  /// `extends`, `implements`, `with` or `on`), no type alias may stand for
  /// it, and no constructor of it may be torn off, redirected to, or
  /// written as a dot shorthand.
  bool followable(_Class c) {
    final private = c.name.startsWith('_');
    if (!private && !c.file.path.startsWith('lib/')) return false;
    if (!libraryComplete(c.file.path) || !private && !wholeLib) return false;
    if (_supertypes.contains(c.name) ||
        _constructorReferences.contains(c.name)) {
      return false;
    }
    for (final targets in aliases.values) {
      if (targets.any((t) => _baseName(t) == c.name)) return false;
    }
    final names = c.constructorNames;
    if (names.any(shorthands.contains)) return false;
    return !(_references[c.name]?.any(names.contains) ?? false);
  }

  /// The arguments of every call of [c]'s constructor [name] (`new` for the
  /// unnamed one) in the files read. Calls of another class of the same
  /// name are included too, which only adds values.
  Iterable<ArgumentList> callsOf(_Class c, String name) sync* {
    final names = c.constructorNames;
    for (final call in _creations[c.name] ?? const <_Creation>[]) {
      final constructor = call.constructor ?? 'new';
      // `Item.of(...)` that is not a constructor is a static method.
      if (!names.contains(constructor)) continue;
      if (constructor == name) yield call.args;
    }
  }

  /// The names assigned anywhere in the library of [path].
  Set<String> assignedIn(String path) {
    final library = files[path]?.library ?? path;
    return _assigned[library] ??= {
      for (final member in _members[library] ?? [library])
        if (files[member] case final file?) ..._assignedNames(file.unit),
    };
  }
}

/// Collects a file's top-level variables, static fields and enum values.
class _Declarations extends RecursiveAstVisitor<void> {
  _Declarations(this.path, this.decls);

  final String path;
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

  // A top-level getter or function hides an imported name too; its value
  // is not known.
  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    if (node.parent is CompilationUnit) {
      (decls[node.name.lexeme] ??= []).add(_unknown);
    }
    super.visitFunctionDeclaration(node);
  }

  // A static getter or method: `Screen.home` may be one.
  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    final owner = _ownerName(node);
    if (node.isStatic && owner != null) {
      (decls['$owner.${node.name.lexeme}'] ??= []).add(_unknown);
    }
    super.visitMethodDeclaration(node);
  }

  // `Screen.home` of `enum Screen { home }` is never a string.
  @override
  void visitEnumConstantDeclaration(EnumConstantDeclaration node) {
    final owner = _ownerName(node);
    if (owner != null) {
      (decls['$owner.${node.name.lexeme}'] ??= []).add((
        value: null,
        notString: true,
        mutable: null,
      ));
    }
    super.visitEnumConstantDeclaration(node);
  }

  void _add(VariableDeclarationList list, String owner) {
    final fixed = list.isConst || list.isFinal;
    for (final v in list.variables) {
      final name = v.name.lexeme;
      final init = v.initializer;
      (decls['$owner$name'] ??= []).add(switch (init) {
        _ when fixed => (value: init, notString: false, mutable: null),
        // Only its library can assign a private variable.
        final Expression init when name.startsWith('_') => (
          value: init,
          notString: false,
          mutable: (path, name),
        ),
        _ => _unknown,
      });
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

/// Collects how a file uses classes: calls of constructors, constructors
/// named outside a call, and supertypes.
class _Uses extends RecursiveAstVisitor<void> {
  _Uses(this.program);

  final _Program program;

  void _call(String type, String? constructor, ArgumentList args) {
    (program._creations[type] ??= []).add((
      type: type,
      constructor: constructor == 'new' ? null : constructor,
      args: args,
    ));
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final constructor = node.constructorName;
    final type = constructor.type.toSource().replaceFirst(
      RegExp(r'<.*$', dotAll: true),
      '',
    );
    final parts = type.split('.');
    _call(parts.last, constructor.name?.name, node.argumentList);
    // Without types, `const a.b()` may be `Item.named` as well as
    // `ui.Item`.
    if (constructor.name == null && parts.length == 2) {
      _call(parts.first, parts.last, node.argumentList);
    }
    super.visitInstanceCreationExpression(node);
  }

  // `Item(...)`, `Item.named(...)`, `ui.Item(...)` and `ui.Item.named(...)`
  // without `const` or `new` are method calls to the parser.
  @override
  void visitMethodInvocation(MethodInvocation node) {
    final target = node.target;
    final method = node.methodName.name;
    // Any name may be a class (`_box`, `$Box`): calls of a name that is not
    // a class, or of a static method, are left out by [_Program.callsOf].
    switch (target) {
      case null:
        _call(method, null, node.argumentList);
      case SimpleIdentifier():
        // `Item.named(...)`, or `ui.Item(...)` with an import prefix.
        _call(target.name, method, node.argumentList);
        _call(method, null, node.argumentList);
      case PrefixedIdentifier():
        _call(target.identifier.name, method, node.argumentList);
      default:
        break;
    }
    super.visitMethodInvocation(node);
  }

  // A constructor named outside `Item(...)`: a tear-off, or the target of a
  // redirecting factory.
  @override
  void visitConstructorName(ConstructorName node) {
    if (node.parent is! InstanceCreationExpression) {
      program._constructorReferences.add(_baseName(node.type.toSource()));
    }
    super.visitConstructorName(node);
  }

  // `Item.new` and `Item.named` without a call.
  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    (program._references[node.prefix.name] ??= {}).add(node.identifier.name);
    super.visitPrefixedIdentifier(node);
  }

  // `ui.Item.new` and `Item<int>.new`.
  @override
  void visitPropertyAccess(PropertyAccess node) {
    if (node.target case final target?) {
      (program._references[_baseName(target.toSource())] ??= {}).add(
        node.propertyName.name,
      );
    }
    super.visitPropertyAccess(node);
  }

  @override
  void visitExtendsClause(ExtendsClause node) {
    _supertypes(node);
    super.visitExtendsClause(node);
  }

  @override
  void visitImplementsClause(ImplementsClause node) {
    _supertypes(node);
    super.visitImplementsClause(node);
  }

  @override
  void visitWithClause(WithClause node) {
    _supertypes(node);
    super.visitWithClause(node);
  }

  @override
  void visitMixinOnClause(MixinOnClause node) {
    _supertypes(node);
    super.visitMixinOnClause(node);
  }

  // `class B = A with M;`.
  @override
  void visitClassTypeAlias(ClassTypeAlias node) {
    _supertypes(node);
    super.visitClassTypeAlias(node);
  }

  /// Records the types [node] names directly, not its type arguments:
  /// `extends State<MyButton>` gives `MyButton` no subtype.
  void _supertypes(AstNode node) {
    for (final child in node.childEntities) {
      if (child is NamedType) {
        program._supertypes.add(_baseName(child.toSource()));
      }
    }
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

  /// Scope → the names assigned in it.
  final _assignedNamesIn = Expando<Set<String>>();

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
      // `Key`, or `foundation.Key` with a prefix. Without types,
      // `const Key.new(...)` reads as a type named `Key.new`.
      final parts = type
          .toSource()
          .replaceFirst(RegExp(r'<.*$', dotAll: true), '')
          .replaceAll('?', '')
          .split('.');
      final name = parts.length > 1 && parts.last == 'new'
          ? parts[parts.length - 2]
          : parts.last;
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
    // finds. A type parameter (`ValueKey<T>`) may be `String`. Without a
    // type argument, `ValueKey` takes it from the type the value is given
    // to: `final ValueKey<Object> k = ValueKey('a')` is a
    // `ValueKey<Object>`. `Key(...)` is always a `ValueKey<String>`.
    final type = types != null
        ? (types.length == 1 ? types.single.toSource() : null)
        : name == 'ValueKey'
        ? _contextKeyType(node)
        : null;
    if (type != null && program.otherKeyType(type, node)) return;
    // `Key(...)` only takes a string; `ValueKey(...)` takes anything, so a
    // value that is not a string is not a key a scenario can name.
    _steps = _maxSteps;
    _dropped = false;
    final strings = _strings(value);
    if (strings == null) return;
    keys.add(KeyUse(_site(node), strings));
  }

  /// The type argument of `ValueKey<X>` that [node] is given to, when the
  /// syntax shows it: the declared type of the variable it initializes, or
  /// the return type of the function it is returned from, also through
  /// parentheses and `? :`.
  static String? _contextKeyType(AstNode node) {
    var child = node;
    var parent = node.parent;
    while (parent is ParenthesizedExpression ||
        parent is ConditionalExpression && parent.condition != child) {
      child = parent!;
      parent = parent.parent;
    }
    final String? type;
    switch (parent) {
      case VariableDeclaration() when parent.initializer == child:
        final list = parent.parent;
        type = list is VariableDeclarationList ? list.type?.toSource() : null;
      case ExpressionFunctionBody():
        type = _returnType(parent);
      case ReturnStatement():
        AstNode? body = parent.parent;
        while (body != null && body is! FunctionBody) {
          body = body.parent;
        }
        type = body is FunctionBody ? _returnType(body) : null;
      default:
        type = null;
    }
    if (type == null) return null;
    final match = RegExp(
      r'^(?:\w+\.)?ValueKey(?:<(.+)>)?\??$',
      dotAll: true,
    ).firstMatch(type.trim());
    // A `ValueKey` without a type argument is a `ValueKey<dynamic>`.
    return match == null ? null : match.group(1) ?? 'dynamic';
  }

  /// The declared return type of the function [body] belongs to; null for
  /// a closure, or a body that is `async` or a generator.
  static String? _returnType(FunctionBody body) {
    if (body.isAsynchronous || body.isGenerator) return null;
    final owner = body.parent;
    return switch (owner) {
      MethodDeclaration() => owner.returnType?.toSource(),
      FunctionExpression() => switch (owner.parent) {
        final FunctionDeclaration f => f.returnType?.toSource(),
        _ => null,
      },
      _ => null,
    };
  }

  /// The strings [e] can be, or null when it is not a string.
  _Strings _strings(Expression e) {
    if (--_steps < 0) return _anyString;
    // In a file with syntax errors, what the parser made up to recover is
    // not what the code says.
    if ((program.fileOf(e)?.broken ?? false) && _hasSynthetic(e)) {
      return _anyString;
    }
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
        return program.maybeString(type, e) ? _anyString : null;
      case MethodInvocation()
          when _capitalized.hasMatch(e.methodName.name) &&
              !program.maybeString(e.methodName.name, e):
        // `ValueKey(Item(...))` without `const` or `new` is a call to the
        // parser.
        return null;
      case SimpleIdentifier():
        return _named(e.name, e);
      case PrefixedIdentifier():
        final prefix = e.prefix.name;
        final name = e.identifier.name;
        final from = program.fileOf(e);
        if (from == null) return _anyString;
        // `item.id` where `item` is a parameter or a variable: a field of
        // its type, even if an import has the prefix `item`.
        if (_lookupLocal(prefix, e) case final local?) {
          return _fieldOfType(local.type, name, from);
        }
        // `consts.submit`: a top-level constant imported with a prefix.
        if (program.isPrefix(prefix, from)) {
          return _declared(program.lookup(name, from, prefix: prefix));
        }
        // `widget.testId` in a `State<MyButton>`.
        if (prefix == 'widget') return _widgetField(name, e, from);
        // `Ids.submit`: a static constant of the app's class `Ids`;
        // `item.id` of a top-level `item`: not known.
        return _capitalized.hasMatch(prefix)
            ? _declared(program.lookup('$prefix.$name', from))
            : _anyString;
      case PropertyAccess():
        final target = e.target;
        final from = program.fileOf(e);
        if (from == null) return _anyString;
        // `this.testId`: a field of the class.
        if (target is ThisExpression) {
          final c = _enclosingClass(e);
          return c == null ? _anyString : _field(c, e.propertyName.name);
        }
        // `consts.Ids.submit`, with an import prefix.
        if (target is PrefixedIdentifier &&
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
    // `_` is a wildcard in newer Dart and a variable in older Dart.
    if (name == '_') return _anyString;
    if (_lookupLocal(name, use) case final local?) return local.value();
    // A declaration this lookup does not follow may hide the library's:
    // its value is not known.
    if (_declaresLocally(name, use)) return _anyString;
    final from = program.fileOf(use);
    return from == null ? _anyString : _declared(program.lookup(name, from));
  }

  /// The innermost declaration of [name] around [use], if any.
  _Local? _lookupLocal(String name, AstNode use) {
    for (AstNode? node = use.parent; node != null; node = node.parent) {
      final local = _local(name, node, use);
      if (local != null) return local;
    }
    return null;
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
  /// variable, a member of the class), hiding an import prefix or a class
  /// of that name.
  bool _isLocal(String name, AstNode use) => _lookupLocal(name, use) != null;

  /// The strings [decls] can hold: any string when they are not known or
  /// can change. Two declarations (in two imported files) give the values
  /// of both.
  _Strings _declared(List<_Decl>? decls) {
    if (decls == null) return _anyString;
    final values = <_Strings>[];
    for (final d in decls) {
      if (d.notString) {
        values.add(null);
        continue;
      }
      final value = d.value;
      if (value == null ||
          d.mutable != null &&
              !program.keepsValue(d.mutable!.$1, d.mutable!.$2) ||
          !_following.add(value)) {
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

  /// A declaration of [name] directly in [scope], if any, as [use] sees
  /// it.
  _Local? _local(String name, AstNode scope, AstNode use) {
    FormalParameterList? params;
    switch (scope) {
      case FunctionExpression():
        params = scope.parameters;
      case MethodDeclaration():
        params = scope.parameters;
      case ConstructorDeclaration():
        params = scope.parameters;
      case Block():
        return _statements(name, scope.statements, scope);
      // A case of a `switch` statement is a scope of its own.
      case SwitchMember():
        final found = _statements(name, scope.statements, scope);
        if (found != null || scope is! SwitchPatternCase) return found;
        return _switchCase(name, scope, use);
      case ForStatement():
        final found = _loop(name, scope.forLoopParts, scope, use);
        if (found != null) return found;
      // `for` in a collection: `[for (final item in items) ...]`.
      case ForElement():
        final found = _loop(name, scope.forLoopParts, scope, use);
        if (found != null) return found;
      // `case final int id:` is seen in its guard and its body.
      case SwitchExpressionCase():
        return _pattern(name, [scope.guardedPattern.pattern]);
      case IfStatement(:final caseClause?)
          when _within(use, scope.thenStatement) ||
              _within(use, caseClause.guardedPattern.whenClause):
        return _pattern(name, [caseClause.guardedPattern.pattern]);
      case IfElement(:final caseClause?)
          when _within(use, scope.thenElement) ||
              _within(use, caseClause.guardedPattern.whenClause):
        return _pattern(name, [caseClause.guardedPattern.pattern]);
      case CatchClause() when _within(use, scope.body):
        if (scope.exceptionParameter?.name.lexeme == name) {
          // `on FormatException catch (e)`; without `on`, anything can be
          // thrown, a string too.
          final type = scope.exceptionType?.toSource();
          return (value: () => _typed(type, scope), type: type);
        }
        if (scope.stackTraceParameter?.name.lexeme == name) {
          return (value: () => null, type: 'StackTrace');
        }
      case ClassDeclaration():
        return _classMember(name, scope);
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
      if (type != null && !type.endsWith('.')) {
        return (value: () => _typed(type, param), type: type);
      }
      // `itemBuilder: (context, index)`: Flutter's builders pass the index
      // as an int, and `List.generate` its first parameter.
      if (_isIndex(scope, i)) return (value: () => null, type: 'int');
      return (value: () => _anyString, type: null);
    }
    return null;
  }

  /// A local variable [name] that [statements] of [scope] declare.
  _Local? _statements(String name, List<Statement> statements, AstNode scope) {
    for (final statement in statements) {
      if (statement is VariableDeclarationStatement) {
        final found = _variable(name, statement.variables, scope);
        if (found != null) return found;
      } else if (statement is PatternVariableDeclarationStatement) {
        final found = _pattern(name, [statement.declaration.pattern]);
        if (found != null) return found;
      }
    }
    return null;
  }

  /// A member [name] of the class [node] declares: a static field, an
  /// instance field (see [_field]), or a getter or method, whose value is
  /// not known. Members it inherits are not in scope: a top-level name
  /// wins over them.
  _Local? _classMember(String name, ClassDeclaration node) {
    for (final field in _classMembers(node).whereType<FieldDeclaration>()) {
      final list = field.fields;
      for (final v in list.variables) {
        if (v.name.lexeme != name) continue;
        final type = list.type?.toSource();
        if (type != null && !program.maybeString(type, list)) {
          return (value: () => null, type: type);
        }
        if (!field.isStatic) {
          final c = program.classOfNode(node);
          return (
            value: () => c == null ? _anyString : _field(c, name),
            type: type,
          );
        }
        final init = v.initializer;
        final fixed = list.isConst || list.isFinal;
        // A private static `var` keeps its value unless its library
        // assigns it.
        final kept =
            !fixed &&
            name.startsWith('_') &&
            program.keepsValue(program.fileOf(node)?.path ?? '', name);
        return (
          value: () =>
              init == null || !fixed && !kept ? _anyString : _follow(init),
          type: type,
        );
      }
    }
    final c = program.classOfNode(node);
    if (c != null && c.members.contains(name)) {
      return (value: () => _anyString, type: null);
    }
    return null;
  }

  /// The strings instance field [name] of [c] can hold: its value, or the
  /// arguments every call of a constructor gives it. Any string when it is
  /// not a final field of [c], or [c] is not [_Program.followable].
  _Strings _field(_Class c, String name) {
    final field = c.fields[name];
    if (field == null) return _anyString;
    final (list, v) = field;
    final type = list.type?.toSource();
    // A subclass can only narrow the type.
    if (type != null && !program.maybeString(type, list)) return null;
    if (!list.isFinal || list.isLate || !program.followable(c)) {
      return _anyString;
    }
    if (!_following.add(v)) return _anyString;
    try {
      final init = v.initializer;
      return init != null ? _strings(init) : _constructed(c, name);
    } finally {
      _following.remove(v);
    }
  }

  /// What the constructors of [c] give field [name]: an initializer
  /// (`: id = 'x'`), or for a parameter `this.id`, the argument at every
  /// call, its default value when a call leaves it out. Any string when a
  /// constructor sets it some other way, a constructor redirects, or no
  /// call is found.
  _Strings _constructed(_Class c, String name) {
    final values = <_Strings>[];
    var calls = 0;
    for (final k in c.constructors) {
      if (k.factoryKeyword != null) {
        // `factory C() = D;`; another factory makes the object with a
        // call of its own.
        if (k.redirectedConstructor != null) return _anyString;
        continue;
      }
      if (k.initializers.any((i) => i is RedirectingConstructorInvocation)) {
        return _anyString;
      }
      final initializer = [
        for (final i in k.initializers)
          if (i is ConstructorFieldInitializer && i.fieldName.name == name) i,
      ];
      if (initializer.isNotEmpty) {
        values.add(_strings(initializer.first.expression));
        calls += program.callsOf(c, k.name?.lexeme ?? 'new').length;
        continue;
      }
      FormalParameter? param;
      var position = 0;
      for (final candidate in k.parameters.parameters) {
        if (candidate.name?.lexeme == name && _isFieldFormal(candidate)) {
          param = candidate;
          break;
        }
        if (!candidate.isNamed) position++;
      }
      if (param == null) return _anyString;
      final byDefault = _defaultValue(param);
      for (final args in program.callsOf(c, k.name?.lexeme ?? 'new')) {
        calls++;
        // A private named parameter (`this._id`) is passed as `id:`.
        final arg = param.isNamed
            ? _namedArgumentOf(args, name.replaceFirst(RegExp('^_'), ''))
            : _positionalArgumentOf(args, position);
        if (arg != null) {
          values.add(_strings(arg));
        } else if (byDefault != null) {
          values.add(_strings(byDefault));
        }
        // Left out without a default value: null.
      }
    }
    if (calls == 0) return _anyString;
    return _unionOf(values);
  }

  /// `widget.name` in a `State<W>`: field [name] of `W`.
  _Strings _widgetField(String name, AstNode use, _File from) {
    final state = _enclosingClass(use);
    final type = state?.superclass;
    if (state == null ||
        type == null ||
        state.members.contains('widget') ||
        program.lookup('widget', from) != null) {
      return _anyString;
    }
    final match = RegExp(
      r'^(?:\w+\.)?State<(.+)>$',
      dotAll: true,
    ).firstMatch(type);
    if (match == null) return _anyString;
    return _fieldOfType(match.group(1), name, state.file);
  }

  /// Field [name] of a value of [type], as written in [from].
  _Strings _fieldOfType(String? type, String name, _File from) {
    if (type == null) return _anyString;
    final t = type
        .replaceAll('?', '')
        .replaceFirst(RegExp(r'<.*$', dotAll: true), '');
    final parts = t.split('.');
    final c = parts.length > 2
        ? null
        : program.lookupClass(
            parts.last,
            from,
            prefix: parts.length == 2 ? parts.first : null,
          );
    return c == null ? _anyString : _field(c, name);
  }

  /// The class of the files read that [node] is in.
  _Class? _enclosingClass(AstNode node) {
    for (AstNode? n = node.parent; n != null; n = n.parent) {
      if (n is ClassDeclaration) return program.classOfNode(n);
    }
    return null;
  }

  /// The strings [e] can be, followed once.
  _Strings _follow(Expression e) {
    if (!_following.add(e)) return _anyString;
    try {
      return _strings(e);
    } finally {
      _following.remove(e);
    }
  }

  /// What a pattern variable [name] in [patterns] can be: any string, or
  /// not a string for a type that is not one (`case final int id:`).
  _Local? _pattern(String name, List<DartPattern> patterns) {
    final found = [
      for (final pattern in patterns) ..._patternVariables(pattern, name),
    ];
    if (found.isEmpty) return null;
    final types = [for (final v in found) v.type?.toSource()];
    return (
      value: () =>
          _union([for (final v in found) _typed(v.type?.toSource(), v)]),
      type: types.length == 1 ? types.single : null,
    );
  }

  /// A variable of a `case` in a `switch` statement, which cases that share
  /// its body must all declare.
  _Local? _switchCase(String name, SwitchPatternCase scope, AstNode use) {
    final guard = scope.guardedPattern.whenClause;
    if (_within(use, guard)) {
      return _pattern(name, [scope.guardedPattern.pattern]);
    }
    final statement = scope.parent;
    if (statement is! SwitchStatement) return null;
    final members = statement.members.toList();
    final group = <SwitchMember>[scope];
    for (var i = members.indexOf(scope) - 1; i >= 0; i--) {
      if (members[i].statements.isNotEmpty) break;
      group.add(members[i]);
    }
    final declaring = [
      for (final m in group)
        if (m is SwitchPatternCase &&
            _patternVariables(m.guardedPattern.pattern, name).isNotEmpty)
          m.guardedPattern.pattern,
    ];
    if (declaring.isEmpty) return null;
    if (declaring.length < group.length) {
      return (value: () => _anyString, type: null);
    }
    return _pattern(name, declaring);
  }

  /// What the loop variables of [parts] declare [name] as, if they do.
  _Local? _loop(String name, ForLoopParts parts, AstNode scope, AstNode use) {
    switch (parts) {
      // `for (final id in ...)`: not seen in what it loops over.
      case ForEachPartsWithDeclaration()
          when parts.loopVariable.name.lexeme == name &&
              !_within(use, parts.iterable):
        final type = parts.loopVariable.type?.toSource();
        return (value: () => _typed(type, parts), type: type);
      case ForPartsWithDeclarations():
        return _variable(name, parts.variables, scope);
      // `for (final (a, b) in pairs)`: not seen in `pairs`.
      case ForEachPartsWithPattern() when !_within(use, parts.iterable):
        return _pattern(name, [parts.pattern]);
      case ForPartsWithPattern():
        return _pattern(name, [parts.variables.pattern]);
      default:
        return null;
    }
  }

  /// What [list], declared in [scope], declares [name] as, if it does.
  _Local? _variable(String name, VariableDeclarationList list, AstNode scope) {
    for (final v in list.variables) {
      if (v.name.lexeme != name) continue;
      final type = list.type?.toSource() ?? _createdType(v.initializer);
      if (list.type case final declared?
          when !program.maybeString(declared.toSource(), list)) {
        return (value: () => null, type: type);
      }
      final init = v.initializer;
      // A variable with no value here, or one that is assigned again:
      // not known.
      if (init == null ||
          !list.isConst &&
              !list.isFinal &&
              (_assignedIn(scope).contains(name) ||
                  (program.fileOf(scope)?.broken ?? true))) {
        return (value: () => _anyString, type: type);
      }
      return (value: () => _follow(init), type: type);
    }
    return null;
  }

  /// The names assigned in [scope].
  Set<String> _assignedIn(AstNode scope) =>
      _assignedNamesIn[scope] ??= _assignedNames(scope);

  /// The class [e] makes, when it is a constructor call (`Item(...)`).
  static String? _createdType(Expression? e) => switch (e) {
    InstanceCreationExpression() => e.constructorName.type.toSource(),
    MethodInvocation(target: null)
        when _capitalized.hasMatch(e.methodName.name) =>
      e.methodName.name,
    _ => null,
  };

  _Strings _typed(String? type, AstNode at) =>
      type == null || program.maybeString(type, at) ? _anyString : null;

  /// A union that notes when a branch that is not a string was left out,
  /// for `+`.
  _Strings _unionOf(List<_Strings> parts) {
    if (parts.contains(null) && parts.any((p) => p != null)) _dropped = true;
    return _union(parts);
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

/// The names assigned in [node]: `a = ...`, `a += ...`, `a++`, `x.a = ...`
/// and `(a, b) = ...` all assign `a`.
Set<String> _assignedNames(AstNode node) {
  final finder = _Assignments();
  node.accept(finder);
  return finder.names;
}

/// Finds the names assigned in a node.
class _Assignments extends RecursiveAstVisitor<void> {
  final names = <String>{};

  void _target(Expression e) {
    switch (e) {
      case SimpleIdentifier():
        names.add(e.name);
      case PrefixedIdentifier():
        names.add(e.identifier.name);
      case PropertyAccess():
        names.add(e.propertyName.name);
      default:
        // `list[i] = ...` assigns no variable.
        break;
    }
  }

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    _target(node.leftHandSide);
    super.visitAssignmentExpression(node);
  }

  @override
  void visitPrefixExpression(PrefixExpression node) {
    if (const {'++', '--'}.contains(node.operator.lexeme)) {
      _target(node.operand);
    }
    super.visitPrefixExpression(node);
  }

  @override
  void visitPostfixExpression(PostfixExpression node) {
    if (const {'++', '--'}.contains(node.operator.lexeme)) {
      _target(node.operand);
    }
    super.visitPostfixExpression(node);
  }

  // `for (id in ids)` and `await for (id in ...)` assign `id`.
  @override
  void visitForEachPartsWithIdentifier(ForEachPartsWithIdentifier node) {
    names.add(node.identifier.name);
    super.visitForEachPartsWithIdentifier(node);
  }

  @override
  void visitAssignedVariablePattern(AssignedVariablePattern node) {
    names.add(node.name.lexeme);
    super.visitAssignedVariablePattern(node);
  }
}

/// Collects the names of type parameters.
class _TypeParameters extends RecursiveAstVisitor<void> {
  _TypeParameters(this.names);

  final Set<String> names;

  @override
  void visitTypeParameter(TypeParameter node) {
    names.add(node.name.lexeme);
    super.visitTypeParameter(node);
  }
}

/// The token before [token], past the ones that error recovery inserted
/// where an older analyzer version could not parse a dot shorthand.
Token? _before(Token token) {
  var previous = token.previous;
  while (previous != null && previous.isSynthetic && !previous.isEof) {
    previous = previous.previous;
  }
  return previous;
}

/// Whether the `.` token [dot] starts a dot shorthand (`.new(...)`,
/// `.center`), read from the tokens: older analyzer versions cannot parse
/// it. Taken broadly: what follows an operator, a bracket or a keyword
/// that starts an expression.
bool _isShorthand(Token dot) {
  // `flag ?.new(...)`, written without a space, reads as `?.`; `new` is
  // never a member.
  if (dot.lexeme == '?.') return dot.next?.lexeme == 'new';
  if (dot.lexeme != '.') return false;
  final next = dot.next;
  if (next == null || !(next.isIdentifier || next.lexeme == 'new')) {
    return false;
  }
  final previous = _before(dot);
  if (previous == null) return false;
  // `?` here is the one of `? :`: `a?.b` is a single token.
  const ends = {')', ']', '}', '>', '!', 'this', 'super'};
  if (ends.contains(previous.lexeme)) return false;
  const starts = {
    'return',
    'const',
    'case',
    'in',
    'when',
    'yield',
    'await',
    'else',
    'final',
    'var',
    'throw',
  };
  if (previous.isIdentifier || previous.type.isKeyword) {
    return starts.contains(previous.lexeme);
  }
  return !previous.isEof &&
      previous.type != TokenType.STRING &&
      previous.type != TokenType.INT &&
      previous.type != TokenType.DOUBLE &&
      previous.type != TokenType.STRING_INTERPOLATION_IDENTIFIER;
}

/// `key: .new('home_title')` and other dot shorthands given as `key:`,
/// found in the tokens: older analyzer versions cannot parse them. A
/// string written in full is that value; anything else may be any text.
List<KeyUse> _shorthandKeys(_File file) {
  final found = <KeyUse>[];
  for (Token? t = file.unit.beginToken; t != null && !t.isEof; t = t.next) {
    final colon = _before(t);
    if (!_isShorthand(t) ||
        colon?.lexeme != ':' ||
        _before(colon!)?.lexeme != 'key') {
      continue;
    }
    final name = t.next!;
    var end = name;
    List<String?> value = [null];
    final open = name.next;
    if (open?.lexeme == '(') {
      // To the closing parenthesis.
      var depth = 0;
      for (Token? u = open; u != null && !u.isEof; u = u.next) {
        if (u.lexeme == '(') depth++;
        if (u.lexeme == ')' && --depth == 0) {
          end = u;
          break;
        }
      }
      final literal = open!.next;
      final match = RegExp(
        r"""^(?:'([^'\\$]*)'|"([^"\\$]*)")$""",
      ).firstMatch(literal?.lexeme ?? '');
      if (name.lexeme == 'new' && match != null && literal!.next == end) {
        value = [match.group(1) ?? match.group(2)];
      }
    }
    final source = file.source.getText(t.offset, end.end);
    found.add(
      KeyUse(
        KeySite(
          file.path,
          file.source.getLine(t.offset) + 1,
          source.replaceAll(RegExp(r'\s+'), ' '),
        ),
        [value],
      ),
    );
  }
  return found;
}

/// The variables named [name] that [pattern] declares.
List<DeclaredVariablePattern> _patternVariables(
  DartPattern pattern,
  String name,
) {
  final found = <DeclaredVariablePattern>[];
  void visit(AstNode node) {
    if (node is DeclaredVariablePattern && node.name.lexeme == name) {
      found.add(node);
    }
    for (final child in node.childEntities) {
      if (child is AstNode) visit(child);
    }
  }

  visit(pattern);
  return found;
}

/// Whether the parser inserted a token in [node] to recover from an error.
bool _hasSynthetic(AstNode node) {
  for (Token? t = node.beginToken; t != null; t = t.next) {
    if (t.isSynthetic || t.lexeme.isEmpty && !t.isEof) return true;
    if (t == node.endToken || t.isEof) break;
  }
  return false;
}

/// Whether [use] is inside [node].
bool _within(AstNode use, AstNode? node) =>
    node != null && node.offset <= use.offset && use.end <= node.end;

/// Whether [param] is `this.name`.
bool _isFieldFormal(FormalParameter param) =>
    param is FieldFormalParameter ||
    param.childEntities.any((c) => c is FieldFormalParameter);

/// The default value of [param], found without naming the nodes that hold
/// it, which differ between analyzer versions.
Expression? _defaultValue(FormalParameter param) {
  final end = param.name?.end ?? param.end;
  Expression? search(AstNode node) {
    for (final child in node.childEntities) {
      if (child is Expression && child.offset >= end) return child;
      if (child is AstNode &&
          child is! Expression &&
          child is! TypeAnnotation &&
          child is! FormalParameterList &&
          child is! Annotation) {
        final found = search(child);
        if (found != null) return found;
      }
    }
    return null;
  }

  return search(param);
}

/// The argument named [name] in [args].
Expression? _namedArgumentOf(ArgumentList args, String name) {
  for (final AstNode arg in args.arguments) {
    final match = _namedArgument.firstMatch(arg.toSource());
    if (match == null || match.group(1) != name) continue;
    return arg.childEntities.whereType<Expression>().lastOrNull;
  }
  return null;
}

/// The positional argument at [index] in [args].
Expression? _positionalArgumentOf(ArgumentList args, int index) {
  final positional = [
    for (final AstNode arg in args.arguments)
      if (arg is Expression && !_namedArgument.hasMatch(arg.toSource())) arg,
  ];
  return index < positional.length ? positional[index] : null;
}

/// The members a class declares, found without naming the nodes between,
/// which differ between analyzer versions.
Iterable<ClassMember> _classMembers(AstNode node) sync* {
  for (final child in node.childEntities) {
    if (child is ClassMember) {
      yield child;
    } else if (child is AstNode && child is! FunctionBody) {
      yield* _classMembers(child);
    }
  }
}

/// A type's import prefix (if any) and name, without type arguments and
/// `?`: `ui.Item<int>?` is `(ui, Item)`.
(String?, String) _splitType(String type) {
  final parts = type
      .replaceFirst(RegExp(r'<.*$', dotAll: true), '')
      .replaceAll('?', '')
      .trim()
      .split('.');
  return (parts.length > 1 ? parts[parts.length - 2] : null, parts.last);
}

/// A type's name without its import prefix, type arguments and `?`:
/// `ui.Item<int>?` is `Item`.
String _baseName(String type) => type
    .replaceFirst(RegExp(r'<.*$', dotAll: true), '')
    .replaceAll('?', '')
    .trim()
    .split('.')
    .last;

/// A class name, by Dart's naming convention.
final _capitalized = RegExp(r'^_?[A-Z]');

/// A type parameter's name, by convention one capital letter, maybe with a
/// digit or one more letter (`T`, `K2`).
final _typeParameter = RegExp(r'^[A-Z]\w?$');

/// The start of a named argument's source: `value: ...`.
final _namedArgument = RegExp(r'^([A-Za-z_$][\w$]*)\s*:');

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
  'StackTrace',
  'Exception',
  'Error',
  'Widget',
  'Color',
  'Key',
  'BuildContext',
  'Locale',
  'Offset',
  'Size',
  'IconData',
  'ThemeMode',
  'Brightness',
  'TargetPlatform',
  'Axis',
};

/// Names of variables and members declared inside a declaration that the
/// lookup may not reach: parameters, local, loop and pattern variables,
/// fields, getters and methods. Catch variables, and pattern variables
/// where the lookup knows where they are seen, are left out.
class _LocalNames extends GeneralizingAstVisitor<void> {
  _LocalNames(this.name);

  final String name;
  var found = false;

  @override
  void visitNode(AstNode node) {
    if (found) return;
    final declared = switch (node) {
      DeclaredIdentifier() => node.name,
      DeclaredVariablePattern() when !_seenByLookup(node) => node.name,
      VariableDeclaration() => node.name,
      FormalParameter() => node.name,
      MethodDeclaration() => node.name,
      _ => null,
    };
    if (declared?.lexeme == name) {
      found = true;
      return;
    }
    super.visitNode(node);
  }
}

/// Whether the lookup finds pattern variable [node] where it is seen: in a
/// `case` of a `switch` or `if`, a pattern declaration in a block or a
/// `switch` case, or a `for` loop.
bool _seenByLookup(DeclaredVariablePattern node) {
  for (AstNode? n = node.parent; n != null; n = n.parent) {
    switch (n) {
      case GuardedPattern():
        final owner = n.parent;
        return owner is SwitchExpressionCase ||
            owner is SwitchPatternCase ||
            owner is CaseClause &&
                (owner.parent is IfStatement || owner.parent is IfElement);
      case PatternVariableDeclaration():
        final owner = n.parent;
        return owner is ForPartsWithPattern ||
            owner is PatternVariableDeclarationStatement &&
                (owner.parent is Block || owner.parent is SwitchMember);
      case ForEachPartsWithPattern():
        return true;
      // Out of the pattern: somewhere the lookup does not know.
      case Expression() ||
          Statement() ||
          FunctionBody() ||
          ClassMember() ||
          CompilationUnitMember():
        return false;
      // A field of a record, map or object pattern.
      default:
        continue;
    }
  }
  return false;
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
