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
  for (final dir in dirs) {
    files.addAll(_dartFiles(root, dir));
  }
  final sorted = files.toList()..sort();
  final unreadable = <String, String>{};
  final parsed = <String, (CompilationUnit, SourceFile)>{};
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
    parsed[relative] = (unit, SourceFile.fromString(content));
  }

  // String constants, by name, from every file: `Key(Ids.submit)` and
  // `Key(submitId)` give their value.
  final globals = _GlobalStrings();
  for (final (unit, _) in parsed.values) {
    unit.accept(globals);
  }

  final constants = <String, List<KeySite>>{};
  final keys = <KeyUse>[];
  for (final MapEntry(key: file, value: (unit, source)) in parsed.entries) {
    unit.accept(
      _KeyFinder(file, source, globals.values, byConstant, constants, keys),
    );
  }
  return KeyScan(constants: constants, keys: keys, unreadable: unreadable);
}

/// The Dart files under [dir], relative to [root] with `/` separators.
/// Hidden directories and `build/` are skipped; a link is followed, but each
/// directory is entered once.
List<String> _dartFiles(String root, String dir) {
  final result = <String>[];
  final seen = <String>{};
  void walk(Directory directory) {
    final String real;
    try {
      real = directory.resolveSymbolicLinksSync();
    } on FileSystemException {
      return;
    }
    if (!seen.add(real)) return;
    final List<FileSystemEntity> entries;
    try {
      entries = directory.listSync()..sort((a, b) => a.path.compareTo(b.path));
    } on FileSystemException {
      return;
    }
    for (final entity in entries) {
      final name = p.basename(entity.path);
      if (name.startsWith('.')) continue;
      if (entity is Directory || entity is Link && _isDirectory(entity)) {
        if (name == 'build') continue;
        walk(Directory(entity.path));
      } else if (name.endsWith('.dart')) {
        result.add(p.relative(entity.path, from: root).replaceAll(r'\', '/'));
      }
    }
  }

  final start = Directory(p.join(root, dir));
  if (start.existsSync()) walk(start);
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

/// Names of top-level variables and static fields with a string value that
/// does not change (`const` or `final`), and the expressions they hold.
class _GlobalStrings extends RecursiveAstVisitor<void> {
  final values = <String, List<Expression>>{};

  @override
  void visitTopLevelVariableDeclaration(TopLevelVariableDeclaration node) {
    _add(node.variables);
    super.visitTopLevelVariableDeclaration(node);
  }

  @override
  void visitFieldDeclaration(FieldDeclaration node) {
    final owner = _ownerName(node);
    if (node.isStatic && owner != null) _add(node.fields, '$owner.');
    super.visitFieldDeclaration(node);
  }

  void _add(VariableDeclarationList list, [String owner = '']) {
    if (!list.isConst && !list.isFinal) return;
    for (final v in list.variables) {
      final init = v.initializer;
      if (init != null) (values['$owner${v.name.lexeme}'] ??= []).add(init);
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
    this.source,
    this.globals,
    this.byConstant,
    this.constants,
    this.keys,
  );

  final String file;
  final SourceFile source;
  final Map<String, List<Expression>> globals;

  /// Constant name → identifier.
  final Map<String, String> byConstant;
  final Map<String, List<KeySite>> constants;
  final List<KeyUse> keys;

  /// Names being followed, so that `const a = b; const b = a;` ends.
  final _following = <String>{};

  KeySite _site(AstNode node) => KeySite(
    file,
    source.getLine(node.offset) + 1,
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
    if (target == null || target is SimpleIdentifier) {
      _key(node.methodName.name, node.typeArguments, node.argumentList, node);
    }
    super.visitMethodInvocation(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final constructor = node.constructorName;
    if (constructor.name == null) {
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
  /// which hold a string.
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
    // `ValueKey<int>(1)` never matches a string.
    if (types != null &&
        types.length == 1 &&
        !_maybeString(types.single.toSource())) {
      return;
    }
    // `Key(...)` only takes a string; `ValueKey(...)` takes anything, so a
    // value that is not a string is not a key a scenario can name.
    final strings = _strings(value);
    if (strings == null) return;
    keys.add(KeyUse(_site(node), strings));
  }

  /// The strings [e] can be, or null when it is not a string.
  _Strings _strings(Expression e) {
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
        return _union([_strings(e.thenExpression), _strings(e.elseExpression)]);
      case BinaryExpression() when e.operator.lexeme == '+':
        final left = _strings(e.leftOperand);
        final right = _strings(e.rightOperand);
        // Numbers added up, or an operator of the app's own: not known.
        if (left == null && right == null) return _anyString;
        return _concat([left ?? _anyString, right ?? _anyString]);
      case BinaryExpression() when e.operator.lexeme == '??':
        return _union([_strings(e.leftOperand), _strings(e.rightOperand)]);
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
        // `ValueKey(const Item(...))`: an object, not a string.
        return null;
      case MethodInvocation() when _capitalized.hasMatch(e.methodName.name):
        // `ValueKey(Item(...))` without `const` or `new` is a call to the
        // parser; a class name starts with a capital letter.
        return null;
      case SimpleIdentifier():
        return _named(e.name, e);
      case PrefixedIdentifier():
        final prefix = e.prefix.name;
        final name = e.identifier.name;
        // `consts.submit`: a top-level constant imported with a prefix.
        if (_importPrefixes(e).contains(prefix)) {
          return _global(name) ?? _anyString;
        }
        // `Ids.submit`: a static constant of the app's class `Ids`;
        // `item.id`: not known.
        return _capitalized.hasMatch(prefix)
            ? _global('$prefix.$name') ?? _anyString
            : _anyString;
      case PropertyAccess():
        // `consts.Ids.submit`, with an import prefix.
        final target = e.target;
        if (target is PrefixedIdentifier &&
            _importPrefixes(e).contains(target.prefix.name)) {
          return _global('${target.identifier.name}.${e.propertyName.name}') ??
              _anyString;
        }
        return _anyString;
      default:
        // A call, a property, ...: the syntax says nothing about its value.
        return _anyString;
    }
  }

  /// The strings a variable named [name] can hold, looked up from the use
  /// outwards: parameters and local variables, then constants anywhere.
  _Strings _named(String name, AstNode use) {
    for (AstNode? node = use.parent; node != null; node = node.parent) {
      final local = _local(name, node, use);
      if (local != null) return local.$1;
    }
    return _global(name) ?? _anyString;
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
      if (type != null && !_maybeString(type)) return (null,);
      final init = v.initializer;
      // A variable that can change, or has no value here: not known.
      if (init == null || (!list.isConst && !list.isFinal)) {
        return (_anyString,);
      }
      if (!_following.add(name)) return (_anyString,);
      try {
        return (_strings(init),);
      } finally {
        _following.remove(name);
      }
    }
    return null;
  }

  /// The import prefixes of the file [node] is in.
  Set<String> _importPrefixes(AstNode node) {
    final unit = node.root;
    if (unit is! CompilationUnit) return const {};
    return _prefixes[unit] ??= {
      for (final d in unit.directives)
        if (d is ImportDirective && d.prefix != null) d.prefix!.name,
    };
  }

  static final _prefixes = Expando<Set<String>>();

  /// The strings a top-level constant named [name] (or a static one named
  /// `Class.name`) anywhere in the app can be; null when there is none.
  _Strings _global(String name) {
    final declared = globals[name];
    if (declared == null) return null;
    if (!_following.add(name)) return _anyString;
    try {
      // Two constants of the same name: either may be the one used.
      return _union([for (final e in declared) _strings(e)]) ?? _anyString;
    } finally {
      _following.remove(name);
    }
  }

  _Strings _typed(String? type) =>
      type == null || _maybeString(type) ? _anyString : null;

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
}

/// A class name, by Dart's naming convention.
final _capitalized = RegExp(r'^_?[A-Z]');

/// The start of a named argument's source: `value: ...`.
final _namedArgument = RegExp(r'^[A-Za-z_$][\w$]*\s*:');

/// The class of the generated constants (`emitTestIds`).
const _constantsClass = 'TestIds';

/// Whether a value of Dart [type] may be a string.
bool _maybeString(String type) {
  final t = type.replaceAll('?', '').trim();
  return const {
        'String',
        'Object',
        'dynamic',
        'Comparable',
        'Comparable<String>',
        'Pattern',
      }.contains(t) ||
      // A type parameter (`T`) can be anything.
      RegExp(r'^[A-Z]\w?$').hasMatch(t);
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
