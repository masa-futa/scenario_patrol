import 'dart:async';

import 'package:build/build.dart';
import 'package:glob/glob.dart';
import 'package:path/path.dart' as p;

import '../config/config.dart';
import '../emitter/test_emitter.dart';
import '../generator.dart';
import '../validator/diagnostic.dart';

/// Builds what `generate` writes, one build_runner step per output:
///
/// - each scenario file (`<scenarios>/{{}}.yaml` or `.yml`) gives its test
///   (`<output>/{{}}_test.dart`)
/// - the package (`$package$`) gives the identifier constants (`ids_dart`)
///
/// The paths come from `scenario_patrol.yaml` when build_runner starts, as
/// build_runner fixes each builder's outputs before it builds; a changed
/// path needs a restart of `build_runner watch`.
///
/// Every step runs the same pipeline as the CLI on the project's files, so
/// the output is identical. A scenario's test depends on the whole project
/// (the catalog, flows, custom steps and the other scenarios, which can
/// make the run fail), so each step reads every file the pipeline reads
/// through build_runner, which then rebuilds when any of them changes. The
/// pipeline runs once for the same contents and its result is shared by
/// the steps.
///
/// Not covered: the JSON Schema (`.scenario_patrol/schema.json`), which is
/// for editors and is written by `generate` or `schema`. Generated tests
/// whose YAML is deleted are removed by build_runner itself.
class ScenarioPatrolBuilder implements Builder {
  ScenarioPatrolBuilder({required this.root})
    : config = ScenarioPatrolConfig.load(root, Diagnostics());

  /// Absolute path of the project root.
  final String root;

  /// The configuration when the builder was created, which decides
  /// [buildExtensions].
  final ScenarioPatrolConfig config;

  @override
  late final Map<String, List<String>> buildExtensions = {
    for (final ext in ['yaml', 'yml'])
      '^${_prefix(config.scenarios)}{{}}.$ext': [
        '${_prefix(config.output)}{{}}_test.dart',
      ],
    r'$package$': [config.idsDart],
  };

  /// [path] as a glob that matches only itself: `e2e/ids[1].yaml` would
  /// otherwise match `e2e/ids1.yaml`.
  static String _escape(String path) =>
      path.replaceAllMapped(RegExp(r'[\\\[\]{}*?,]'), (m) => '\\${m[0]}');

  static String _prefix(String dir) {
    final d = p.posix.normalize(dir);
    return d == '.' ? '' : '$d/';
  }

  /// The last pipeline result, by the contents it was run on.
  String? _key;
  Future<GenerationResult>? _result;

  /// The step that reports the problems of [_result]. Kept with it, so
  /// that nothing of an older result stays.
  AssetId? _reporter;

  @override
  Future<void> build(BuildStep buildStep) async {
    final read = await _read(buildStep);
    final key = read.key;
    if (_key != key || _result == null) {
      _key = key;
      _reporter = null;
      _result = Future.sync(() => runPipeline(root, partial: true));
    }
    final pending = _result!;
    final GenerationResult result;
    try {
      result = await pending;
    } catch (_) {
      // A file that could not be read for a moment, say: the next build
      // runs the pipeline again, even on the same contents.
      if (identical(_result, pending)) {
        _key = null;
        _result = null;
      }
      rethrow;
    }
    final msg = result.messages;
    final input = buildStep.inputId;

    // Every problem is reported once, by the first step that runs on these
    // contents, whichever it is: `generate_for` may leave out any step,
    // `$package$` included, and errors must still fail the build. Every
    // step depends on the same files, so they all run again when one
    // changes; a step that runs again on the same contents (build_runner
    // retries a failed one) reports again.
    if (_key == key && (_reporter ??= input) == input) {
      for (final d in result.diags.sorted) {
        _log(d, result);
      }
    }

    if (input.path == r'$package$') {
      if (read.scenarios.isEmpty && result.files > 0) {
        log.warning(
          formatDiagnostic(
            Diagnostic(
              Severity.warning,
              msg.builderNoScenarioSources(result.config.scenarios),
              path: result.config.scenarios,
              hint: msg.builderNoScenarioSourcesHint,
            ),
            didYouMean: msg.didYouMean,
          ),
        );
      }
      if (result.ids case final ids?) {
        await buildStep.writeAsString(
          AssetId(input.package, result.config.idsDart),
          ids,
        );
      }
      return;
    }

    final output = testPathFor(result.config, input.path);
    // Nothing is written for a scenario with errors, for any when the
    // errors are outside scenarios (both reported by the package step), or
    // for a flow inside the scenarios.
    final test = result.tests[output];
    if (test == null) return;
    // Paths changed since build_runner started: the declared output is
    // elsewhere. The package step names the new paths' problems, if any.
    final expected = AssetId(input.package, testPathFor(config, input.path));
    if (expected.path != output) return;
    await buildStep.writeAsString(expected, test);
  }

  void _log(Diagnostic d, GenerationResult result) {
    final text = formatDiagnostic(d, didYouMean: result.messages.didYouMean);
    if (d.severity == Severity.error) {
      // A severe message fails the step, as an error fails `generate`.
      log.severe(text);
    } else {
      log.warning(text);
    }
  }

  /// Reads, through build_runner, every file the pipeline reads, so that
  /// build_runner runs the step again when one changes. Files outside the
  /// target's `sources` cannot be read this way: the pipeline still reads
  /// them, but a change to them does not start a build.
  Future<_Read> _read(BuildStep step) async {
    final package = step.inputId.package;
    final c = config;
    final globs = <String>[
      configFileName,
      'pubspec.yaml',
      'pubspec.lock',
      _escape(c.ids),
      '${_escape(_prefix(c.scenarios))}**.{yaml,yml}',
      '${_escape(_prefix(c.flows))}**.{yaml,yml}',
      for (final dir in c.dartSearchDirs) '${_escape(_prefix(dir))}**.dart',
      // The app's widget classes, for the `type` selector.
      'lib/**.dart',
    ];
    final ids = <AssetId>{};
    for (final glob in globs) {
      await for (final id in step.findAssets(Glob(glob))) {
        ids.add(id);
      }
    }
    final scenarioFiles = RegExp(r'\.ya?ml$');
    final scenariosDir = p.posix.normalize(c.scenarios);
    final flows = p.posix.normalize(c.flows);
    final scenarios = <String>{
      for (final id in ids)
        if (scenarioFiles.hasMatch(id.path) &&
            (scenariosDir == '.' || p.posix.isWithin(scenariosDir, id.path)) &&
            !(flows != scenariosDir && p.posix.isWithin(flows, id.path)))
          id.path,
    };
    // This builder's own outputs are left out: a step must not read
    // another step's output. Only them, as the output directory can hold
    // inputs too (`output: .`).
    final outputs = {c.idsDart, for (final s in scenarios) testPathFor(c, s)};
    final sorted = ids.where((id) => !outputs.contains(id.path)).toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    final key = StringBuffer();
    for (final id in sorted) {
      if (!await step.canRead(id)) continue;
      key.writeln('${id.path} ${await step.digest(id)}');
    }
    // `package` keeps two packages' runs apart (one builder per package).
    return _Read('$package\n$key', scenarios);
  }
}

class _Read {
  _Read(this.key, this.scenarios);
  final String key;

  /// Scenario files build_runner sees.
  final Set<String> scenarios;
}
