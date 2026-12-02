import 'package:path/path.dart' as p;

import '../config/config.dart';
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

  /// Import URIs, mapped to their prefix (null for none).
  final Map<String, String?> imports = {};

  void addImport(String uri, {String? prefix}) => imports[uri] = prefix;

  /// Imports the Dart file at [projectPath] (relative to the project root)
  /// with a path relative to the generated file.
  void importProjectFile(String projectPath) {
    final from = p.posix.dirname(outputFile);
    addImport(p.posix.relative(projectPath, from: from));
  }
}
