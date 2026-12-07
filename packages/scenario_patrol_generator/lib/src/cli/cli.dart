import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../emitter/test_emitter.dart';
import '../generator.dart';
import '../schema/schema.dart';
import '../steps/registry.dart';
import '../validator/diagnostic.dart';
import '../version.dart';
import '../resolver/patrol_api.dart';
import '../validator/messages.dart';
import 'init.dart';
import 'output.dart';
import 'test_command.dart';
import 'watch.dart';

/// Exit codes: 0 success, 1 validation errors or a failed check, 64 usage;
/// `test` ends with the exit code of `patrol test` once it runs.
///
/// [messagesLocale] overrides `messages.locale`, [runProcess] starts
/// `patrol test`, and [watch] says how `generate --watch` stops (for
/// tests).
Future<int> runCli(
  List<String> args, {
  String? root,
  IOSink? out,
  IOSink? err,
  String? messagesLocale,
  WatchOptions watch = const WatchOptions(),
  ProcessRunner runProcess = runInheritingStdio,
}) async {
  // `scenario_patrol steps | head` closes the pipe before the output ends.
  // Writing on then fails with "Broken pipe", which would end the command
  // with an unhandled exception; the reader wants no more output, so the
  // rest is dropped instead.
  if (out == null) _ignoreBrokenPipe(stdout);
  if (err == null) _ignoreBrokenPipe(stderr);
  final runner = CommandRunner<int>(
    'scenario_patrol',
    'Generates Patrol E2E tests from YAML scenarios. ($generatorVersion)',
  );
  final context = _CliContext(
    root: root ?? Directory.current.path,
    out: out ?? stdout,
    err: err ?? stderr,
    messagesLocale: messagesLocale,
    watch: watch,
  );
  runner
    ..addCommand(_GenerateCommand(context))
    ..addCommand(_ValidateCommand(context))
    ..addCommand(_SchemaCommand(context))
    ..addCommand(_StepsCommand(context))
    ..addCommand(
      TestCommand(
        root: context.root,
        out: context.out,
        err: context.err,
        messagesLocale: context.messagesLocale,
        report: context.report,
        // Generates as `generate` does.
        write: _GenerateCommand(context)._write,
        runProcess: runProcess,
      ),
    )
    ..addCommand(InitCommand(context.root, context.out, context.err));
  try {
    return await runner.run(args) ?? 0;
  } on UsageException catch (e) {
    context.err.writeln(e);
    return 64;
  }
}

class _CliContext {
  _CliContext({
    required this.root,
    required this.out,
    required this.err,
    this.messagesLocale,
    this.watch = const WatchOptions(),
  });
  final String root;
  final WatchOptions watch;
  final String? messagesLocale;
  final IOSink out;
  final IOSink err;

  /// Prints every diagnostic and a summary. Returns true if there were none
  /// at error level.
  bool report(GenerationResult result) {
    final msg = result.messages;
    for (final d in result.diags.sorted) {
      err.writeln(formatDiagnostic(d, didYouMean: msg.didYouMean));
    }
    if (result.diags.all.isNotEmpty) {
      err.writeln(
        msg.summary(result.diags.errorCount, result.diags.warningCount),
      );
    }
    return result.ok;
  }

  /// Prints the problems found while checking an output plan. Returns true
  /// if there were none at error level.
  bool reportOutput(Diagnostics diags, Messages msg) {
    for (final d in diags.sorted) {
      err.writeln(formatDiagnostic(d, didYouMean: msg.didYouMean));
    }
    if (diags.all.isNotEmpty) {
      err.writeln(msg.summary(diags.errorCount, diags.warningCount));
    }
    return !diags.hasErrors;
  }

  /// Applies [plan]. On failure, prints which file failed (the plan has
  /// undone its changes) and returns false.
  bool apply(OutputPlan plan, Messages msg) {
    try {
      plan.apply();
      if (plan.leftAside.isNotEmpty) {
        final diags = Diagnostics();
        for (final aside in plan.leftAside) {
          final path = p.relative(aside, from: plan.root).replaceAll(r'\', '/');
          diags.warning(msg.asideNotDeleted(path), path: path);
        }
        reportOutput(diags, msg);
      }
      return true;
    } on OutputFailure catch (e) {
      reportOutput(
        Diagnostics()..error(
          msg.outputFailed(e.path, e.reason),
          path: e.path,
          hint: e.notRestored.isEmpty
              ? msg.outputRestored
              : msg.outputNotRestored(e.notRestored.join(', ')),
        ),
        msg,
      );
      return false;
    }
  }
}

class _GenerateCommand extends Command<int> {
  _GenerateCommand(this.context) {
    argParser.addFlag(
      'check',
      negatable: false,
      help:
          'Write nothing; exit 1 if committed generated files differ from '
          'what the YAML would generate.',
    );
    argParser.addFlag(
      'watch',
      negatable: false,
      help:
          'Keep running and generate again whenever a scenario, flow, the '
          'identifier catalog, a custom step or scenario_patrol.yaml '
          'changes. Stop with Ctrl+C.',
    );
  }

  final _CliContext context;

  @override
  String get name => 'generate';
  @override
  String get description =>
      'Validate the YAML and generate test code and identifier constants.';

  @override
  Future<int> run() async {
    final check = argResults!.flag('check');
    if (argResults!.flag('watch')) {
      if (check) usageException('--watch and --check cannot be used together.');
      return GenerateWatcher(
        root: context.root,
        out: context.out,
        err: context.err,
        options: context.watch,
        generate: () {
          final result = runPipeline(
            context.root,
            messagesLocale: context.messagesLocale,
          );
          final ok = context.report(result) && _write(result) == 0;
          return WatchRun(ok: ok, config: result.config);
        },
      ).run();
    }
    final result = runPipeline(
      context.root,
      messagesLocale: context.messagesLocale,
    );
    if (!context.report(result)) return 1;
    return check ? _check(result) : _write(result);
  }

  int _write(GenerationResult result) {
    final config = result.config;
    final msg = result.messages;
    // Everything is built before anything is written, so that a failure
    // leaves the project as it was.
    final plan = OutputPlan(config.root);
    plan.writes.addAll(result.tests);
    plan.writes[config.idsDart] = result.ids!;
    // Derived from the catalog, custom steps and patrol, for completion.
    plan.writes[schemaPath] = result.schema!;
    // One look at the output directory, for what to delete and for what
    // could not be read (#29).
    final scan = scanOutput(config);
    plan.deletes.addAll(staleTests(result, scan: scan));

    final diags = Diagnostics();
    _checkPlan(
      plan,
      diags,
      msg,
      result.patrol?.readError,
      marked: [...result.tests.keys, config.idsDart],
    );
    // What could not be read may hold stale tests that stay and still run
    // (#29); planned tests are written over, or fail to be.
    for (final path in scan.unreadable) {
      if (result.tests.containsKey(path)) continue;
      diags.warning(
        msg.outputUnreadable(path),
        path: path,
        hint: msg.outputUnreadableHint,
      );
    }
    if (!context.reportOutput(diags, msg)) return 1;
    if (!context.apply(plan, msg)) return 1;
    context.out.writeln(msg.generated(result.tests.length, config.idsDart));
    return 0;
  }

  int _check(GenerationResult result) {
    final config = result.config;
    final msg = result.messages;
    final diags = Diagnostics();
    void compare(String path, String expected) {
      final file = File(config.abs(path));
      if (!file.existsSync()) {
        diags.error(msg.checkMissing(path), path: path, hint: msg.checkHint);
        return;
      }
      final String actual;
      try {
        actual = file.readAsStringSync();
      } on FileSystemException {
        diags.error(
          msg.checkUnreadable(path),
          path: path,
          hint: msg.checkUnreadableHint,
        );
        return;
      }
      if (actual != expected) {
        diags.error(msg.checkOutdated(path), path: path, hint: msg.checkHint);
      }
    }

    if (config.commitTests) {
      result.tests.forEach(compare);
      // With no scenario, `generate` keeps old tests on purpose, but a
      // committed test without its YAML must not pass the check.
      final scan = scanOutput(config);
      final stale = result.files == 0
          ? scan.generated
          : staleTests(result, scan: scan);
      for (final path in stale) {
        diags.error(msg.checkStale(path), path: path, hint: msg.checkHint);
      }
      // A test that cannot be read might be a stale generated one: the
      // check cannot pass without knowing. Planned tests were compared.
      for (final path in scan.unreadable) {
        if (result.tests.containsKey(path)) continue;
        diags.error(
          msg.checkUnreadable(path),
          path: path,
          hint: msg.checkUnreadableHint,
        );
      }
    }
    if (config.commitIds) compare(config.idsDart, result.ids!);
    for (final d in diags.sorted) {
      context.err.writeln(formatDiagnostic(d, didYouMean: msg.didYouMean));
    }
    if (diags.hasErrors) return 1;
    context.out.writeln(msg.checkPassed);
    return 0;
  }
}

/// Checks a plan that writes [schemaPath]: every planned path must stay in
/// the project, the files in [marked] and at [schemaPath] must be ones
/// scenario_patrol wrote, and no two changes may land on the same file.
/// A patrol package that could not be read is a warning: the schema is
/// still useful without the `platform:` methods.
void _checkPlan(
  OutputPlan plan,
  Diagnostics diags,
  Messages msg,
  FileSystemException? patrolReadError, {
  List<String> marked = const [],
}) {
  // A path outside the project is not even read: a link could point the
  // read anywhere.
  final outside = plan.outside;
  bool readable(String path) => !outside.contains(path);

  // Only files the generator wrote may be replaced: refuse before writing
  // anything if a planned output is a hand-written file. Tests and the
  // identifier constants carry a header; the schema is known by its title.
  void own(String path, bool Function(String content) generated) {
    if (!readable(path)) return;
    try {
      final file = File(plan.abs(path));
      final content = file.existsSync() ? file.readAsStringSync() : '';
      if (content.isNotEmpty && !generated(content)) {
        diags.error(msg.notGeneratedFile(path), path: path);
      }
    } on FileSystemException catch (e) {
      diags.error(msg.outputFailed(path, _reason(e)), path: path);
    }
  }

  for (final path in marked) {
    own(path, (content) => content.startsWith(generatedMarker));
  }
  own(schemaPath, isGeneratedSchema);
  for (final path in outside) {
    diags.error(msg.outputOutsideProject(path), path: path);
  }
  for (final (path, other) in plan.sameFile) {
    diags.error(msg.outputSameFile(path, other), path: path);
  }
  if (patrolReadError != null) {
    diags.warning(
      msg.patrolUnreadableForSchema(
        patrolReadError.pathText,
        patrolReadError.reasonText,
      ),
      path: schemaPath,
    );
  }
}

class _ValidateCommand extends Command<int> {
  _ValidateCommand(this.context);
  final _CliContext context;

  @override
  String get name => 'validate';
  @override
  String get description =>
      'Validate the YAML without generating anything (exits 1 on errors).';

  @override
  Future<int> run() async {
    final result = runPipeline(
      context.root,
      messagesLocale: context.messagesLocale,
    );
    if (!context.report(result)) return 1;
    context.out.writeln(
      result.messages.validated(
        result.files,
        warnings: result.diags.warningCount,
      ),
    );
    return 0;
  }
}

class _SchemaCommand extends Command<int> {
  _SchemaCommand(this.context);
  final _CliContext context;

  @override
  String get name => 'schema';
  @override
  String get description =>
      'Write the JSON Schema for editor completion to $schemaPath.';

  @override
  Future<int> run() async {
    final project = loadProjectSteps(
      context.root,
      messagesLocale: context.messagesLocale,
    );
    final msg = project.messages;
    for (final d in project.diags.sorted) {
      context.err.writeln(formatDiagnostic(d, didYouMean: msg.didYouMean));
    }
    final schema = project.schema;
    if (schema == null) return 1;
    final plan = OutputPlan(project.config.root);
    plan.writes[schemaPath] = encodeSchema(schema);
    final diags = Diagnostics();
    _checkPlan(plan, diags, msg, project.patrolReadError);
    if (!context.reportOutput(diags, msg)) return 1;
    if (!context.apply(plan, msg)) return 1;
    if (project.patrol == null && project.patrolReadError == null) {
      context.err.writeln(msg.patrolNotFoundForSchema);
    }
    context.out.writeln(msg.schemaWritten(schemaPath));
    return 0;
  }
}

class _StepsCommand extends Command<int> {
  _StepsCommand(this.context);
  final _CliContext context;

  @override
  String get name => 'steps';
  @override
  String get description =>
      'List the steps a scenario can use, with their descriptions.';

  @override
  Future<int> run() async {
    final project = loadProjectSteps(
      context.root,
      messagesLocale: context.messagesLocale,
    );
    final msg = project.messages;
    for (final d in project.diags.sorted) {
      context.err.writeln(formatDiagnostic(d, didYouMean: msg.didYouMean));
    }
    if (project.dart == null) return 1;
    final out = context.out;
    void row(String name, String? description) =>
        out.writeln('  ${name.padRight(28)} ${description ?? ''}'.trimRight());

    out.writeln(msg.stepsBuiltIn);
    for (final step in builtInSteps.values) {
      row(step.name, msg.stepDescription(step.name));
    }
    final custom = project.dart!.steps.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    if (custom.isNotEmpty) {
      out.writeln();
      out.writeln(msg.stepsCustom);
      for (final s in custom) {
        final params = s.parameters
            .map((p) => '${p.name}${p.required ? '' : '?'}: ${p.type}')
            .join(', ');
        row(params.isEmpty ? s.name : '${s.name} ($params)', s.description);
      }
    }
    final presets = project.dart!.presets.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    if (presets.isNotEmpty) {
      out.writeln();
      out.writeln(msg.stepsPresets);
      for (final p in presets) {
        row(p.name, p.description);
      }
    }
    final flows = project.flows.flows.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    if (flows.isNotEmpty) {
      out.writeln();
      out.writeln(msg.stepsFlows);
      for (final f in flows) {
        row(
          f.params.isEmpty ? f.name : '${f.name} (${f.params.join(', ')})',
          f.description,
        );
      }
    }
    final api = project.patrol;
    if (api != null) {
      out.writeln();
      out.writeln(msg.stepsPlatform(api.version));
      final names = api.allMethods.toList()..sort();
      for (final n in names) {
        final only = api.mobile.containsKey(n)
            ? null
            : [
                if (api.android.containsKey(n)) 'android',
                if (api.ios.containsKey(n)) 'ios',
              ].join(' / ');
        final m = api.mobile[n] ?? api.android[n] ?? api.ios[n]!;
        final d = m.description;
        row(
          n,
          only == null
              ? d
              : '${msg.schemaPlatformOnly(only)}${d == null ? '' : ' $d'}',
        );
      }
    }
    return 0;
  }
}

String _reason(FileSystemException e) => e.osError?.message ?? e.message;

/// Lets writes to [sink] after the reader closed the pipe be dropped. Other
/// errors stay unhandled, as before.
void _ignoreBrokenPipe(IOSink sink) {
  sink.done.catchError((Object error, StackTrace stack) {
    // EPIPE: 32 on Linux and macOS; ERROR_BROKEN_PIPE (109) or
    // ERROR_NO_DATA (232) on Windows.
    if (error is FileSystemException &&
        const [32, 109, 232].contains(error.osError?.errorCode)) {
      return;
    }
    Error.throwWithStackTrace(error, stack);
  });
}
