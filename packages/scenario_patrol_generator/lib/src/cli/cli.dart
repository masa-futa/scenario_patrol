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
import 'doctor.dart';
import 'ids.dart';
import 'init.dart';
import 'output.dart';
import 'report.dart';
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
  // `test` prints text only: `patrol test` takes over the terminal after
  // it, so it has no `--format`.
  final testGenerate = _GenerateCommand(context)
    ..report = Reporter(OutputFormat.text, context.out, context.err);
  runner
    ..addCommand(_GenerateCommand(context))
    ..addCommand(_ValidateCommand(context))
    ..addCommand(_SchemaCommand(context))
    ..addCommand(_StepsCommand(context))
    ..addCommand(_IdsCommand(context))
    ..addCommand(
      TestCommand(
        root: context.root,
        out: context.out,
        err: context.err,
        messagesLocale: context.messagesLocale,
        report: testGenerate.reportResult,
        // Generates as `generate` does.
        write: testGenerate._write,
        runProcess: runProcess,
      ),
    )
    ..addCommand(InitCommand(context.root, context.out, context.err))
    ..addCommand(
      DoctorCommand(
        context.root,
        context.out,
        messagesLocale: context.messagesLocale,
      ),
    );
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
}

/// A command that reports diagnostics, as text or as one JSON document
/// (`--format`).
abstract class _ReportingCommand extends Command<int> {
  _ReportingCommand(this.context) {
    addFormatOption(argParser);
  }

  final _CliContext context;

  /// This run's reporter, set before [execute].
  late Reporter report;

  Future<int> execute();

  @override
  Future<int> run() async {
    report = Reporter(formatOf(argResults!), context.out, context.err);
    final code = await execute();
    report.finish(name, code);
    return code;
  }

  /// Reports every diagnostic of [result] and a summary. Returns true if
  /// there were none at error level.
  bool reportResult(GenerationResult result) {
    report.files = result.files;
    report.diagnosticsFound(result.diags.sorted, result.messages);
    return result.ok;
  }

  /// Reports the problems found while checking an output plan. Returns true
  /// if there were none at error level.
  bool reportOutput(Diagnostics diags, Messages msg) {
    report.diagnosticsFound(diags.sorted, msg);
    return !diags.hasErrors;
  }

  /// Applies [plan] and sets the result to what it changed. On failure,
  /// reports which file failed (the plan has undone its changes) and
  /// returns false.
  bool apply(OutputPlan plan, Messages msg) {
    try {
      plan.apply();
      report.result = {
        'written': [...plan.written]..sort(),
        'unchanged': [
          for (final path in plan.writes.keys)
            if (!plan.written.contains(path)) path,
        ]..sort(),
        'deleted': [...plan.deleted]..sort(),
      };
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

class _GenerateCommand extends _ReportingCommand {
  _GenerateCommand(super.context) {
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

  @override
  String get name => 'generate';
  @override
  String get description =>
      'Validate the YAML and generate test code and identifier constants.';

  @override
  Future<int> execute() async {
    final check = argResults!.flag('check');
    if (argResults!.flag('watch')) {
      if (check) usageException('--watch and --check cannot be used together.');
      // One JSON document per command does not fit a command that keeps
      // running.
      if (report.json) {
        usageException('--watch prints text only; leave out --format json.');
      }
      return GenerateWatcher(
        root: context.root,
        out: context.out,
        err: context.err,
        options: context.watch,
        generate: () {
          // A reporter per run, so nothing of earlier runs is kept.
          report = Reporter(OutputFormat.text, context.out, context.err);
          final result = runPipeline(
            context.root,
            messagesLocale: context.messagesLocale,
          );
          final ok = reportResult(result) && _write(result) == 0;
          return WatchRun(ok: ok, config: result.config);
        },
      ).run();
    }
    final result = runPipeline(
      context.root,
      messagesLocale: context.messagesLocale,
    );
    if (!reportResult(result)) return 1;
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
    if (!reportOutput(diags, msg)) return 1;
    if (!apply(plan, msg)) return 1;
    report.say(msg.generated(result.tests.length, config.idsDart));
    return 0;
  }

  int _check(GenerationResult result) {
    final config = result.config;
    final msg = result.messages;
    final diags = Diagnostics();
    final missing = <String>[];
    final outdated = <String>[];
    final stale = <String>[];
    final unreadable = <String>[];
    void compare(String path, String expected) {
      final file = File(config.abs(path));
      if (!file.existsSync()) {
        missing.add(path);
        diags.error(msg.checkMissing(path), path: path, hint: msg.checkHint);
        return;
      }
      final String actual;
      try {
        actual = file.readAsStringSync();
      } on FileSystemException {
        unreadable.add(path);
        diags.error(
          msg.checkUnreadable(path),
          path: path,
          hint: msg.checkUnreadableHint,
        );
        return;
      }
      if (actual != expected) {
        outdated.add(path);
        diags.error(msg.checkOutdated(path), path: path, hint: msg.checkHint);
      }
    }

    if (config.commitTests) {
      result.tests.forEach(compare);
      // With no scenario, `generate` keeps old tests on purpose, but a
      // committed test without its YAML must not pass the check.
      final scan = scanOutput(config);
      stale.addAll(
        result.files == 0 ? scan.generated : staleTests(result, scan: scan),
      );
      for (final path in stale) {
        diags.error(msg.checkStale(path), path: path, hint: msg.checkHint);
      }
      // A test that cannot be read might be a stale generated one: the
      // check cannot pass without knowing. Planned tests were compared.
      for (final path in scan.unreadable) {
        if (result.tests.containsKey(path)) continue;
        unreadable.add(path);
        diags.error(
          msg.checkUnreadable(path),
          path: path,
          hint: msg.checkUnreadableHint,
        );
      }
    }
    if (config.commitIds) compare(config.idsDart, result.ids!);
    report.result = {
      'outdated': outdated..sort(),
      'missing': missing..sort(),
      'stale': stale..sort(),
      'unreadable': unreadable..sort(),
    };
    report.diagnosticsFound(diags.sorted, msg, summary: false);
    if (diags.hasErrors) return 1;
    report.say(msg.checkPassed);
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

class _ValidateCommand extends _ReportingCommand {
  _ValidateCommand(super.context);

  @override
  String get name => 'validate';
  @override
  String get description =>
      'Validate the YAML without generating anything (exits 1 on errors).';

  @override
  Future<int> execute() async {
    final result = runPipeline(
      context.root,
      messagesLocale: context.messagesLocale,
    );
    if (!reportResult(result)) return 1;
    report.say(
      result.messages.validated(
        result.files,
        warnings: result.diags.warningCount,
      ),
    );
    return 0;
  }
}

class _SchemaCommand extends _ReportingCommand {
  _SchemaCommand(super.context);

  @override
  String get name => 'schema';
  @override
  String get description =>
      'Write the JSON Schema for editor completion to $schemaPath.';

  @override
  Future<int> execute() async {
    final project = loadProjectSteps(
      context.root,
      messagesLocale: context.messagesLocale,
    );
    final msg = project.messages;
    report.diagnosticsFound(project.diags.sorted, msg, summary: false);
    final schema = project.schema;
    if (schema == null) return 1;
    final plan = OutputPlan(project.config.root);
    plan.writes[schemaPath] = encodeSchema(schema);
    final diags = Diagnostics();
    _checkPlan(plan, diags, msg, project.patrolReadError);
    if (!reportOutput(diags, msg)) return 1;
    if (!apply(plan, msg)) return 1;
    if (project.patrol == null && project.patrolReadError == null) {
      report.note(msg.patrolNotFoundForSchema);
    }
    report.say(msg.schemaWritten(schemaPath));
    return 0;
  }
}

class _StepsCommand extends _ReportingCommand {
  _StepsCommand(super.context);

  @override
  String get name => 'steps';
  @override
  String get description =>
      'List the steps a scenario can use, with their descriptions.';

  @override
  Future<int> execute() async {
    final project = loadProjectSteps(
      context.root,
      messagesLocale: context.messagesLocale,
    );
    final msg = project.messages;
    report.diagnosticsFound(project.diags.sorted, msg, summary: false);
    final dart = project.dart;
    if (dart == null) return 1;
    final custom = dart.steps.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    final presets = dart.presets.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    final flows = project.flows.flows.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    final api = project.patrol;
    final platformNames = api == null ? <String>[] : api.allMethods.toList()
      ..sort();

    /// The platforms a `platform:` method is limited to, or null if it
    /// runs on Android and iOS alone.
    List<String>? only(String n) {
      final mobile = api!.mobile.containsKey(n);
      final on = [
        if (mobile || api.android.containsKey(n)) 'android',
        if (mobile || api.ios.containsKey(n)) 'ios',
        if (api.web.containsKey(n)) 'web',
        if (api.macos.containsKey(n)) 'macos',
      ];
      return mobile && on.length == 2 ? null : on;
    }

    String? platformDescription(String n) =>
        (api!.mobile[n] ??
                api.android[n] ??
                api.ios[n] ??
                api.web[n] ??
                api.macos[n]!)
            .description;

    if (report.json) {
      report.result = {
        'builtIn': [
          for (final step in builtInSteps.values)
            {'name': step.name, 'description': msg.stepDescription(step.name)},
        ],
        'custom': [
          for (final s in custom)
            {
              'name': s.name,
              'description': s.description,
              'parameters': [
                for (final p in s.parameters)
                  {'name': p.name, 'type': p.type, 'required': p.required},
              ],
            },
        ],
        'presets': [
          for (final p in presets)
            {'name': p.name, 'description': p.description},
        ],
        'flows': [
          for (final f in flows)
            {
              'name': f.name,
              'description': f.description,
              'parameters': f.params,
            },
        ],
        'platform': api == null
            ? null
            : {
                'patrolVersion': api.version,
                'methods': [
                  for (final n in platformNames)
                    {
                      'name': n,
                      'description': platformDescription(n),
                      'platforms': only(n),
                    },
                ],
              },
      };
      return 0;
    }

    final out = context.out;
    void row(String name, String? description) =>
        out.writeln('  ${name.padRight(28)} ${description ?? ''}'.trimRight());

    out.writeln(msg.stepsBuiltIn);
    for (final step in builtInSteps.values) {
      row(step.name, msg.stepDescription(step.name));
    }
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
    if (presets.isNotEmpty) {
      out.writeln();
      out.writeln(msg.stepsPresets);
      for (final p in presets) {
        row(p.name, p.description);
      }
    }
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
    if (api != null) {
      out.writeln();
      out.writeln(msg.stepsPlatform(api.version));
      for (final n in platformNames) {
        final platforms = only(n)?.join(' / ');
        final d = platformDescription(n);
        row(
          n,
          platforms == null
              ? d
              : '${msg.schemaPlatformOnly(platforms)}${d == null ? '' : ' $d'}',
        );
      }
    }
    return 0;
  }
}

class _IdsCommand extends _ReportingCommand {
  _IdsCommand(super.context) {
    argParser
      ..addFlag(
        'check',
        negatable: false,
        help:
            'Also look through the app\'s Dart code for the keys it uses, '
            'and warn about identifiers no widget has as its key.',
      )
      ..addMultiOption(
        'dir',
        defaultsTo: ['lib'],
        valueHelp: 'path',
        // A path may hold a comma; repeat the option for more.
        splitCommas: false,
        help:
            'With --check: a directory with the app\'s Dart code, relative '
            'to the project root. Repeat it to search several.',
      )
      ..addFlag(
        'fatal-unused',
        negatable: false,
        help: 'With --check: exit 1 when an identifier is unused (for CI).',
      );
  }

  @override
  String get name => 'ids';
  @override
  String get description =>
      'List the identifier catalog (--check warns about identifiers the '
      'app never uses as a key).';

  @override
  Future<int> execute() async {
    final args = argResults!;
    final check = args.flag('check');
    if (!check) {
      if (args.flag('fatal-unused')) {
        usageException('--fatal-unused needs --check.');
      }
      if (args.wasParsed('dir')) usageException('--dir needs --check.');
    }
    return runIds(
      context.root,
      report,
      context.out,
      messagesLocale: context.messagesLocale,
      options: IdsOptions(
        check: check,
        fatalUnused: args.flag('fatal-unused'),
        dirs: args.multiOption('dir'),
      ),
    );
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
