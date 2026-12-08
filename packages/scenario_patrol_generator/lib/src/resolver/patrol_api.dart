import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:path/path.dart' as p;

import 'dart_discovery.dart' show parameterTypeOf;

/// What a native-method parameter accepts from YAML.
enum NativeParamKind {
  string,
  integer,
  decimal,
  boolean,
  duration,

  /// A selector for both platforms (`CompoundSelector`, `MobileSelector`, ...).
  mobileSelector,
  androidSelector,
  iosSelector,

  /// A `WebSelector`, for `$.platform.web`.
  webSelector,

  /// A list of strings (`List<String>`).
  stringList;

  /// Whether YAML writes the value as a map.
  bool get isSelector =>
      this == mobileSelector ||
      this == androidSelector ||
      this == iosSelector ||
      this == webSelector;
}

/// A parameter of a `$.platform` method.
class NativeParam {
  NativeParam(
    this.name,
    this.kind, {
    required this.positional,
    required this.required,
  });
  final String name;
  final NativeParamKind kind;
  final bool positional;
  final bool required;
}

/// A `$.platform` method that a YAML step can call.
class NativeMethod {
  NativeMethod(this.name, this.params, this.description);
  final String name;
  final List<NativeParam> params;
  final String? description;

  List<NativeParam> get positional => [
    for (final p in params)
      if (p.positional) p,
  ];
}

/// The native API of the patrol package resolved by the project, read from
/// its source so new Patrol methods are available without a generator
/// release (ADR 0002).
class PatrolApi {
  PatrolApi({
    required this.version,
    required this.mobile,
    required this.android,
    required this.ios,
    required this.androidSelectorFields,
    required this.iosSelectorFields,
    this.web = const {},
    this.macos = const {},
    this.webSelectorFields = const {},
  });

  /// The resolved patrol version, or null if its pubspec has none.
  final String? version;

  /// Methods of `$.platform.mobile`, which work on Android and iOS.
  final Map<String, NativeMethod> mobile;

  /// Methods of `$.platform.android` / `$.platform.ios`.
  final Map<String, NativeMethod> android;
  final Map<String, NativeMethod> ios;

  /// Methods of `$.platform.web` / `$.platform.macos`. Empty when the
  /// resolved patrol has no such automator (`$.platform.macos` came in
  /// patrol 4.11).
  final Map<String, NativeMethod> web;
  final Map<String, NativeMethod> macos;

  /// Fields of `AndroidSelector` / `IOSSelector` that YAML can set, with
  /// their kind (string, integer or boolean).
  final Map<String, NativeParamKind> androidSelectorFields;
  final Map<String, NativeParamKind> iosSelectorFields;

  /// Fields of `WebSelector` that YAML can set.
  final Map<String, NativeParamKind> webSelectorFields;

  /// Every method name a `platform:` step may use.
  Set<String> get allMethods => {
    ...mobile.keys,
    ...android.keys,
    ...ios.keys,
    ...web.keys,
    ...macos.keys,
  };

  /// Methods that are plumbing for Patrol itself, not test actions.
  static const _internal = {
    'configure',
    'initialize',
    'markPatrolAppServiceReady',
    // Needs an app id of type Object, which YAML cannot write.
    'openPlatformApp',
  };

  /// `$.platform.web` methods that take a page ID. Only methods that return
  /// a value (`openNewPage`, `waitForPopup`, ...) give one, and YAML cannot
  /// keep a returned value, so a scenario could only pass a made-up ID.
  static const _webNeedsPageId = {'closePage', 'switchToPage'};

  /// Reads the patrol package from its `lib/` directory.
  static PatrolApi read(String libDir, {String? version}) {
    final classes = <String, List<_ClassInfo>>{};
    final platformDir = Directory(p.join(libDir, 'src', 'platform'));
    final files = platformDir.existsSync()
        ? (platformDir
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => f.path.endsWith('.dart'))
              .toList()
            ..sort((a, b) => a.path.compareTo(b.path)))
        : const <File>[];
    for (final file in files) {
      final source = file.readAsStringSync();
      final unit = parseString(content: source, throwIfDiagnostics: false).unit;
      final collector = _Collector(source);
      unit.accept(collector);
      for (final info in collector.classes) {
        (classes[info.name] ??= []).add(info);
      }
    }

    // `$.platform.mobile` is the concrete MobileAutomator; the abstract
    // MobileAutomator is the interface the Android and iOS automators share.
    final mobileClasses = classes['MobileAutomator'] ?? const [];
    final facade = mobileClasses.where((c) => !c.isAbstract);
    final shared = mobileClasses.where((c) => c.isAbstract);
    Map<String, NativeMethod> methodsOf(Iterable<_ClassInfo> infos) => {
      for (final info in infos)
        for (final m in info.methods)
          if (!_internal.contains(m.name)) m.name: m,
    };
    // The interface, not the native and empty implementations.
    Map<String, NativeMethod> interfaceOf(String name) =>
        methodsOf((classes[name] ?? const []).where((c) => c.isAbstract));
    Map<String, NativeMethod> platformMethods(String name) => {
      ...methodsOf(shared),
      ...methodsOf((classes[name] ?? const []).where((c) => c.isAbstract)),
    };

    Map<String, NativeParamKind> fieldsOf(String name) {
      final fields = <String, NativeParamKind>{};
      for (final info in classes[name] ?? const <_ClassInfo>[]) {
        fields.addAll(info.fields);
      }
      return fields;
    }

    return PatrolApi(
      version: version,
      mobile: methodsOf(facade),
      android: platformMethods('AndroidAutomator'),
      ios: platformMethods('IOSAutomator'),
      androidSelectorFields: fieldsOf('AndroidSelector'),
      iosSelectorFields: fieldsOf('IOSSelector'),
      web: interfaceOf('WebAutomator')
        ..removeWhere((name, _) => _webNeedsPageId.contains(name)),
      macos: interfaceOf('MacOSAutomator'),
      webSelectorFields: fieldsOf('WebSelector'),
    );
  }
}

/// Finds the patrol package resolved for the project at [root], reading
/// `.dart_tool/package_config.json` in [root] or the nearest directory above
/// it (a pub workspace keeps it at the workspace root).
///
/// Returns null when the project has not run `pub get` or has no patrol.
PatrolApi? locatePatrolApi(String root) {
  var dir = p.absolute(root);
  while (true) {
    final config = File(p.join(dir, '.dart_tool', 'package_config.json'));
    if (config.existsSync()) {
      final lib = _patrolLib(config);
      if (lib == null) return null;
      return PatrolApi.read(lib, version: _version(p.dirname(lib)));
    }
    final parent = p.dirname(dir);
    if (parent == dir) return null;
    dir = parent;
  }
}

String? _patrolLib(File config) {
  try {
    final json = jsonDecode(config.readAsStringSync());
    final packages = (json as Map<String, dynamic>)['packages'] as List;
    for (final entry in packages.cast<Map<String, dynamic>>()) {
      if (entry['name'] != 'patrol') continue;
      final base = Uri.directory(p.dirname(config.path));
      final root = base.resolve(entry['rootUri'] as String);
      final rootDir = root.toFilePath();
      final packageUri = (entry['packageUri'] as String?) ?? 'lib/';
      final lib = p.normalize(p.join(rootDir, packageUri));
      return Directory(lib).existsSync() ? lib : null;
    }
  } on FormatException {
    return null;
  } on TypeError {
    return null;
  }
  return null;
}

String? _version(String packageRoot) {
  final pubspec = File(p.join(packageRoot, 'pubspec.yaml'));
  if (!pubspec.existsSync()) return null;
  final m = RegExp(
    r'^version:\s*(\S+)',
    multiLine: true,
  ).firstMatch(pubspec.readAsStringSync());
  return m?.group(1);
}

class _ClassInfo {
  _ClassInfo(this.name, {required this.isAbstract});
  final String name;
  final bool isAbstract;
  final methods = <NativeMethod>[];
  final fields = <String, NativeParamKind>{};
}

/// Collects classes, their public `Future<void>` methods and their fields.
///
/// Class names and modifiers are read from the declaration's source, and
/// members are visited one by one, so this works with every analyzer
/// version's AST.
class _Collector extends RecursiveAstVisitor<void> {
  _Collector(this.source);
  final String source;
  final classes = <_ClassInfo>[];
  _ClassInfo? _current;

  static final _header = RegExp(
    r'^((?:\w+\s+)*?)(?:class|mixin class)\s+(\w+)',
  );

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    // Skips the doc comment and annotations.
    final start = node.firstTokenAfterCommentAndMetadata.offset;
    final brace = source.indexOf('{', start);
    final header = source.substring(start, brace < 0 ? node.end : brace).trim();
    final m = _header.firstMatch(header);
    if (m == null) {
      super.visitClassDeclaration(node);
      return;
    }
    final modifiers = m.group(1)!.split(RegExp(r'\s+'));
    final info = _ClassInfo(
      m.group(2)!,
      isAbstract: modifiers.contains('abstract'),
    );
    classes.add(info);
    final outer = _current;
    _current = info;
    super.visitClassDeclaration(node);
    _current = outer;
  }

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    final info = _current;
    if (info == null) return;
    final name = node.name.lexeme;
    if (name.startsWith('_') || node.isStatic || node.isGetter) return;
    if (node.isSetter || node.isOperator) return;
    // Deprecated APIs are on their way out, and experimental ones (foldable
    // simulators, ...) may change; neither belongs in a scenario.
    if (_unstable(node.metadata)) return;
    final returns = node.returnType?.toSource().replaceAll(' ', '');
    if (returns != 'Future<void>') return;
    final params = <NativeParam>[];
    for (final param
        in node.parameters?.parameters ?? const <FormalParameter>[]) {
      final paramName = param.name?.lexeme;
      final type = parameterTypeOf(param)?.replaceAll('?', '');
      final kind = type == null ? null : _kinds[type];
      final required = param.isRequiredPositional || param.isRequiredNamed;
      if (paramName == null || kind == null) {
        // A value YAML cannot write: fine if it can be left out.
        if (required) return;
        continue;
      }
      params.add(
        NativeParam(
          paramName,
          kind,
          positional: param.isPositional,
          required: required,
        ),
      );
    }
    info.methods.add(
      NativeMethod(name, params, _doc(node.documentationComment)),
    );
  }

  @override
  void visitFieldDeclaration(FieldDeclaration node) {
    final info = _current;
    if (info == null || node.isStatic) return;
    final type = node.fields.type?.toSource().replaceAll('?', '');
    final kind = switch (type) {
      'String' => NativeParamKind.string,
      'int' => NativeParamKind.integer,
      'bool' => NativeParamKind.boolean,
      _ => null,
    };
    if (kind == null) return;
    for (final v in node.fields.variables) {
      final name = v.name.lexeme;
      if (!name.startsWith('_')) info.fields[name] = kind;
    }
  }

  static const _kinds = {
    'String': NativeParamKind.string,
    'int': NativeParamKind.integer,
    'double': NativeParamKind.decimal,
    'num': NativeParamKind.decimal,
    'bool': NativeParamKind.boolean,
    'Duration': NativeParamKind.duration,
    'CompoundSelector': NativeParamKind.mobileSelector,
    'MobileSelector': NativeParamKind.mobileSelector,
    'Selector': NativeParamKind.mobileSelector,
    'PlatformSelector': NativeParamKind.mobileSelector,
    'AndroidSelector': NativeParamKind.androidSelector,
    'IOSSelector': NativeParamKind.iosSelector,
    'WebSelector': NativeParamKind.webSelector,
    'List<String>': NativeParamKind.stringList,
  };

  static bool _unstable(NodeList<Annotation> metadata) => metadata.any(
    (a) => const {
      'Deprecated',
      'deprecated',
      'experimental',
    }.contains(a.name.name.split('.').last),
  );

  static String? _doc(Comment? comment) {
    if (comment == null) return null;
    final lines = comment.tokens
        .map((t) => t.lexeme.replaceFirst(RegExp(r'^///\s?'), '').trim())
        .toList();
    // The first paragraph is enough for completion.
    final end = lines.indexWhere((l) => l.isEmpty);
    final text = (end < 0 ? lines : lines.sublist(0, end)).join(' ').trim();
    return text.isEmpty ? null : text;
  }
}

/// Reads the patrol API once, the first time a step needs it.
class PatrolApiSource {
  PatrolApiSource(this._load);

  /// The patrol package resolved for the project at [root].
  PatrolApiSource.forProject(String root) : this(() => locatePatrolApi(root));

  final PatrolApi? Function() _load;
  var _loaded = false;
  PatrolApi? _api;
  FileSystemException? _readError;

  /// Null when the project's patrol package cannot be found or read.
  PatrolApi? get api {
    if (!_loaded) {
      _loaded = true;
      try {
        _api = _load();
      } on FileSystemException catch (e) {
        // A file of the package that cannot be read is reported where the
        // API is needed, instead of stopping the whole run.
        _readError = e;
      }
    }
    return _api;
  }

  /// Why [api] is null although the package was found: a file of it could
  /// not be read.
  FileSystemException? get readError {
    api;
    return _readError;
  }
}

/// [PatrolApiSource.readError] as the file and the reason, for messages.
extension PatrolReadErrorText on FileSystemException {
  String get pathText => path ?? '';
  String get reasonText => osError?.message ?? message;
}
