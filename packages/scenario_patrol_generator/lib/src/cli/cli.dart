import 'dart:io';

import 'package:args/command_runner.dart';

import '../emitter/test_emitter.dart';
import '../generator.dart';
import '../schema/schema.dart';
import '../steps/registry.dart';
import '../validator/diagnostic.dart';
import '../version.dart';
import 'init.dart';

/// Exit codes: 0 success, 1 validation errors or a failed check, 64 usage.
///
/// [messagesLocale] overrides `messages.locale` (for tests).
Future<int> runCli(
  List<String> args, {
  String? root,
  IOSink? out,
  IOSink? err,
  String? messagesLocale,
}) async {
  final runner = CommandRunner<int>(
    'scenario_patrol',
    'Generates Patrol E2E tests from YAML scenarios. ($generatorVersion)',
  );
  final context = _CliContext(
    root: root ?? Directory.current.path,
    out: out ?? stdout,
    err: err ?? stderr,
    messagesLocale: messagesLocale,
  );
  runner
    ..addCommand(_GenerateCommand(context))
    ..addCommand(_ValidateCommand(context))
    ..addCommand(_SchemaCommand(context))
    ..addCommand(_StepsCommand(context))
    ..addCommand(InitCommand(context.root, context.out));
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
  });
  final String root;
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
  }

  final _CliContext context;

  @override
  String get name => 'generate';
  @override
  String get description =>
      'Validate the YAML and generate test code and identifier constants.';

  @override
  Future<int> run() async {
    final result = runPipeline(
      context.root,
      messagesLocale: context.messagesLocale,
    );
    if (!context.report(result)) return 1;
    return argResults!.flag('check') ? _check(result) : _write(result);
  }

  int _write(GenerationResult result) {
    final config = result.config;
    // Only files the generator wrote may be replaced: refuse before writing
    // anything if a planned output is a hand-written file.
    final foreign = [
      for (final path in [...result.tests.keys, config.idsDart])
        if (_isForeign(config.abs(path))) path,
    ];
    if (foreign.isNotEmpty) {
      final msg = result.messages;
      for (final path in foreign) {
        context.err.writeln(
          formatDiagnostic(
            Diagnostic(Severity.error, msg.notGeneratedFile(path), path: path),
            didYouMean: msg.didYouMean,
          ),
        );
      }
      context.err.writeln(msg.summary(foreign.length, 0));
      return 1;
    }
    for (final MapEntry(:key, :value) in result.tests.entries) {
      _writeFile(config.abs(key), value);
    }
    for (final stale in staleTests(result)) {
      File(config.abs(stale)).deleteSync();
    }
    _writeFile(config.abs(config.idsDart), result.ids!);
    // Derived from the catalog, custom steps and patrol, for completion.
    _writeFile(config.abs(schemaPath), result.schema!);
    context.out.writeln(
      result.messages.generated(result.tests.length, config.idsDart),
    );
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
      } else if (file.readAsStringSync() != expected) {
        diags.error(msg.checkOutdated(path), path: path, hint: msg.checkHint);
      }
    }

    if (config.commitTests) {
      result.tests.forEach(compare);
      // With no scenario, `generate` keeps old tests on purpose, but a
      // committed test without its YAML must not pass the check.
      final stale = result.files == 0
          ? generatedTests(config)
          : staleTests(result);
      for (final path in stale) {
        diags.error(msg.checkStale(path), path: path, hint: msg.checkHint);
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

  static bool _isForeign(String path) {
    final file = File(path);
    if (!file.existsSync()) return false;
    final content = file.readAsStringSync();
    return content.isNotEmpty && !content.startsWith(generatedMarker);
  }

  void _writeFile(String path, String content) {
    final file = File(path);
    if (file.existsSync() && file.readAsStringSync() == content) return;
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(content);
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
    context.out.writeln(result.messages.validated(result.files));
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
    final file = File(project.config.abs(schemaPath));
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(encodeSchema(schema));
    if (project.patrol == null) {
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
