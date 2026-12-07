import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:path/path.dart' as p;
import 'package:source_span/source_span.dart';

import '../cli/output.dart' show isInsideProject;
import '../config/config.dart';
import '../emitter/test_emitter.dart' show generatedMarker;
import '../validator/diagnostic.dart';
import '../validator/messages.dart';
import 'id_catalog.dart';

/// A parameter of a custom step.
class StepParameter {
  StepParameter(this.name, this.type, {required this.required});
  final String name;

  /// The Dart type without `?`, such as `String` or `List<int>`.
  final String type;
  final bool required;
}

/// A function annotated with `@ScenarioStep`.
class CustomStep {
  CustomStep({
    required this.name,
    required this.function,
    required this.file,
    required this.line,
    required this.description,
    required this.parameters,
  });

  /// The YAML name (snake_case).
  final String name;

  /// The Dart function name.
  final String function;

  /// The Dart file, relative to the project root.
  final String file;
  final int line;
  final String? description;
  final List<StepParameter> parameters;

  String get location => '$file:$line';
}

/// The function annotated with `@ScenarioLaunch`.
class LaunchFunction {
  LaunchFunction(this.function, this.file, this.line, {this.callsWrap = true});
  final String function;
  final String file;
  final int line;

  /// Whether its body calls `wrap` on something (`ctx.wrap(...)`), which
  /// applies the wrappers presets register. Read from the syntax tree, so a
  /// call made in another function is missed; `doctor` only warns.
  final bool callsWrap;
  String get location => '$file:$line';
}

/// A function annotated with `@ScenarioPreset`.
class PresetFunction {
  PresetFunction({
    required this.name,
    required this.function,
    required this.file,
    required this.line,
    required this.description,
    required this.wrapsApp,
  });

  /// The YAML name (snake_case).
  final String name;

  /// The Dart function name.
  final String function;

  /// The Dart file, relative to the project root.
  final String file;
  final int line;
  final String? description;

  /// Whether its body calls `wrapApp`, which `app.launch: main` cannot
  /// apply. Read from the syntax tree, so a call made in another function
  /// is missed; `LaunchContext.expectWrapped` still catches it at run time.
  final bool wrapsApp;

  String get location => '$file:$line';
}

/// What discovery found in the project's Dart files.
class DartDiscovery {
  DartDiscovery(
    this.steps,
    this.launch, {
    this.rejectedSteps = const {},
    this.presets = const {},
    this.rejectedPresets = const {},
  });

  final Map<String, CustomStep> steps;

  /// `@ScenarioPreset` functions by YAML name.
  final Map<String, PresetFunction> presets;

  /// Names of `@ScenarioPreset` functions that were found but already
  /// reported as invalid.
  final Set<String> rejectedPresets;

  /// Names of `@ScenarioStep` functions that were found but already reported
  /// as invalid, so calls to them are not reported again as unknown.
  final Set<String> rejectedSteps;

  /// Null when there is none, or more than one (both are errors).
  final LaunchFunction? launch;
}

const _allowedTypes = {'String', 'int', 'double', 'bool', 'Duration'};

/// Whether YAML can pass a value of Dart [type] (without `?`).
bool isPassableType(String type) {
  final list = RegExp(r'^List<(.+)>$').firstMatch(type);
  if (list != null) return _allowedTypes.contains(list.group(1));
  return _allowedTypes.contains(type);
}

/// Finds `@ScenarioStep` and `@ScenarioLaunch` functions.
///
/// Uses only the syntax tree (no type resolution), so it is fast and does not
/// need the Flutter SDK. Annotations are matched by name.
DartDiscovery discoverDart(
  ScenarioPatrolConfig config,
  Diagnostics diags,
  Messages msg, {
  required Set<String> builtInSteps,
  required bool needLaunch,
}) {
  final steps = <String, CustomStep>{};
  final launches = <LaunchFunction>[];
  final rejectedSteps = <String>{};
  final presets = <String, PresetFunction>{};
  final rejectedPresets = <String>{};
  var rejectedLaunch = false;

  for (final relative in _dartFiles(config)) {
    final String content;
    try {
      content = File(config.abs(relative)).readAsStringSync();
    } on FileSystemException catch (e) {
      // Steps in it cannot be offered; the rest of the project still can.
      diags.warning(
        msg.dartFileUnreadable(relative, e.osError?.message ?? e.message),
        path: relative,
      );
      continue;
    }
    // Also matches prefixed annotations such as `@sp.ScenarioStep(...)`.
    // Generated tests are skipped by their header rather than by directory,
    // so that `paths.output: .` does not hide the whole project.
    if (content.startsWith(generatedMarker)) continue;
    if (!content.contains('ScenarioStep') &&
        !content.contains('ScenarioLaunch') &&
        !content.contains('ScenarioPreset')) {
      continue;
    }
    final file = SourceFile.fromString(content, url: Uri.file(relative));
    final result = parseString(
      content: content,
      path: config.abs(relative),
      throwIfDiagnostics: false,
    );
    final errors = result.errors.where(
      (e) => e.severity.name.toUpperCase() == 'ERROR',
    );
    if (errors.isNotEmpty) {
      final e = errors.first;
      diags.error(
        msg.dartParseError(e.message),
        span: file.span(e.offset, e.offset + e.length),
      );
      continue;
    }

    for (final decl in result.unit.declarations) {
      if (decl is! FunctionDeclaration) continue;
      for (final annotation in decl.metadata) {
        // `ScenarioStep`, or `sp.ScenarioStep` with an import prefix.
        final name = annotation.name.name.split('.').last;
        if (name == 'ScenarioStep') {
          final step = _readStep(
            decl,
            annotation,
            relative,
            file,
            diags,
            msg,
            builtInSteps: builtInSteps,
          );
          if (step == null) {
            final name = _stringArgument(
              annotation.arguments?.toSource() ?? '',
            );
            if (name != null) rejectedSteps.add(name);
            continue;
          }
          final previous = steps[step.name];
          if (previous != null) {
            diags.error(
              msg.duplicateStepName(step.name, previous.location),
              span: _span(file, annotation),
            );
            continue;
          }
          steps[step.name] = step;
        } else if (name == 'ScenarioPreset') {
          final preset = _readPreset(
            decl,
            annotation,
            relative,
            file,
            diags,
            msg,
          );
          if (preset == null) {
            final name = _stringArgument(
              annotation.arguments?.toSource() ?? '',
            );
            if (name != null) rejectedPresets.add(name);
            continue;
          }
          final previous = presets[preset.name];
          if (previous != null) {
            diags.error(
              msg.duplicatePresetName(preset.name, previous.location),
              span: _span(file, annotation),
            );
            continue;
          }
          presets[preset.name] = preset;
        } else if (name == 'ScenarioLaunch') {
          final launch = _readLaunch(decl, relative, file, diags, msg);
          if (launch != null) {
            launches.add(launch);
          } else {
            rejectedLaunch = true;
          }
        }
      }
    }
  }

  LaunchFunction? launch;
  if (needLaunch) {
    if (launches.isEmpty) {
      // An invalid launch function was already reported where it is.
      if (!rejectedLaunch) {
        diags.error(
          msg.launchMissing(config.dartSearchDirs.join(', ')),
          path: config.dartSearchDirs.first,
          hint: msg.launchMissingHint,
        );
      }
    } else if (launches.length > 1) {
      diags.error(
        msg.launchMultiple(launches.map((l) => l.location).join(', ')),
        path: launches.first.file,
      );
    } else {
      launch = launches.single;
    }
  }
  return DartDiscovery(
    steps,
    launch,
    rejectedSteps: rejectedSteps,
    presets: presets,
    rejectedPresets: rejectedPresets,
  );
}

List<String> _dartFiles(ScenarioPatrolConfig config) {
  final files = <String>{};
  // An output directory that leads out of the project is reported by
  // `runPipeline`. It is neither listed nor entered (#29): only its path is
  // needed to skip it, and listing it could fail on something outside.
  final skip = isInsideProject(config.root, config.abs(config.output))
      ? null
      : p.posix.normalize(config.output);
  // Links are followed, as before, but each directory is entered once, so
  // a link back to a parent directory does not loop.
  final seen = <String>{};

  void walk(Directory directory) {
    final relativeDir = p
        .relative(directory.path, from: config.root)
        .replaceAll(r'\', '/');
    if (skip != null &&
        (relativeDir == skip || p.posix.isWithin(skip, relativeDir))) {
      return;
    }
    // Tool and build output (.dart_tool/, build/) is never user code, also
    // when a search directory itself lies under it.
    if (p.posix
        .split(relativeDir)
        .any(
          (s) => s == 'build' || (s.startsWith('.') && s != '.' && s != '..'),
        )) {
      return;
    }
    final String real;
    try {
      real = directory.resolveSymbolicLinksSync();
    } on FileSystemException {
      return;
    }
    if (!seen.add(real)) return;
    final List<FileSystemEntity> entries;
    try {
      // Sorted, so that when two paths lead to one directory, the same one
      // is used every time: it ends up in generated imports.
      entries = directory.listSync()..sort((a, b) => a.path.compareTo(b.path));
    } on FileSystemException {
      return;
    }
    for (final entity in entries) {
      final name = p.basename(entity.path);
      // Tool and build output (.dart_tool/, build/) is never user code.
      if (name.startsWith('.') || name == 'build') continue;
      if (entity is Directory) {
        walk(entity);
      } else if (entity is File && name.endsWith('.dart')) {
        files.add(
          p.relative(entity.path, from: config.root).replaceAll(r'\', '/'),
        );
      } else if (entity is Link) {
        final target = FileSystemEntity.typeSync(entity.path);
        if (target == FileSystemEntityType.directory) {
          walk(Directory(entity.path));
        } else if (target == FileSystemEntityType.file &&
            name.endsWith('.dart')) {
          files.add(
            p.relative(entity.path, from: config.root).replaceAll(r'\', '/'),
          );
        }
      }
    }
  }

  for (final dir in config.dartSearchDirs) {
    final directory = Directory(config.abs(dir));
    if (directory.existsSync()) walk(directory);
  }
  return files.toList()..sort();
}

CustomStep? _readStep(
  FunctionDeclaration decl,
  Annotation annotation,
  String relative,
  SourceFile file,
  Diagnostics diags,
  Messages msg, {
  required Set<String> builtInSteps,
}) {
  // Read from the source text: the argument AST differs between analyzer
  // versions, and only plain string literals are supported anyway.
  final args = annotation.arguments?.toSource() ?? '';
  final description = _stringArgument(args, named: 'description');
  final name = _stringArgument(args);
  if (name == null) {
    diags.error(msg.annotationNeedsName, span: _span(file, annotation));
    return null;
  }

  var ok = true;
  if (!identifierPattern.hasMatch(name)) {
    diags.error(msg.stepNameFormat(name), span: _span(file, annotation));
    ok = false;
  } else if (builtInSteps.contains(name)) {
    diags.error(msg.stepNameClash(name), span: _span(file, annotation));
    ok = false;
  }

  // Generated tests live in another library and cannot call private names.
  if (decl.name.lexeme.startsWith('_')) {
    diags.error(
      msg.privateFunction(decl.name.lexeme),
      span: _nameSpan(file, decl),
    );
    ok = false;
  }

  final returnType = decl.returnType?.toSource().replaceAll(' ', '');
  if (returnType != 'Future<void>') {
    diags.error(
      msg.stepReturnType,
      span: decl.returnType == null
          ? _nameSpan(file, decl)
          : _span(file, decl.returnType!),
    );
    ok = false;
  }

  final params =
      decl.functionExpression.parameters?.parameters ??
      const <FormalParameter>[];
  if (params.isEmpty ||
      !params.first.isRequiredPositional ||
      parameterTypeOf(params.first) != 'PatrolIntegrationTester') {
    diags.error(
      msg.stepFirstParam,
      span: params.isEmpty ? _nameSpan(file, decl) : _span(file, params.first),
    );
    ok = false;
  }

  final parameters = <StepParameter>[];
  for (final param in params.skip(1)) {
    if (!param.isNamed) {
      diags.error(msg.stepParamsNamed, span: _span(file, param));
      ok = false;
      continue;
    }
    final paramName = param.name?.lexeme ?? '';
    var type = parameterTypeOf(param) ?? 'dynamic';
    final nullable = type.endsWith('?');
    if (nullable) type = type.substring(0, type.length - 1);
    if (!isPassableType(type)) {
      diags.error(msg.stepParamType(paramName, type), span: _span(file, param));
      ok = false;
      continue;
    }
    parameters.add(
      StepParameter(paramName, type, required: param.isRequiredNamed),
    );
  }
  if (!ok) return null;

  return CustomStep(
    name: name,
    function: decl.name.lexeme,
    file: relative,
    line: file.getLine(decl.name.offset) + 1,
    description: description ?? _docComment(decl),
    parameters: parameters,
  );
}

PresetFunction? _readPreset(
  FunctionDeclaration decl,
  Annotation annotation,
  String relative,
  SourceFile file,
  Diagnostics diags,
  Messages msg,
) {
  final args = annotation.arguments?.toSource() ?? '';
  final name = _stringArgument(args);
  if (name == null) {
    diags.error(msg.annotationNeedsName, span: _span(file, annotation));
    return null;
  }
  var ok = true;
  if (!identifierPattern.hasMatch(name)) {
    diags.error(msg.presetNameFormat(name), span: _span(file, annotation));
    ok = false;
  }
  // Generated tests live in another library and cannot call private names.
  if (decl.name.lexeme.startsWith('_')) {
    diags.error(
      msg.privateFunction(decl.name.lexeme),
      span: _nameSpan(file, decl),
    );
    ok = false;
  }
  final params =
      decl.functionExpression.parameters?.parameters ??
      const <FormalParameter>[];
  final returnType = decl.returnType?.toSource().replaceAll(' ', '');
  if (returnType != 'Future<void>' ||
      params.length != 1 ||
      !params.single.isRequiredPositional ||
      parameterTypeOf(params.single) != 'PresetContext') {
    diags.error(msg.presetSignature, span: _nameSpan(file, decl));
    ok = false;
  }
  if (!ok) return null;
  return PresetFunction(
    name: name,
    function: decl.name.lexeme,
    file: relative,
    line: file.getLine(decl.name.offset) + 1,
    description: _stringArgument(args, named: 'description'),
    wrapsApp: _callsWrapApp(decl.functionExpression.body),
  );
}

/// Whether [body] uses `wrapApp` as a member, as `PresetContext.wrapApp` is
/// used: a call (`ctx.wrapApp(...)`), `ctx.wrapApp.call(...)`, or a
/// tear-off passed on (`register(ctx.wrapApp)`). A local of the same name,
/// and text in a string or comment, do not count.
bool _callsWrapApp(FunctionBody body) => _callsMember(body, 'wrapApp');

/// Whether [body] uses a member named [name] (`x.name(...)`, `x..name(...)`
/// or a tear-off `x.name`).
bool _callsMember(FunctionBody body, String name) {
  final finder = _MemberFinder(name);
  body.accept(finder);
  return finder.found;
}

class _MemberFinder extends RecursiveAstVisitor<void> {
  _MemberFinder(this.name);
  final String name;
  var found = false;

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    // Only as a member (`ctx.wrapApp`), not a local of the same name.
    final parent = node.parent;
    final member = switch (parent) {
      // `ctx..wrapApp(...)` has no target of its own: it is a cascade.
      MethodInvocation(:final methodName, :final target, :final isCascaded) =>
        methodName == node && (target != null || isCascaded),
      PrefixedIdentifier(:final identifier) => identifier == node,
      PropertyAccess(:final propertyName) => propertyName == node,
      _ => false,
    };
    if (node.name == name && member) found = true;
    super.visitSimpleIdentifier(node);
  }
}

LaunchFunction? _readLaunch(
  FunctionDeclaration decl,
  String relative,
  SourceFile file,
  Diagnostics diags,
  Messages msg,
) {
  final params =
      decl.functionExpression.parameters?.parameters ??
      const <FormalParameter>[];
  final returnType = decl.returnType?.toSource().replaceAll(' ', '');
  final ok =
      returnType == 'Future<void>' &&
      params.length == 2 &&
      params.every((p) => p.isRequiredPositional) &&
      parameterTypeOf(params[0]) == 'PatrolIntegrationTester' &&
      parameterTypeOf(params[1]) == 'LaunchContext';
  if (!ok) {
    diags.error(msg.launchSignature, span: _nameSpan(file, decl));
    return null;
  }
  // Generated tests live in another library and cannot call private names.
  if (decl.name.lexeme.startsWith('_')) {
    diags.error(
      msg.privateFunction(decl.name.lexeme),
      span: _nameSpan(file, decl),
    );
    return null;
  }
  return LaunchFunction(
    decl.name.lexeme,
    relative,
    file.getLine(decl.name.offset) + 1,
    callsWrap: _callsMember(decl.functionExpression.body, 'wrap'),
  );
}

final _string = r'''(?:'((?:[^'\\]|\\.)*)'|"((?:[^"\\]|\\.)*)")''';

/// The first positional string literal in [args] (`('name', ...)`), or the
/// value of the named argument [named].
String? _stringArgument(String args, {String? named}) {
  final pattern = named == null
      ? RegExp('^\\(\\s*$_string')
      : RegExp('\\b$named\\s*:\\s*$_string');
  final m = pattern.firstMatch(args);
  if (m == null) return null;
  return (m.group(1) ?? m.group(2))!.replaceAllMapped(
    RegExp(r'\\(.)'),
    (e) => e.group(1)!,
  );
}

/// The declared type of [param], read from its source so that it works with
/// every analyzer version's AST: `required String product = 'x'` → `String`.
String? parameterTypeOf(FormalParameter param) {
  final name = param.name?.lexeme;
  if (name == null) return null;
  var source = param.toSource();
  final defaultAt = RegExp(r'\s*[=:]\s*').allMatches(source).where((m) {
    // The default value starts after the parameter name.
    final before = source.substring(0, m.start).trimRight();
    return before.endsWith(name);
  });
  if (defaultAt.isNotEmpty) source = source.substring(0, defaultAt.first.start);
  source = source.trimRight();
  if (!source.endsWith(name)) return null;
  var type = source.substring(0, source.length - name.length).trim();
  type = type
      .replaceFirst(RegExp(r'^(?:@\w+\s+)*'), '')
      .replaceFirst(RegExp(r'^(?:required|covariant|final|const|var)\s+'), '')
      .replaceFirst(RegExp(r'^(?:required|covariant|final|const|var)\s+'), '')
      .replaceAll(' ', '');
  return type.isEmpty ? null : type;
}

String? _docComment(FunctionDeclaration decl) {
  final comment = decl.documentationComment;
  if (comment == null) return null;
  final text = comment.tokens
      .map((t) => t.lexeme.replaceFirst(RegExp(r'^///\s?'), ''))
      .join(' ')
      .trim();
  return text.isEmpty ? null : text;
}

FileSpan _span(SourceFile file, AstNode node) =>
    file.span(node.offset, node.end);

FileSpan _nameSpan(SourceFile file, FunctionDeclaration decl) =>
    file.span(decl.name.offset, decl.name.end);
