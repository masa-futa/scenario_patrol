import 'dart:io';

import 'package:args/command_runner.dart';

import '../emitter/test_emitter.dart';
import '../generator.dart';
import '../validator/diagnostic.dart';
import '../version.dart';
import 'init.dart';

/// Exit codes: 0 success, 1 validation errors or a failed check, 64 usage.
Future<int> runCli(
  List<String> args, {
  String? root,
  IOSink? out,
  IOSink? err,
}) async {
  final runner = CommandRunner<int>(
    'scenario_patrol',
    'Generates Patrol E2E tests from YAML scenarios. ($generatorVersion)',
  );
  final context = _CliContext(
    root: root ?? Directory.current.path,
    out: out ?? stdout,
    err: err ?? stderr,
  );
  runner
    ..addCommand(_GenerateCommand(context))
    ..addCommand(_ValidateCommand(context))
    ..addCommand(InitCommand(context.root, context.out));
  try {
    return await runner.run(args) ?? 0;
  } on UsageException catch (e) {
    context.err.writeln(e);
    return 64;
  }
}

class _CliContext {
  _CliContext({required this.root, required this.out, required this.err});
  final String root;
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
    final result = runPipeline(context.root);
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
    final result = runPipeline(context.root);
    if (!context.report(result)) return 1;
    context.out.writeln(result.messages.validated(result.files));
    return 0;
  }
}
