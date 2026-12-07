import 'package:source_span/source_span.dart';

import '../emitter/emit_context.dart';
import '../resolver/dart_discovery.dart';
import 'values.dart';

/// Platforms a scenario can target.
enum Platform {
  android,
  ios,
  web,
  macos;

  static Platform? tryParse(String value) {
    for (final p in values) {
      if (p.name == value) return p;
    }
    return null;
  }
}

/// One scenario YAML file, resolved and validated.
class ScenarioFile {
  ScenarioFile({
    required this.path,
    required this.sourceHash,
    required this.feature,
    required this.tags,
    required this.platforms,
    required this.config,
    required this.background,
    required this.teardown,
    required this.scenarios,
    this.flows = const [],
  });

  /// Path relative to the project root, with `/` separators.
  final String path;
  final String sourceHash;
  final String feature;
  final List<String> tags;

  /// Null when the file does not restrict platforms.
  final Set<Platform>? platforms;

  /// `PatrolTesterConfig` overrides: project config, then file config.
  final TesterConfig config;
  final List<StepCall> background;
  final List<StepCall> teardown;
  final List<Scenario> scenarios;

  /// The flows its steps include, directly or through other flows, sorted
  /// by name. Each becomes one function in the test file.
  final List<FlowFunction> flows;
}

/// A flow as one test file uses it; becomes one Dart function there.
class FlowFunction {
  FlowFunction({
    required this.name,
    required this.path,
    required this.params,
    required this.steps,
  });

  final String name;

  /// The flow file, relative to the project root.
  final String path;
  final List<String> params;
  final List<StepCall> steps;
}

/// One scenario, or one row of a scenario's `examples`; becomes one
/// `patrolTest`.
class Scenario {
  Scenario({
    required this.name,
    required this.tags,
    required this.platforms,
    required this.skip,
    required this.skipReason,
    required this.steps,
    this.presets = const [],
    this.example,
    this.args = const {},
  });

  final String name;

  /// The `examples` row this test runs, on one line with where it is
  /// (`login.yaml:12  { case: ..., email: ... }`); null without examples.
  final String? example;

  /// Arguments for the launch function (`app.args`): the file's, then the
  /// scenario's, which win key by key. Passed as `LaunchContext.args`.
  final Map<String, DartValue> args;

  /// `--dart-define` names that [args] read.
  Set<String> get argsEnv => {
    for (final v in args.values)
      if (v is DartText) ...v.env,
  };

  /// Presets to apply before anything else: the file's `given`, then the
  /// scenario's.
  final List<PresetFunction> presets;

  /// File tags followed by the scenario's own, without duplicates.
  final List<String> tags;

  /// The effective platforms: the scenario's, else the file's, else null.
  final Set<Platform>? platforms;
  final bool skip;
  final String? skipReason;
  final List<StepCall> steps;
}

/// A step as written in YAML, with where it came from.
class StepCall {
  StepCall({
    required this.line,
    required this.source,
    required this.step,
    required this.env,
    this.span,
    String? location,
  }) : location = location ?? 'line $line';

  /// 1-based line in the YAML file.
  final int line;

  /// `file.yaml:12`: where the step is, for messages at run time.
  final String location;

  /// The step's YAML on one line, for the comment above the generated code.
  final String source;
  final ResolvedStep step;

  /// `--dart-define` names the step reads through `${env.NAME}`.
  final Set<String> env;

  /// Where the step is in the YAML, for diagnostics about it.
  final FileSpan? span;
}

/// A step after resolution; knows how to write its Dart code.
abstract class ResolvedStep {
  /// Dart statements for this step, without the source comment.
  String emit(EmitContext ctx);

  /// `--dart-define` names this step reads.
  Set<String> get env => const {};

  /// `--dart-define` names whose values a failure of this step could print:
  /// a target found by such a text, a native selector or a URL. The emitter
  /// runs such a step through the `hideSecrets` runtime helper.
  Set<String> get envInFailures => const {};

  /// Steps nested in this one (control-flow steps), in YAML order.
  List<StepCall> get nested => const [];
}

/// [calls] and every step nested in them, depth first.
Iterable<StepCall> withNested(Iterable<StepCall> calls) sync* {
  for (final call in calls) {
    yield call;
    yield* withNested(call.step.nested);
  }
}

/// `PatrolTesterConfig` values, in a fixed order.
class TesterConfig {
  TesterConfig([Map<String, DartValue>? values]) : values = {...?values};

  static const keys = [
    'existsTimeout',
    'visibleTimeout',
    'settleTimeout',
    'settlePolicy',
  ];

  final Map<String, DartValue> values;

  TesterConfig merge(TesterConfig other) =>
      TesterConfig({...values, ...other.values});

  bool get isEmpty => values.isEmpty;
}
