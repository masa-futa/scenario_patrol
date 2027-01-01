import 'package:dart_style/dart_style.dart';
import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';

import '../config/config.dart';
import '../generated_files.dart';
import '../model/dart_functions.dart';
import '../model/emit_context.dart';
import '../model/launch_context.dart';
import '../model/model.dart';
import '../model/step_calls.dart';
import '../model/values.dart';
import '../resolver/id_catalog.dart';
import '../resolver/widget_types.dart'
    show deprecatedFlutterLibraries, flutterUiLibraries;
import '../steps/include.dart';
import '../steps/optional.dart';
import '../version.dart';

/// Formatting is pinned to one language version so that the same YAML
/// always yields the same code, whatever SDK runs the generator.
final _formatter = DartFormatter(languageVersion: Version(3, 8, 0));

/// The `_test.dart` path for a scenario file: `e2e/scenarios/a/login.yaml`
/// → `patrol_test/generated/a/login_test.dart`.
String testPathFor(ScenarioPatrolConfig config, String scenarioPath) {
  final relative = p.posix.relative(scenarioPath, from: config.scenarios);
  final withoutExt = relative.replaceFirst(RegExp(r'\.ya?ml$'), '');
  // Normalized, so that `output: .` yields `login_test.dart`, not
  // `./login_test.dart`: paths are compared as strings for collisions and
  // stale tests.
  return p.posix.normalize(
    p.posix.join(config.output, '${withoutExt}_test.dart'),
  );
}

/// Writes the Dart test file for [file].
String emitTestFile(
  ScenarioFile file,
  ScenarioPatrolConfig config,
  LaunchFunction? launch,
) {
  final outputPath = testPathFor(config, file.path);
  final ctx = EmitContext(
    locale: config.locale,
    launch: launch,
    outputFile: outputPath,
  );

  final body = StringBuffer();
  final flows = {for (final f in file.flows) f.name: f};
  final env = <String>{
    ..._envOf([...file.background, ...file.teardown], flows),
    for (final s in file.scenarios) ...[
      ..._envOf(s.steps, flows),
      ...s.argsEnv,
    ],
  }.toList()..sort();
  for (final name in env) {
    body.writeln(
      'const ${envConstName(name)} = String.fromEnvironment(${dartString(name)});',
    );
  }
  if (env.isNotEmpty) body.writeln();

  if (!file.config.isEmpty) {
    final args = [
      // Keep Patrol's default for patrolTest, which turns logs on.
      'printLogs: true',
      for (final key in TesterConfig.keys)
        if (file.config.values[key] case final v?) '$key: ${v.toDart(ctx)}',
    ].join(', ');
    body.writeln('const _config = PatrolTesterConfig($args);');
    body.writeln();
  }

  // In a file that uses presets or launch arguments (`app.args`), every
  // test gets a `launchContext()` function that `launch` calls for its
  // LaunchContext, so that `background` and `teardown` launch with the
  // test's own. A scenario with presets returns the one its presets
  // registered wrappers on, so they reach the app; a scenario without
  // returns a new one (with its arguments) each time, as `launch` does in
  // other files. Files without either are unchanged.
  final usesContext = file.scenarios.any(
    (s) => s.presets.isNotEmpty || s.args.isNotEmpty,
  );
  const contextFn = 'launchContext';
  if (usesContext) ctx.launchContextVar = contextFn;
  final helperParams = usesContext
      ? 'PatrolIntegrationTester \$, LaunchContext Function() $contextFn'
      : 'PatrolIntegrationTester \$';
  final helperArgs = usesContext ? '\$, $contextFn' : '\$';

  // Flows are top-level functions, so that one can call another whatever
  // their order.
  // A flow that runs inside `optional` also takes the function that its
  // steps report their location to, so that the log line names the step
  // in the flow that failed, not the `include`.
  final inOptional = _flowsInOptional(file, flows);
  for (final flow in file.flows) {
    final tracked = inOptional.contains(flow.name);
    final params = [
      helperParams,
      for (final p in flow.params) 'String ${flowParamName(p)}',
      if (tracked) '[void Function(String step)? $optionalAtParam]',
    ].join(', ');
    body
      ..writeln('// flow: ${flow.name} (${_line(flow.path)})')
      ..writeln('Future<void> ${flowFunctionName(flow.name)}($params) async {');
    ctx.optionalMarker = tracked ? '$optionalAtParam?.call' : null;
    _writeSteps(body, flow.steps, ctx);
    ctx.optionalMarker = null;
    body
      ..writeln('}')
      ..writeln();
  }

  body.writeln('void main() {');
  final shared = file.platforms;
  final usesShared =
      shared != null &&
      file.scenarios.any((s) => identical(s.platforms, shared));
  if (usesShared) {
    body.writeln('// platforms: [${shared.map((p) => p.name).join(', ')}]');
    body.writeln('final notOnPlatform = !${_isOnPlatform(shared)};');
    body.writeln();
  }
  body.writeln('group(${dartString(file.feature)}, () {');
  // Closes a race in Patrol's own workaround for OS semantics on Android;
  // see ignoreSemanticsEnabledChanges in package:scenario_patrol.
  body.writeln('setUp(ignoreSemanticsEnabledChanges);');
  body.writeln();

  if (file.background.isNotEmpty) {
    body.writeln('Future<void> background($helperParams) async {');
    _writeSteps(body, file.background, ctx);
    body.writeln('}');
    body.writeln();
  }
  if (file.teardown.isNotEmpty) {
    body.writeln('Future<void> teardown($helperParams) async {');
    _writeSteps(body, file.teardown, ctx);
    body.writeln('}');
    body.writeln();
  }

  for (final scenario in file.scenarios) {
    final args = <String>[dartString(scenario.name)];
    if (scenario.tags.isNotEmpty) {
      args.add('tags: [${scenario.tags.map(dartString).join(', ')}]');
    }
    if (scenario.skip) {
      args.add('skip: true');
    } else if (scenario.platforms != null) {
      args.add(
        identical(scenario.platforms, shared)
            ? 'skip: notOnPlatform'
            : 'skip: !${_isOnPlatform(scenario.platforms!)}',
      );
    }
    if (!file.config.isEmpty) args.add('config: _config');

    if (scenario.example != null) {
      body.writeln('// example: ${_line(scenario.example!)}');
    }
    if (scenario.skipReason != null) {
      body.writeln('// skip: ${_line(scenario.skipReason!)}');
    }
    body.writeln('patrolTest(${args.join(', ')}, (\$) async {');
    final scenarioEnv = <String>{
      ..._envOf([
        ...file.background,
        ...scenario.steps,
        ...file.teardown,
      ], flows),
      ...scenario.argsEnv,
    }.toList()..sort();
    if (scenarioEnv.isNotEmpty) {
      final entries = scenarioEnv
          .map((n) => '${dartString(n)}: ${envConstName(n)}')
          .join(', ');
      body.writeln('requireEnv({$entries});');
    }
    if (scenario.presets.isNotEmpty) {
      body
        ..writeln(
          'final presetContext = ${newLaunchContext(ctx, scenario.args)};',
        )
        ..writeln('LaunchContext $contextFn() => presetContext;');
    } else if (usesContext) {
      body.writeln(
        'LaunchContext $contextFn() => ${newLaunchContext(ctx, scenario.args)};',
      );
    }
    if (file.teardown.isNotEmpty) body.writeln('try {');
    for (final preset in scenario.presets) {
      final prefix = ctx.importProjectFile(preset.file);
      body
        ..writeln('// given: ${preset.name}')
        ..writeln(
          'await $prefix.${preset.function}(PresetContext(presetContext));',
        );
    }
    if (file.background.isNotEmpty) {
      body.writeln('await background($helperArgs);');
    }
    _writeSteps(body, scenario.steps, ctx);
    if (file.teardown.isNotEmpty) {
      // Runs even when a step fails.
      body.writeln('} finally {');
      body.writeln('await teardown($helperArgs);');
      body.writeln('}');
    }
    body.writeln('});');
    body.writeln();
  }
  body.writeln('});');
  body.writeln('}');

  final out = StringBuffer()
    ..writeln('$generatedMarker $generatorVersion from ${_line(file.path)}')
    ..writeln(
      '// source-hash: ${file.sourceHash} — DO NOT EDIT. '
      'Edit the YAML and run `dart run scenario_patrol generate`.',
    )
    ..writeln('// ignore_for_file: type=lint')
    ..writeln();
  final importSet = <(String, String?)>{
    ('package:flutter_test/flutter_test.dart', null),
    ('package:patrol/patrol.dart', null),
    ('package:scenario_patrol/runtime.dart', null),
    ...ctx.imports,
  };
  // Material and Cupertino export the widgets library.
  if (importSet.any((i) => i.$2 == null && flutterUiLibraries.contains(i.$1))) {
    importSet.remove(('package:flutter/widgets.dart', null));
  }
  final imports = importSet.toList()
    // package: imports first, then relative ones; by URI, then prefix.
    ..sort((a, b) {
      final kind = (a.$1.startsWith('package:') ? 0 : 1).compareTo(
        b.$1.startsWith('package:') ? 0 : 1,
      );
      if (kind != 0) return kind;
      final uri = a.$1.compareTo(b.$1);
      if (uri != 0) return uri;
      return (a.$2 ?? '').compareTo(b.$2 ?? '');
    });
  for (final (uri, prefix) in imports) {
    if (deprecatedFlutterLibraries.contains(uri)) {
      out.writeln('// ignore: deprecated_member_use');
    }
    out.writeln(
      "import ${dartString(uri)}${prefix == null ? '' : ' as $prefix'};",
    );
  }
  out.writeln();
  out.write(body);
  return _formatter.format(out.toString());
}

/// Names of the flows that run inside an `optional` step, directly or
/// through other flows.
Set<String> _flowsInOptional(
  ScenarioFile file,
  Map<String, FlowFunction> flows,
) {
  final found = <String>{};
  void visit(List<StepCall> calls, bool inOptional) {
    for (final call in calls) {
      final step = call.step;
      if (step is IncludeStep && inOptional && found.add(step.flow)) {
        // Every step of the flow then runs inside that `optional`.
        visit(flows[step.flow]?.steps ?? const [], true);
      }
      visit(step.nested, inOptional || step is OptionalStep);
    }
  }

  visit([
    ...file.background,
    ...file.teardown,
    for (final s in file.scenarios) ...s.steps,
  ], false);
  for (final flow in file.flows) {
    visit(flow.steps, false);
  }
  return found;
}

/// The `--dart-define` names [calls] read, with those of the flows they
/// include, at any depth.
Set<String> _envOf(List<StepCall> calls, Map<String, FlowFunction> flows) {
  final env = <String>{};
  final seen = <String>{};
  void add(List<StepCall> calls) {
    for (final call in withNested(calls)) {
      env.addAll(call.env);
      final step = call.step;
      if (step is IncludeStep && seen.add(step.flow)) {
        add(flows[step.flow]?.steps ?? const []);
      }
    }
  }

  add(calls);
  return env;
}

/// [text] on one line, so that it cannot end a `//` comment early.
String _line(String text) => text.replaceAll(RegExp(r'[\r\n]+'), ' ');

void _writeSteps(StringBuffer body, List<StepCall> steps, EmitContext ctx) =>
    body.write(emitStepCalls(steps, ctx));

String _isOnPlatform(Set<Platform> platforms) {
  final sorted = platforms.toList()..sort((a, b) => a.index.compareTo(b.index));
  return 'isOnPlatform({${sorted.map((p) => 'ScenarioPlatform.${p.name}').join(', ')}})';
}

/// Writes `lib/test_ids.g.dart` from the identifier catalog.
String emitTestIds(IdCatalog catalog) {
  final out = StringBuffer()
    ..writeln('$generatedMarker $generatorVersion from ${_line(catalog.path)}')
    ..writeln(
      '// DO NOT EDIT. Edit ${_line(catalog.path)} and run `dart run scenario_patrol generate`.',
    )
    ..writeln('// ignore_for_file: type=lint')
    ..writeln()
    ..writeln("import 'package:flutter/foundation.dart';")
    ..writeln()
    ..writeln(
      '/// Identifiers from ${_line(catalog.path)}. Use them as widget keys in the',
    )
    ..writeln(r'/// app; generated tests find them with `$(#name)`.')
    ..writeln('abstract final class TestIds {');
  String? category;
  for (final entry in catalog.entries) {
    if (entry.category != category) {
      if (category != null) out.writeln();
      category = entry.category;
      out.writeln('// ${_line(entry.category)}');
    }
    if (entry.description.isNotEmpty) {
      out.writeln('/// ${_line(entry.description)}');
    }
    out.writeln(
      'static const ${testIdConstName(entry.name)} = Key(${dartString(entry.name)});',
    );
  }
  out.writeln('}');
  return _formatter.format(out.toString());
}
