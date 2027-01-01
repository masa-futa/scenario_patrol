import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import 'config/config.dart';
import 'emitter/test_emitter.dart';
import 'model/dart_functions.dart';
import 'model/model.dart';
import 'model/values.dart';
import 'parser/values.dart';
import 'parser/yaml_source.dart';
import 'resolver/dart_discovery.dart';
import 'resolver/flows.dart';
import 'resolver/id_catalog.dart';
import 'resolver/patrol_api.dart';
import 'resolver/test_names.dart';
import 'resolver/widget_types.dart';
import 'steps/include.dart';
import 'steps/platform_step.dart';
import 'steps/registry.dart';
import 'steps/step_definition.dart';
import 'validator/diagnostic.dart';
import 'validator/messages.dart';

/// A test made from a scenario: [at] is where its name comes from.
typedef _Test = ({Scenario scenario, YamlNode at, bool fromExample});

/// Resolves and validates one scenario file: variables, identifiers and
/// steps. Reports every problem it finds; returns null if there were errors.
class ScenarioResolver {
  ScenarioResolver({
    required this.config,
    required this.catalog,
    required this.dart,
    required this.diags,
    required this.msg,
    required this.patrol,
    this.testNames,
    FlowLibrary? flows,
    WidgetTypeSource? widgetTypes,
  }) : flows = flows ?? FlowLibrary.empty(),
       widgetTypes = widgetTypes ?? WidgetTypeSource.forProject(config.root);

  final ScenarioPatrolConfig config;
  final IdCatalog catalog;
  final DartDiscovery dart;
  final Diagnostics diags;
  final Messages msg;
  final PatrolApiSource patrol;

  /// The project's flows, for `include`.
  final FlowLibrary flows;

  /// Names of flows included by some scenario file read so far.
  final Set<String> includedFlows = {};

  /// The classes the `type` selector can name, read on first use.
  final WidgetTypeSource widgetTypes;

  /// Reports names too long for Android; null skips the check.
  final AndroidTestNames? testNames;

  static const _fileKeys = [
    'feature',
    'scenarios',
    'tags',
    'platforms',
    'vars',
    'background',
    'teardown',
    'config',
    'given',
    'app',
  ];
  static const _scenarioKeys = [
    'name',
    'steps',
    'tags',
    'platforms',
    'skip',
    'given',
    'examples',
    'app',
  ];
  static const _planned = <String, String>{};

  ScenarioFile? resolve(YamlSource source) {
    final root = source.root;
    if (root == null) return null;
    final errorsBefore = diags.errorCount;
    final base = ValueReader(diags, msg);
    final top = base.map(root, source.path);
    if (top == null) return null;
    // A flow file put with the scenarios: say where it belongs instead of
    // listing every key that a scenario file does not have.
    if (top.nodes['flow'] case final n? when !top.containsKey('feature')) {
      diags.error(
        msg.flowInScenarios(config.scenarios, config.flows),
        span: spanOf(n),
      );
      return null;
    }
    checkKeys(
      top,
      diags,
      msg,
      where: msg.fileWhere,
      allowed: _fileKeys,
      required: const ['feature', 'scenarios'],
      planned: _planned,
    );

    final vars = <String, String>{};
    final varNodes = <String, YamlNode>{};
    if (top.nodes['vars'] case final n?) {
      final m = base.map(n, 'vars');
      if (m != null) {
        for (final MapEntry(:key, :value) in m.nodes.entries) {
          final name = (key as YamlNode).value.toString();
          varNodes[name] = key;
          if (value is YamlScalar &&
              value.value != null &&
              value.value is! bool) {
            vars[name] = base.string(value, name)!;
          } else {
            diags.error(msg.varValue, span: spanOf(value));
          }
        }
      }
    }
    final read = ValueReader(diags, msg, vars: vars);

    String? feature;
    if (top.nodes['feature'] case final n?) {
      feature = read.string(n, 'feature');
    }
    final tags = <String>[];
    if (top.nodes['tags'] case final n?) {
      tags.addAll(read.stringList(n, 'tags') ?? const []);
    }
    final filePlatforms = _platforms(top.nodes['platforms'], read);

    var testerConfig = config.testerConfig;
    if (top.nodes['config'] case final n?) {
      final c = readTesterConfig(n, read, diags, msg);
      if (c != null) testerConfig = testerConfig.merge(c);
    }

    final fileGiven = top.nodes['given'] == null
        ? const <PresetFunction>[]
        : _given(top.nodes['given']!);
    final fileArgs = top.nodes['app'] == null
        ? const <String, DartValue>{}
        : _appArgs(top.nodes['app']!, read);

    final scenarios = <Scenario>[];
    final scenarioPlatforms = <(YamlNode, Set<Platform>?)>[];
    final names = <String>{};
    if (top.nodes['scenarios'] case final n?) {
      final list = read.list(n, 'scenarios');
      for (final item in list?.nodes ?? const <YamlNode>[]) {
        final tests = _scenario(
          item,
          read,
          tags,
          filePlatforms,
          source,
          fileGiven ?? const [],
          fileArgs ?? const {},
        );
        for (final (:scenario, :at, :fromExample) in tests ?? const <_Test>[]) {
          if (!names.add(scenario.name)) {
            if (fromExample) {
              diags.error(
                msg.duplicateExampleName(scenario.name),
                span: spanOf(at),
                hint: msg.duplicateExampleNameHint,
              );
            } else {
              diags.error(
                msg.duplicateScenario(scenario.name),
                span: spanOf(at),
              );
            }
          }
          _checkNameLength(source.path, feature, scenario, at);
          scenarios.add(scenario);
        }
        // Every row of `examples` has the scenario's platforms.
        scenarioPlatforms.add((
          item,
          tests == null || tests.isEmpty
              ? filePlatforms
              : tests.first.scenario.platforms,
        ));
      }
    }

    // background and teardown run in every scenario, so they are checked
    // against every platform some scenario runs on, after scenario-level
    // `platforms` overrides.
    final sharedCtx = _context(
      read,
      _unionPlatforms([for (final s in scenarios) s.platforms], filePlatforms),
      source,
    );
    final background = top.nodes['background'] == null
        ? <StepCall>[]
        : _steps(top.nodes['background']!, 'background', sharedCtx, source);
    final teardown = top.nodes['teardown'] == null
        ? <StepCall>[]
        : _steps(top.nodes['teardown']!, 'teardown', sharedCtx, source);

    // The flows this file includes, each resolved once against every
    // scenario that includes it.
    final includeSites = <(IncludeSite, Set<Platform>?)>[
      for (final key in const ['background', 'teardown'])
        for (final site in scanIncludes(top.nodes[key]))
          (site, sharedCtx.platforms),
    ];
    for (final (item, platforms) in scenarioPlatforms) {
      if (item is! YamlMap) continue;
      for (final site in scanIncludes(item.nodes['steps'])) {
        includeSites.add((site, platforms));
      }
    }
    final (flowFunctions, flowsOk) = _flows(
      flowUses(flows, includeSites),
      vars,
      varNodes,
      source,
    );

    _warnUnrestoredSettings(
      _withFlows([
        ...background,
        for (final s in scenarios) ...s.steps,
      ], flowFunctions),
      _withFlows(teardown, flowFunctions),
    );

    if (diags.errorCount > errorsBefore || !flowsOk || feature == null) {
      return null;
    }
    return ScenarioFile(
      path: source.path,
      sourceHash: sha256
          .convert(utf8.encode(source.content))
          .toString()
          .substring(0, 12),
      feature: feature,
      tags: tags,
      platforms: filePlatforms,
      config: testerConfig,
      background: background,
      teardown: teardown,
      scenarios: scenarios,
      flows: flowFunctions,
    );
  }

  /// Resolves the steps of each flow in [uses] for one test file. A flow's
  /// steps read the file's [vars] too; a parameter of the same name wins,
  /// with a warning.
  ///
  /// Problems go to a separate list first and are added once: a flow that
  /// several files include is resolved for each of them. Returns false as
  /// the second value if any flow has errors.
  (List<FlowFunction>, bool) _flows(
    Map<String, FlowUse> uses,
    Map<String, String> vars,
    Map<String, YamlNode> varNodes,
    YamlSource file,
  ) {
    var ok = true;
    final functions = <FlowFunction>[];
    for (final MapEntry(key: name, value: use) in uses.entries) {
      includedFlows.add(name);
      final flow = flows.flows[name]!;
      for (final param in flow.params) {
        if (varNodes[param] case final node?) {
          diags.warning(
            msg.flowParamShadowsVar(param, name, flow.path),
            span: spanOf(node),
            hint: msg.flowParamShadowsVarHint(param),
          );
        }
      }
      final own = Diagnostics();
      final read = ValueReader(
        own,
        msg,
        vars: vars,
        params: {for (final p in flow.params) p: use.secret.contains(p)},
        flow: name,
      );
      final steps = _steps(
        flow.steps,
        'steps',
        _context(read, use.platforms, flow.source),
        flow.source,
      );
      // Checked once more for each scenario's own platforms, for what the
      // union above lets through; only the problems are kept.
      for (final platforms in use.otherCallers) {
        _steps(
          flow.steps,
          'steps',
          _context(read, platforms, flow.source),
          flow.source,
        );
      }
      diags.addAllNew(own);
      if (own.hasErrors) {
        ok = false;
        continue;
      }
      functions.add(
        FlowFunction(
          name: name,
          path: flow.path,
          params: flow.params,
          steps: steps,
        ),
      );
    }
    return (functions, ok);
  }

  /// [steps], the steps nested in them, and the steps of the flows they
  /// include, at any depth.
  static List<StepCall> _withFlows(
    List<StepCall> steps,
    List<FlowFunction> flows,
  ) {
    final byName = {for (final f in flows) f.name: f};
    final seen = <String>{};
    final result = <StepCall>[];
    void add(List<StepCall> calls) {
      for (final call in withNested(calls)) {
        result.add(call);
        final step = call.step;
        if (step is IncludeStep && seen.add(step.flow)) {
          add(byName[step.flow]?.steps ?? const []);
        }
      }
    }

    add(steps);
    return result;
  }

  /// `platform: enableWifi` and the like change the device, and the change
  /// stays for every later test on it, even after a failure. Warns once per
  /// method when the file's `teardown` does not set that setting again.
  void _warnUnrestoredSettings(
    Iterable<StepCall> steps,
    Iterable<StepCall> teardown,
  ) {
    // Without a `platform:` step there is nothing to check, and the patrol
    // source is not read (a `platform:` step has already read it).
    if (!steps.any((call) => call.step is PlatformStep)) return;
    final api = patrol.api;
    if (api == null) return;
    // `Wifi` for `enableWifi`, when patrol has both enableWifi and
    // disableWifi.
    String? setting(StepCall call) {
      final step = call.step;
      if (step is! PlatformStep) return null;
      final m = RegExp(
        r'^(?:enable|disable)([A-Z]\w*)$',
      ).firstMatch(step.method.name);
      final name = m?.group(1);
      if (name == null) return null;
      final methods = api.allMethods;
      return methods.contains('enable$name') && methods.contains('disable$name')
          ? name
          : null;
    }

    final restored = {for (final call in teardown) ?setting(call)};
    final warned = <String>{};
    for (final call in steps) {
      final name = setting(call);
      if (name == null || restored.contains(name)) continue;
      final method = (call.step as PlatformStep).method.name;
      if (!warned.add(method)) continue;
      diags.warning(
        msg.deviceSettingNotRestored(method, name),
        span: call.span,
      );
    }
  }

  /// Warns when the scenario's test name is too long for the Android test
  /// orchestrator (#32). Scenarios that never run on Android are skipped.
  void _checkNameLength(
    String path,
    String? feature,
    Scenario scenario,
    YamlNode nameNode,
  ) {
    final names = testNames;
    if (names == null || feature == null) return;
    if (scenario.platforms case final platforms?
        when !platforms.contains(Platform.android)) {
      return;
    }
    final bytes = names.fileNameBytes(
      testPathFor(config, path),
      feature,
      scenario.name,
    );
    if (bytes > androidTestFileNameLimit) {
      diags.warning(
        msg.testNameTooLong(bytes, androidTestFileNameLimit),
        span: spanOf(nameNode),
        hint: msg.testNameTooLongHint,
      );
    }
  }

  /// Reads `given:`, a preset name or a list of them, and resolves each
  /// against the `@ScenarioPreset` functions. Returns null on error.
  List<PresetFunction>? _given(YamlNode node) {
    final List<YamlNode> items;
    if (node is YamlList) {
      items = node.nodes;
    } else if (node is YamlScalar && node.value is String) {
      items = [node];
    } else {
      diags.error(msg.givenValue, span: spanOf(node));
      return null;
    }
    final presets = <PresetFunction>[];
    var ok = true;
    for (final item in items) {
      final name = item is YamlScalar ? item.value : null;
      if (name is! String) {
        diags.error(msg.givenValue, span: spanOf(item));
        ok = false;
        continue;
      }
      final preset = dart.presets[name];
      if (preset == null) {
        // An invalid preset was already reported where it is defined.
        if (!dart.rejectedPresets.contains(name)) {
          diags.error(
            msg.unknownPreset(name),
            span: spanOf(item),
            suggestions: suggest(name, dart.presets.keys),
          );
        }
        ok = false;
        continue;
      }
      // `main` gives the generated code no app widget to wrap.
      if (preset.wrapsApp && config.launch == LaunchMode.main) {
        diags.error(msg.presetWrapsAppWithMain(name), span: spanOf(item));
        ok = false;
        continue;
      }
      presets.add(preset);
    }
    return ok ? presets : null;
  }

  /// The tests of one scenario: one, or one per `examples` row. [_Test.at]
  /// is the node to point at for problems with the test's name: the
  /// scenario's name, or the row. Returns null on error.
  List<_Test>? _scenario(
    YamlNode node,
    ValueReader read,
    List<String> fileTags,
    Set<Platform>? filePlatforms,
    YamlSource source,
    List<PresetFunction> fileGiven,
    Map<String, DartValue> fileArgs,
  ) {
    final map = read.map(node, msg.scenarioWhere);
    if (map == null) return null;
    final keysOk = checkKeys(
      map,
      diags,
      msg,
      where: msg.scenarioWhere,
      allowed: _scenarioKeys,
      required: const ['name', 'steps'],
      planned: _planned,
    );
    final tags = [...fileTags];
    if (map.nodes['tags'] case final n?) {
      for (final t in read.stringList(n, 'tags') ?? const <String>[]) {
        if (!tags.contains(t)) tags.add(t);
      }
    }
    final platforms = map.nodes['platforms'] == null
        ? filePlatforms
        : _platforms(map.nodes['platforms'], read);

    var skip = false;
    String? skipReason;
    if (map.nodes['skip'] case final n?) {
      final v = n is YamlScalar ? n.value : null;
      if (v is bool) {
        skip = v;
      } else if (v is String && v.isNotEmpty) {
        skip = true;
        skipReason = v;
      } else {
        diags.error(msg.skipValue, span: spanOf(n));
      }
    }
    final given = map.nodes['given'] == null
        ? const <PresetFunction>[]
        : _given(map.nodes['given']!);

    // Without examples, one test; with them, one per row. Rows that cannot
    // be read are left out; when none can, the name and steps are still
    // checked once.
    final examplesNode = map.nodes['examples'];
    final examples = examplesNode == null
        ? null
        : _examples(examplesNode, read);
    final rows = examples?.rows ?? const [];
    final List<(ExampleRow?, YamlNode?)> variants = examplesNode == null
        ? [(null, null)]
        : rows.isEmpty
        ? [(ExampleRow.unread(), null)]
        : rows;

    final tests = <_Test>[];
    for (final (row, rowNode) in variants) {
      final rowRead = read.withExample(row);
      final nameNode = map.nodes['name'];
      final name = nameNode == null ? null : rowRead.name(nameNode, 'name');
      final steps = map.nodes['steps'] == null
          ? <StepCall>[]
          : _steps(
              map.nodes['steps']!,
              'steps',
              _context(rowRead, platforms, source),
              source,
            );
      final args = map.nodes['app'] == null
          ? const <String, DartValue>{}
          : _appArgs(map.nodes['app']!, rowRead);
      if (name == null || args == null) continue;
      tests.add((
        scenario: Scenario(
          name: name,
          tags: tags,
          platforms: platforms,
          skip: skip,
          skipReason: skipReason,
          steps: steps,
          presets: [...fileGiven, ...?given],
          args: {...fileArgs, ...args},
          example: rowNode == null
              ? null
              : '${p.posix.basename(source.path)}:${rowNode.span.start.line + 1}'
                    '  ${_oneLine(rowNode, top: false)}',
        ),
        at: rowNode ?? nameNode!,
        fromExample: rowNode != null,
      ));
    }
    if (!keysOk ||
        given == null ||
        (examplesNode != null && !(examples?.ok ?? false))) {
      return null;
    }
    return tests;
  }

  /// Reads `examples:`, a list of rows that each map columns to text or
  /// numbers. [ok] is false after an error; [rows] then holds the rows that
  /// could be read, so that their columns are still checked.
  ({List<(ExampleRow, YamlNode)> rows, bool ok})? _examples(
    YamlNode node,
    ValueReader read,
  ) {
    final list = read.list(node, 'examples');
    if (list == null) return null;
    if (list.nodes.isEmpty) {
      diags.error(msg.examplesEmpty, span: spanOf(node));
      return null;
    }
    final rows = <(ExampleRow, YamlNode)>[];
    var ok = true;
    for (final (i, item) in list.nodes.indexed) {
      if (item is! YamlMap) {
        diags.error(msg.exampleRowShape(i + 1), span: spanOf(item));
        ok = false;
        continue;
      }
      final values = <String, String>{};
      final unread = <String>{};
      for (final MapEntry(:key, :value) in item.nodes.entries) {
        final column = (key as YamlNode).value.toString();
        if (value is YamlScalar &&
            value.value != null &&
            value.value is! bool) {
          final text = read.string(value, column)!;
          // Values are plain text, so `${env.NAME}` here would not be read.
          if (text.contains(r'${')) {
            diags.error(msg.exampleValueVariable(column), span: spanOf(value));
            unread.add(column);
            ok = false;
          } else {
            values[column] = text;
          }
        } else {
          // An empty value (`email:`) has no span of its own.
          final at = value is YamlScalar && value.value == null ? key : value;
          diags.error(msg.exampleValue(column), span: spanOf(at));
          unread.add(column);
          ok = false;
        }
      }
      rows.add((
        ExampleRow(
          values,
          number: i + 1,
          line: item.span.start.line + 1,
          unreadColumns: unread,
        ),
        item,
      ));
    }
    return (rows: rows, ok: ok);
  }

  /// Keys of the project's `app` that a scenario file cannot change: the
  /// launch method and the locale are the same for every test.
  static const _projectAppKeys = ['launch', 'locale', 'import', 'widget'];

  /// Reads `app:` of a file or scenario and returns its `args`, the values
  /// passed to the launch function as `LaunchContext.args`. Returns null on
  /// error.
  Map<String, DartValue>? _appArgs(YamlNode node, ValueReader read) {
    final map = read.map(node, 'app');
    if (map == null) return null;
    var ok = true;
    for (final keyNode in map.nodes.keys) {
      final key = (keyNode as YamlNode).value?.toString() ?? '';
      if (key == 'args') continue;
      ok = false;
      if (_projectAppKeys.contains(key)) {
        diags.error(msg.appProjectKey(key), span: spanOf(keyNode));
      } else {
        diags.error(
          msg.unknownKey(key, 'app'),
          span: spanOf(keyNode),
          suggestions: suggest(key, const ['args']),
        );
      }
    }
    final argsNode = map.nodes['args'];
    if (argsNode == null) return ok ? const {} : null;
    // `widget` and `main` call no launch function, so nothing would read
    // the arguments. The values are still checked, to report every mistake.
    if (config.launch != LaunchMode.function) {
      final keyNode =
          map.nodes.keys.firstWhere((k) => (k as YamlNode).value == 'args')
              as YamlNode;
      diags.error(
        msg.appArgsNeedFunction(config.launch.name),
        span: spanOf(keyNode),
      );
      ok = false;
    }
    final argsMap = read.map(argsNode, 'app.args');
    if (argsMap == null) return null;
    final args = <String, DartValue>{};
    for (final MapEntry(:key, :value) in argsMap.nodes.entries) {
      final keyNode = key as YamlNode;
      final name = keyNode.value;
      if (name is! String || name.isEmpty) {
        diags.error(msg.appArgName, span: spanOf(keyNode));
        ok = false;
        continue;
      }
      final what = 'app.args.$name';
      final v = value is YamlScalar ? value.value : null;
      final DartValue? arg = switch (v) {
        bool() => DartLiteral('$v'),
        num() => switch (read.number(value, what)) {
          final n? => DartLiteral('$n'),
          null => null,
        },
        String() => read.text(value, what),
        _ => null,
      };
      if (arg == null) {
        if (v is! num && v is! String) {
          diags.error(msg.appArgValue(name), span: spanOf(value));
        }
        ok = false;
        continue;
      }
      args[name] = arg;
    }
    return ok ? args : null;
  }

  /// Every platform in [each]; null (all platforms) if any entry is null.
  /// Falls back to [file] when there are no scenarios.
  static Set<Platform>? _unionPlatforms(
    List<Set<Platform>?> each,
    Set<Platform>? file,
  ) {
    if (each.isEmpty) return file;
    if (each.any((p) => p == null)) return null;
    return {for (final p in each) ...p!};
  }

  StepContext _context(
    ValueReader read,
    Set<Platform>? platforms,
    YamlSource source,
  ) => StepContext(
    read: read,
    catalog: catalog,
    dart: dart,
    config: config,
    platforms: platforms,
    patrol: patrol,
    flows: flows,
    widgetTypes: widgetTypes,
    resolveSteps: (node, what, ctx) => _steps(node, what, ctx, source),
  );

  Set<Platform>? _platforms(YamlNode? node, ValueReader read) {
    if (node == null) return null;
    final values = read.stringList(node, 'platforms');
    if (values == null) return null;
    final result = <Platform>{};
    final list = node as YamlList;
    for (var i = 0; i < values.length; i++) {
      final platform = Platform.tryParse(values[i]);
      if (platform == null) {
        diags.error(
          msg.invalidPlatform(values[i]),
          span: spanOf(list.nodes[i]),
          suggestions: suggest(values[i], [
            for (final p in Platform.values) p.name,
          ]),
        );
      } else {
        result.add(platform);
      }
    }
    return result;
  }

  List<StepCall> _steps(
    YamlNode node,
    String what,
    StepContext ctx,
    YamlSource source,
  ) {
    final list = ctx.read.list(node, what);
    if (list == null) return const [];
    final calls = <StepCall>[];
    for (final item in list.nodes) {
      final call = _step(item, ctx, source);
      if (call != null) calls.add(call);
    }
    return calls;
  }

  StepCall? _step(YamlNode node, StepContext ctx, YamlSource source) {
    final String name;
    final YamlNode nameNode;
    YamlNode? value;
    if (node is YamlScalar && node.value is String) {
      name = node.value as String;
      nameNode = node;
    } else if (node is YamlMap && node.length == 1) {
      final key = node.nodes.keys.single as YamlNode;
      name = key.value.toString();
      nameNode = key;
      final v = node.nodes.values.single;
      value = v is YamlScalar && v.value == null ? null : v;
    } else {
      ctx.diags.error(
        msg.stepShape,
        span: spanOf(node),
        hint: msg.stepShapeHint,
      );
      return null;
    }

    final definition = builtInSteps[name];
    if (definition == null) {
      final stage = plannedSteps[name];
      final renamed = renamedSteps[name];
      if (stage != null) {
        ctx.diags.error(msg.plannedStep(name, stage), span: spanOf(nameNode));
      } else if (renamed != null) {
        ctx.diags.error(
          msg.renamedStep(name, renamed),
          span: spanOf(nameNode),
          hint: msg.renamedStepHint,
          suggestions: [renamed],
        );
      } else {
        ctx.diags.error(
          msg.unknownStep(name),
          span: spanOf(nameNode),
          suggestions: suggest(name, builtInSteps.keys),
        );
      }
      return null;
    }
    if (definition.takesValue && value == null) {
      ctx.diags.error(
        msg.stepNeedsValue(name, definition.example),
        span: spanOf(nameNode),
      );
      return null;
    }
    if (!definition.takesValue && value != null) {
      ctx.diags.error(msg.stepTakesNoValue(name), span: spanOf(value));
      return null;
    }
    final step = definition.resolve(value, node, ctx);
    if (step == null) return null;
    final location =
        '${p.posix.basename(source.path)}:${node.span.start.line + 1}';
    return StepCall(
      line: node.span.start.line + 1,
      location: location,
      source: '$location  ${_oneLine(node)}',
      step: step,
      env: dartDefines(step.env),
      span: spanOf(node),
    );
  }

  /// The step's YAML on one line. Block-style maps and lists are shown in
  /// flow style (`{ target: a, text: b }`); scalars keep their quoting.
  /// With [top], a one-key map is shown as a step (`tap: x`).
  static String _oneLine(YamlNode node, {bool top = true}) {
    final text = _flow(node, top: top);
    return text.length > 120 ? '${text.substring(0, 117)}...' : text;
  }

  static String _flow(YamlNode node, {bool top = false}) {
    if (node is YamlMap) {
      final entries = [
        for (final MapEntry(:key, :value) in node.nodes.entries)
          value is YamlScalar && value.value == null
              ? _flow(key as YamlNode)
              : '${_flow(key as YamlNode)}: ${_flow(value)}',
      ];
      // The step itself is a one-key map: `tap: x`, not `{ tap: x }`.
      return top && entries.length == 1
          ? entries.single
          : '{ ${entries.join(', ')} }';
    }
    if (node is YamlList) return '[${node.nodes.map(_flow).join(', ')}]';
    // A plain scalar's span in a flow map can include trailing spaces.
    return node.span.text.replaceAll(RegExp(r'\s*\n\s*'), ' ').trim();
  }
}
