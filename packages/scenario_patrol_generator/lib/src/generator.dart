import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import 'cli/output.dart' show isInsideProject;
import 'config/config.dart';
import 'emitter/test_emitter.dart';
import 'generated_files.dart';
import 'model/model.dart';
import 'parser/yaml_source.dart';
import 'resolver/dart_discovery.dart';
import 'resolver/flows.dart';
import 'resolver/id_catalog.dart';
import 'resolver/patrol_api.dart';
import 'resolver/scenario_resolver.dart';
import 'resolver/values.dart' show spanOf;
import 'resolver/test_names.dart';
import 'schema/schema.dart';
import 'steps/registry.dart';
import 'validator/diagnostic.dart';
import 'validator/messages.dart';

/// The result of running the pipeline on a project.
class GenerationResult {
  GenerationResult(
    this.config,
    this.diags,
    this.tests,
    this.ids,
    this.files, {
    String Function()? schema,
    this.patrol,
    this.catalog,
  }) : _schema = schema;

  final ScenarioPatrolConfig config;
  final Diagnostics diags;

  /// Generated test files: path relative to the root → content. Empty when
  /// there were errors, except with `runPipeline(partial: true)`.
  final Map<String, String> tests;

  /// Content of `lib/test_ids.g.dart`, or null when there were errors
  /// (with `partial`, errors outside scenario files).
  final String? ids;

  /// Number of scenario files read. A file that could not be read is not
  /// counted (it is an error, so nothing is generated).
  final int files;

  final String Function()? _schema;

  /// Content of [schemaPath], built on first use; null when there were
  /// errors.
  late final String? schema = _schema?.call();

  /// The patrol package the schema lists `platform:` methods from.
  final PatrolApiSource? patrol;

  /// The identifier catalog, with the files whose steps name each
  /// identifier; null when the configuration could not be used.
  final IdCatalog? catalog;

  Messages get messages => config.messages;
  bool get ok => !diags.hasErrors;
}

/// Parse → resolve → validate → emit, for the project at [root].
///
/// If any error is found, nothing is emitted and every error is reported.
///
/// [messagesLocale] overrides `messages.locale` (for tests).
///
/// With [partial], errors that are all in scenario files still give the
/// tests of the scenario files without errors, and the identifier
/// constants; the result is not [GenerationResult.ok] all the same. The
/// build_runner Builder uses it: a step that writes nothing makes
/// build_runner delete the output it wrote before, and keeping the rest of
/// the project's outputs is better than losing them to one typo. Errors
/// anywhere else (the configuration, the catalog, flows, custom steps)
/// still give nothing, as they can affect every file.
GenerationResult runPipeline(
  String root, {
  String? messagesLocale,
  bool partial = false,
}) {
  final diags = Diagnostics();
  final config = ScenarioPatrolConfig.load(
    root,
    diags,
    messagesLocale: messagesLocale,
  );
  if (!config.usable) {
    return GenerationResult(config, diags, const {}, null, 0);
  }
  final msg = config.messages;

  final catalog = IdCatalog.load(config, diags, msg);
  final dart = discoverDart(
    config,
    diags,
    msg,
    builtInSteps: reservedStepNames,
    needLaunch: config.launch == LaunchMode.function,
  );

  final flows = _loadFlows(config, diags, msg);
  final patrol = PatrolApiSource.forProject(root);
  final resolver = ScenarioResolver(
    config: config,
    catalog: catalog,
    dart: dart,
    diags: diags,
    msg: msg,
    patrol: patrol,
    testNames: AndroidTestNames.forProject(root),
    flows: flows,
  );
  // A mistyped directory must not look like "no scenarios", which would let
  // `generate` delete every generated test.
  if (!Directory(config.abs(config.scenarios)).existsSync()) {
    diags.error(
      msg.scenariosDirMissing(config.scenarios),
      path: configFileName,
    );
  }
  // Generated tests are looked for, read and deleted under the output
  // directory, and custom steps are looked for next to it, so it must not
  // lead out of the project through a link. Nothing under it is read if it
  // does (see generatedTests and discoverDart); the rest is still checked.
  if (!isInsideProject(config.root, config.abs(config.output))) {
    diags.error(msg.outputOutsideProject(config.output), path: configFileName);
  }
  // Only names: validation must not fail on reading the output.
  for (final copy in scanOutput(config, read: false).leftoverCopies) {
    diags.warning(
      msg.leftoverCopy(copy),
      path: copy,
      hint: msg.leftoverCopyHint(_originalOf(copy)),
    );
  }
  final paths = scenarioFiles(config);
  if (paths.isEmpty) {
    diags.warning(msg.noScenarios(config.scenarios), path: config.scenarios);
    // Kept on purpose (see staleTests), but say so: `generate --check` would
    // otherwise pass while they are still run.
    final leftover = generatedTests(config);
    if (leftover.isNotEmpty) {
      diags.warning(
        msg.leftoverTests(leftover.length, config.output),
        path: config.output,
      );
    }
  }
  // `login.yaml` and `login.yml` would both become `login_test.dart`.
  final outputs = <String, String>{};
  for (final path in paths) {
    final output = testPathFor(config, path);
    final other = outputs[output];
    if (other != null) {
      diags.error(msg.duplicateOutput(output, other), path: path);
    } else {
      outputs[output] = path;
    }
  }

  // The identifier constants must not land on a test file either.
  if (outputs[config.idsDart] case final other?) {
    diags.error(
      msg.idsDartCollides(config.idsDart, other),
      path: configFileName,
    );
  }

  // Errors found so far are in shared input (the configuration, the
  // catalog, flows, custom steps), even when a file of theirs sits among
  // the scenarios: a partial result must not be built on them.
  final sharedErrors = diags.hasErrors;
  final files = <ScenarioFile>[];
  // Files that could be read; one that cannot is reported and not counted.
  var read = 0;
  for (final path in paths) {
    final String content;
    try {
      content = File(config.abs(path)).readAsStringSync();
    } on FileSystemException catch (e) {
      diags.error(
        msg.scenarioUnreadable(path, e.osError?.message ?? e.message),
        path: path,
        hint: msg.unreadableFileHint,
      );
      continue;
    }
    read++;
    final source = parseYaml(path, content, diags, msg);
    final file = resolver.resolve(source);
    if (file != null) files.add(file);
  }
  // A flow's steps are checked against the scenarios that include it, so a
  // flow nothing includes is not checked at all.
  for (final flow in flows.flows.values) {
    if (resolver.includedFlows.contains(flow.name)) continue;
    diags.warning(
      msg.flowNotIncluded(flow.name),
      span: spanOf((flow.source.root! as YamlMap).nodes['flow']!),
    );
  }

  if (diags.hasErrors) {
    final inError = {
      for (final d in diags.all)
        if (d.severity == Severity.error) d.file,
    };
    if (!partial || sharedErrors || !paths.toSet().containsAll(inError)) {
      return GenerationResult(
        config,
        diags,
        const {},
        null,
        read,
        catalog: catalog,
      );
    }
    return GenerationResult(
      config,
      diags,
      {
        for (final file in files)
          if (!inError.contains(file.path))
            testPathFor(config, file.path): emitTestFile(
              file,
              config,
              dart.launch,
            ),
      },
      emitTestIds(catalog),
      read,
      catalog: catalog,
    );
  }
  final tests = {
    for (final file in files)
      testPathFor(config, file.path): emitTestFile(file, config, dart.launch),
  };
  return GenerationResult(
    config,
    diags,
    tests,
    emitTestIds(catalog),
    read,
    // Built only when `generate` writes it: validate and --check never read
    // the patrol source for it.
    schema: () => encodeSchema(
      SchemaBuilder(
        catalog: catalog,
        dart: dart,
        patrol: patrol.api,
        msg: msg,
        flows: flows,
      ).build(),
    ),
    patrol: patrol,
    catalog: catalog,
  );
}

/// What the `schema` and `steps` commands need: the catalog, custom steps
/// and the patrol API, without reading any scenario.
class ProjectSteps {
  ProjectSteps(
    this.config,
    this.diags,
    this.catalog,
    this.dart,
    this.patrol, {
    this.patrolReadError,
    FlowLibrary? flows,
  }) : flows = flows ?? FlowLibrary.empty();
  final ScenarioPatrolConfig config;
  final Diagnostics diags;
  final IdCatalog? catalog;
  final DartDiscovery? dart;
  final PatrolApi? patrol;

  /// The project's flows, for `include`.
  final FlowLibrary flows;

  /// Why [patrol] is null although the package was found.
  final FileSystemException? patrolReadError;

  Messages get messages => config.messages;

  /// Null when the config file is unusable.
  Json? get schema => catalog == null || dart == null
      ? null
      : SchemaBuilder(
          catalog: catalog!,
          dart: dart!,
          patrol: patrol,
          msg: messages,
          flows: flows,
        ).build();
}

/// Loads what the schema is made of. Problems in the catalog or in custom
/// steps are reported but do not stop it: completion helps fix them.
ProjectSteps loadProjectSteps(String root, {String? messagesLocale}) {
  final diags = Diagnostics();
  final config = ScenarioPatrolConfig.load(
    root,
    diags,
    messagesLocale: messagesLocale,
  );
  if (!config.usable) return ProjectSteps(config, diags, null, null, null);
  final msg = config.messages;
  final catalog = IdCatalog.load(config, diags, msg);
  final dart = discoverDart(
    config,
    diags,
    msg,
    builtInSteps: reservedStepNames,
    needLaunch: config.launch == LaunchMode.function,
  );
  final flows = _loadFlows(config, diags, msg);
  final patrol = PatrolApiSource.forProject(root);
  return ProjectSteps(
    config,
    diags,
    catalog,
    dart,
    patrol.api,
    patrolReadError: patrol.readError,
    flows: flows,
  );
}

/// Reads the flows. They cannot share the scenarios' directory: every file
/// there is read as a scenario.
FlowLibrary _loadFlows(
  ScenarioPatrolConfig config,
  Diagnostics diags,
  Messages msg,
) {
  if (config.flows == config.scenarios) {
    diags.error(msg.flowsDirIsScenarios(config.flows), path: configFileName);
  }
  return FlowLibrary.load(config, diags, msg);
}

/// Scenario files: YAML files under `paths.scenarios`, relative to the root
/// and sorted, except flow files when `paths.flows` is inside it. (When
/// `paths.scenarios` is inside `paths.flows` instead, the flows leave the
/// scenarios out; see flowFiles.)
List<String> scenarioFiles(ScenarioPatrolConfig config) {
  final dir = Directory(config.abs(config.scenarios));
  if (!dir.existsSync()) return const [];
  final flows = p.posix.isWithin(config.scenarios, config.flows)
      ? config.flows
      : null;
  return [
    for (final entity in dir.listSync(recursive: true))
      if (entity is File && RegExp(r'\.ya?ml$').hasMatch(entity.path))
        if (p.relative(entity.path, from: config.root).replaceAll(r'\', '/')
            case final path
            when flows == null || !p.posix.isWithin(flows, path))
          path,
  ]..sort();
}

/// Files under the output directory that a previous run generated but this
/// run did not (their YAML was deleted or renamed).
///
/// Nothing is stale when no scenario file was read: deleting every generated
/// test should take an explicit action, not an empty directory.
///
/// Pass [scan] to decide from the same look at the output directory as the
/// rest of the run, so that nothing falls between two looks.
List<String> staleTests(GenerationResult result, {OutputScan? scan}) {
  if (result.files == 0) return const [];
  return [
    for (final path in (scan ?? scanOutput(result.config)).generated)
      if (!result.tests.containsKey(path)) path,
  ];
}

/// Generated `_test.dart` files under the output directory, except the
/// identifier constants, which are never a test even if named like one.
List<String> generatedTests(ScenarioPatrolConfig config) =>
    scanOutput(config).generated;

/// What the output directory holds that matters to `generate` and
/// `generate --check`.
class OutputScan {
  OutputScan(this.generated, this.unreadable, this.leftoverCopies);

  /// `_test.dart` files that start with the generated header.
  final List<String> generated;

  /// `_test.dart` files that cannot be read, so it is not known whether
  /// they are generated (#29).
  final List<String> unreadable;

  /// Stale tests that a run moved aside (`.<name>.scenario_patrol-undo`)
  /// and never removed, because it was stopped before it finished (#29).
  final List<String> leftoverCopies;
}

/// The file a copy moved aside was: `dir/.<name>.scenario_patrol-undo1`
/// was `dir/<name>`.
String _originalOf(String copy) {
  final name = p.posix
      .basename(copy)
      .substring(1)
      .replaceFirst(RegExp(r'\.scenario_patrol-undo\d*$'), '');
  return p.posix.join(p.posix.dirname(copy), name);
}

final _asideName = RegExp(r'^\..+\.scenario_patrol-undo\d*$');

/// Looks through the output directory without following links: a stale
/// test is deleted, and a link could lead outside the project.
///
/// With [read] false, only names are looked at: `generated` and
/// `unreadable` stay empty, and only [OutputScan.leftoverCopies] is filled.
/// A directory that cannot be listed counts as unreadable instead of
/// stopping the run.
OutputScan scanOutput(ScenarioPatrolConfig config, {bool read = true}) {
  final generated = <String>[];
  final unreadable = <String>[];
  final copies = <String>[];
  final root = Directory(config.abs(config.output));
  // `runPipeline` reports an output directory outside the project.
  if (!root.existsSync() || !isInsideProject(config.root, root.path)) {
    return OutputScan(generated, unreadable, copies);
  }
  String relative(FileSystemEntity e) =>
      p.relative(e.path, from: config.root).replaceAll(r'\', '/');

  void walk(Directory dir) {
    final List<FileSystemEntity> entries;
    try {
      entries = dir.listSync(followLinks: false);
    } on FileSystemException {
      if (read) unreadable.add(relative(dir));
      return;
    }
    for (final entity in entries) {
      if (entity is Directory) {
        walk(entity);
        continue;
      }
      if (entity is! File) continue;
      if (_asideName.hasMatch(p.basename(entity.path))) {
        copies.add(relative(entity));
        continue;
      }
      if (!read || !entity.path.endsWith('_test.dart')) continue;
      final path = relative(entity);
      if (path == config.idsDart) continue;
      // A file that cannot be read cannot be shown to be generated, so
      // `generate` leaves it alone like a hand-written one.
      try {
        if (entity.readAsStringSync().startsWith(generatedMarker)) {
          generated.add(path);
        }
      } on FileSystemException {
        unreadable.add(path);
      }
    }
  }

  walk(root);
  return OutputScan(generated..sort(), unreadable..sort(), copies..sort());
}
