import 'dart:io';

import 'package:args/args.dart';
import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../emitter/test_emitter.dart';
import '../generator.dart';
import '../validator/diagnostic.dart';
import '../validator/messages.dart';

/// Starts [executable] with [arguments] in [workingDirectory] and returns its
/// exit code. Its output goes straight to the terminal.
///
/// Throws a [ProcessException] when [executable] cannot be started, such as
/// when it is not installed.
typedef ProcessRunner =
    Future<int> Function(
      String executable,
      List<String> arguments, {
      required String workingDirectory,
    });

/// The executable the `test` command runs.
const patrolExecutable = 'patrol';

/// Runs a process with the terminal's stdin, stdout and stderr, so patrol's
/// output (colors, progress) shows as when it is run by hand.
Future<int> runInheritingStdio(
  String executable,
  List<String> arguments, {
  required String workingDirectory,
}) async {
  // On Windows, pub installs `patrol` as `patrol.bat`, which only a shell
  // finds.
  final windows = Platform.isWindows;
  final process = await Process.start(
    executable,
    arguments,
    workingDirectory: workingDirectory,
    mode: ProcessStartMode.inheritStdio,
    runInShell: windows,
  );
  final code = await process.exitCode;
  // cmd.exe: "is not recognized as an internal or external command".
  if (windows && code == 9009) {
    throw ProcessException(executable, arguments, 'not found', code);
  }
  return code;
}

/// [arguments] as shown in the log: the values of `--dart-define`, which
/// often carry secrets, are replaced with `***` (the names stay).
List<String> redactDartDefines(List<String> arguments) {
  String redact(String define) {
    final i = define.indexOf('=');
    return i < 0 ? define : '${define.substring(0, i)}=***';
  }

  return [
    for (var i = 0; i < arguments.length; i++)
      if (arguments[i].startsWith('--dart-define='))
        '--dart-define=${redact(arguments[i].substring('--dart-define='.length))}'
      else if (i > 0 && arguments[i - 1] == '--dart-define')
        redact(arguments[i])
      else
        arguments[i],
  ];
}

/// The arguments of `test`: scenario files and folders, then what goes to
/// `patrol test`.
class TestArguments {
  TestArguments(this.paths, this.forwarded);

  /// Splits [args]: arguments before the first one that starts with `-` are
  /// scenario files or folders, and everything from there goes to
  /// `patrol test` unchanged. A `--` also ends the paths and is itself
  /// dropped.
  factory TestArguments.parse(List<String> args) {
    final paths = <String>[];
    for (var i = 0; i < args.length; i++) {
      final arg = args[i];
      if (arg == '--') return TestArguments(paths, args.sublist(i + 1));
      if (arg.startsWith('-')) return TestArguments(paths, args.sublist(i));
      paths.add(arg);
    }
    return TestArguments(paths, const []);
  }

  final List<String> paths;
  final List<String> forwarded;

  /// Whether the arguments for patrol already choose the tests to run.
  bool get forwardsTarget => forwarded.any(
    (a) =>
        a == '-t' ||
        a == '--target' ||
        a.startsWith('--target=') ||
        (a.startsWith('-t') && !a.startsWith('--')),
  );
}

/// `test`: validates and generates, then runs `patrol test` on the generated
/// tests of the scenarios named (all of them by default).
class TestCommand extends Command<int> {
  TestCommand({
    required this.root,
    required this.out,
    required this.err,
    required this.messagesLocale,
    required this.report,
    required this.write,
    required this.runProcess,
  });

  final String root;
  final IOSink out;
  final IOSink err;
  final String? messagesLocale;

  /// Prints the diagnostics of a run; true if there was no error.
  final bool Function(GenerationResult result) report;

  /// Writes the generated files as `generate` does; returns its exit code.
  final int Function(GenerationResult result) write;

  final ProcessRunner runProcess;

  // Options are patrol's: none is parsed here.
  @override
  final ArgParser argParser = ArgParser.allowAnything();

  @override
  String get name => 'test';
  @override
  String get description =>
      'Validate and generate, then run patrol test on the generated tests '
      '(of the scenario files or folders given; all by default).';
  @override
  String get invocation =>
      'scenario_patrol test [scenario files or folders] [patrol test arguments]';
  @override
  String get usageFooter =>
      '\nScenario files and folders come first. From the first argument that '
      'starts with "-" (or after "--"), every argument goes to patrol test '
      'unchanged, such as --flavor, --dart-define, --tags or --device. '
      'Run "patrol test --help" for them.\n'
      'Each scenario file runs as its generated test, '
      'e2e/scenarios/a/login.yaml as patrol_test/generated/a/login_test.dart '
      '(following paths.scenarios and paths.output).';

  @override
  Future<int> run() async {
    final rest = argResults!.rest;
    if (rest.isNotEmpty && (rest.first == '-h' || rest.first == '--help')) {
      out.writeln(usage);
      return 0;
    }
    final args = TestArguments.parse(rest);
    final result = runPipeline(root, messagesLocale: messagesLocale);
    if (!report(result)) return 1;
    final msg = result.messages;

    final diags = Diagnostics();
    final targets = args.paths.isEmpty
        // With --target, patrol is told what to run; otherwise only the
        // generated tests run, not hand-written ones next to them.
        ? (args.forwardsTarget ? <String>[] : result.tests.keys.toList())
        : _targets(result, args.paths, diags, msg);
    for (final d in diags.sorted) {
      err.writeln(formatDiagnostic(d, didYouMean: msg.didYouMean));
    }
    if (diags.hasErrors) return 64;
    if (targets.isEmpty && !args.forwardsTarget) {
      err.writeln(msg.testNothingToRun(result.config.scenarios));
      return 1;
    }
    // patrol splits a --target value at commas, so such a test cannot be
    // named: say so before anything is written.
    final commas = Diagnostics();
    for (final target in targets.where((t) => t.contains(','))) {
      commas.error(msg.testTargetComma(target), path: target);
    }
    for (final d in commas.sorted) {
      err.writeln(formatDiagnostic(d, didYouMean: msg.didYouMean));
    }
    if (commas.hasErrors) return 1;

    final code = write(result);
    if (code != 0) return code;

    final arguments = [
      'test',
      for (final target in targets) ...['--target', target],
      ...args.forwarded,
    ];
    out.writeln(
      msg.testRunning(
        [patrolExecutable, ...redactDartDefines(arguments)].join(' '),
      ),
    );
    await out.flush();
    try {
      return await runProcess(
        patrolExecutable,
        arguments,
        workingDirectory: result.config.root,
      );
    } on ProcessException catch (e) {
      // ENOENT (2) on macOS, Linux and Windows; 9009 from cmd.exe (see
      // runInheritingStdio). Anything else, such as a patrol that may not
      // be executed, is shown as it is.
      err.writeln(
        e.errorCode == 2 || e.errorCode == 9009
            ? msg.testPatrolNotFound(patrolExecutable)
            : msg.testPatrolNotStarted(patrolExecutable, e.message),
      );
      return 1;
    }
  }

  /// The generated tests for [paths], in the order given, each once.
  List<String> _targets(
    GenerationResult result,
    List<String> paths,
    Diagnostics diags,
    Messages msg,
  ) {
    final config = result.config;
    final targets = <String>{};
    for (final given in paths) {
      final absolute = p.normalize(p.absolute(root, given));
      final path = p
          .relative(absolute, from: config.root)
          .replaceAll(r'\', '/');
      final type = FileSystemEntity.typeSync(absolute);
      if (type == FileSystemEntityType.notFound) {
        diags.error(msg.testPathNotFound(given), path: given);
        continue;
      }
      final inScenarios =
          path == config.scenarios || p.posix.isWithin(config.scenarios, path);
      if (!inScenarios) {
        diags.error(
          msg.testNotInScenarios(given, config.scenarios),
          path: given,
        );
        continue;
      }
      if (type == FileSystemEntityType.directory) {
        // Tests keep the folders of their scenarios (see testPathFor).
        final dir = p.posix.normalize(
          p.posix.join(
            config.output,
            p.posix.relative(path, from: config.scenarios),
          ),
        );
        final found = [
          for (final test in result.tests.keys)
            if (dir == '.' || p.posix.isWithin(dir, test)) test,
        ]..sort();
        if (found.isEmpty) {
          diags.error(msg.testNoScenariosIn(given), path: given);
        }
        targets.addAll(found);
        continue;
      }
      final test = testPathFor(config, path);
      if (!RegExp(r'\.ya?ml$').hasMatch(path) ||
          !result.tests.containsKey(test)) {
        diags.error(msg.testNotScenario(given), path: given);
        continue;
      }
      targets.add(test);
    }
    return targets.toList();
  }
}
