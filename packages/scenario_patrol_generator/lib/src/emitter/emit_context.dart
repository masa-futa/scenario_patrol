import 'package:path/path.dart' as p;

import '../config/config.dart';
import '../model/values.dart';
import '../resolver/dart_discovery.dart';

/// What step emitters need while writing one test file.
class EmitContext {
  EmitContext({
    required this.config,
    required this.launch,
    required this.outputFile,
  });

  final ScenarioPatrolConfig config;

  /// The launch function, when `app.launch` is `function`.
  final LaunchFunction? launch;

  /// Path of the file being written, relative to the project root.
  final String outputFile;

  /// The variable that holds the test's `LaunchContext`, when the file uses
  /// presets: presets register wrappers on it, and `launch` passes it on.
  /// Null otherwise, and `launch` creates its own.
  String? launchContextVar;

  /// Inside an `optional` step, the function each nested step calls with
  /// its location before it runs, so that a failure names the step. Null
  /// elsewhere.
  String? optionalMarker;

  /// A new `LaunchContext` with the configured locale and [args]
  /// (`app.args`).
  String newLaunchContext([Map<String, DartValue> args = const {}]) {
    final locale = config.locale;
    final named = [
      if (locale != null) 'locale: ${dartString(locale)}',
      if (args.isNotEmpty)
        'args: {${[for (final MapEntry(:key, :value) in args.entries) '${dartString(key)}: ${value.toDart(this)}'].join(', ')}}',
    ];
    return 'LaunchContext(${named.join(', ')})';
  }

  /// Imports as (URI, prefix) pairs, the prefix null for none. One URI can
  /// be imported more than once, with different prefixes: a project file
  /// can hold both a preset (imported with a prefix) and the app widget of
  /// `app.launch: widget` (imported as configured).
  final Set<(String, String?)> imports = {};

  void addImport(String uri, {String? prefix}) => imports.add((uri, prefix));

  final Map<String, String> _projectPrefixes = {};

  /// Imports the Dart file at [projectPath] (relative to the project root)
  /// with a path relative to the generated file, and returns its import
  /// prefix.
  ///
  /// Custom steps and the launch function are always called through a
  /// prefix (`cart_steps.addToCart($)`), so their names never clash with
  /// the generated `background` / `teardown` functions, the runtime helpers
  /// or each other. The prefix is the file name, made unique in this file.
  String importProjectFile(String projectPath) => _importWithPrefix(
    projectPath,
    p.posix.relative(projectPath, from: p.posix.dirname(outputFile)),
  );

  /// Imports the library [uri] (`package:my_app/widgets/card.dart`) with a
  /// prefix made from its file name, like [importProjectFile], and returns
  /// the prefix.
  String importLibrary(String uri) => _importWithPrefix(uri, uri);

  /// Imports [uri] under a prefix made unique in this file; [key] says
  /// which file it is, so that one file gets one prefix.
  String _importWithPrefix(String key, String uri) {
    final known = _projectPrefixes[key];
    if (known != null) return known;
    var base = p.posix
        .basenameWithoutExtension(key)
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_]'), '_');
    if (!RegExp(r'^[a-z]').hasMatch(base)) base = 'f_$base';
    var prefix = base;
    for (var n = 2; !_prefixAvailable(prefix); n++) {
      prefix = '${base}_$n';
    }
    _projectPrefixes[key] = prefix;
    addImport(uri, prefix: prefix);
    return prefix;
  }

  bool _prefixAvailable(String prefix) =>
      !_projectPrefixes.containsValue(prefix) &&
      !imports.any((i) => i.$2 == prefix) &&
      !_takenNames.contains(prefix);

  /// Names a prefix cannot be or must not shadow: Dart reserved words,
  /// built-in identifiers (`get`, `extension`, ... cannot be import
  /// prefixes), `await` / `yield`, and the names the generated file itself
  /// declares or uses.
  static const _takenNames = {
    // Generated code
    'app', 'background', 'teardown', 'main', 'group', 'expect',
    'notOnPlatform', 'launchContext', 'presetContext', 'context',
    'optionalAt',
    // Reserved words
    'assert', 'break', 'case', 'catch', 'class', 'const', 'continue',
    'default', 'do', 'else', 'enum', 'extends', 'false', 'final', 'finally',
    'for', 'if', 'in', 'is', 'new', 'null', 'rethrow', 'return', 'super',
    'switch', 'this', 'throw', 'true', 'try', 'var', 'void', 'while', 'with',
    // Built-in identifiers
    'abstract', 'as', 'covariant', 'deferred', 'dynamic', 'export',
    'extension', 'external', 'factory', 'function', 'get', 'implements',
    'import', 'interface', 'late', 'library', 'mixin', 'operator', 'part',
    'required', 'set', 'static', 'typedef',
    // Not usable as identifiers inside async / generator functions
    'await', 'yield',
  };
}

/// The function an `optional` step passes to the steps in it, and a flow
/// run inside one takes, for the location of the step about to run.
const optionalAtParam = 'optionalAt';
