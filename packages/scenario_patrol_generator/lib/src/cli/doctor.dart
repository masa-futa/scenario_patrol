import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';
import 'package:yaml/yaml.dart';

import '../config/config.dart';
import '../emitter/test_emitter.dart' show testPathFor;
import '../generated_files.dart';
import '../generator.dart' show scenarioFiles;
import '../resolver/dart_discovery.dart';
import '../schema/schema.dart';
import '../steps/registry.dart';
import '../validator/diagnostic.dart';
import '../validator/messages.dart';
import '../version.dart';
import 'report.dart';

/// The patrol versions scenario_patrol supports (docs/design.md, "Supported
/// Patrol versions").
final supportedPatrol = VersionConstraint.parse('>=4.10.0 <6.0.0');

/// The oldest patrol_cli that works with [supportedPatrol]: build-time test
/// discovery, which patrol 4.10.0 uses, needs patrol_cli 4.8.0.
final minimumPatrolCli = Version(4, 8, 0);

/// Patrol's setup guide, which the hints point to.
const patrolSetupUrl = 'https://patrol.leancode.co/documentation';

/// Patrol's compatibility table of patrol and patrol_cli versions.
const patrolCompatibilityUrl =
    'https://github.com/leancodepl/patrol/blob/master/docs/documentation/compatibility-table.mdx';

/// How serious a [DoctorFinding] is. Only [error] makes `doctor` exit 1.
enum DoctorLevel { ok, info, warning, error }

/// One result of a check: what was found, in which file, and how to fix it.
class DoctorFinding {
  DoctorFinding(this.level, this.message, {this.path, this.hint});
  final DoctorLevel level;
  final String message;

  /// The file the finding is about, relative to the project root.
  final String? path;
  final String? hint;
}

/// A group of findings shown under one title.
class DoctorSection {
  DoctorSection(this.title);
  final String title;
  final findings = <DoctorFinding>[];

  void ok(String message, {String? path}) =>
      findings.add(DoctorFinding(DoctorLevel.ok, message, path: path));
  void info(String message, {String? path, String? hint}) => findings.add(
    DoctorFinding(DoctorLevel.info, message, path: path, hint: hint),
  );
  void warning(String message, {String? path, String? hint}) => findings.add(
    DoctorFinding(DoctorLevel.warning, message, path: path, hint: hint),
  );
  void error(String message, {String? path, String? hint}) => findings.add(
    DoctorFinding(DoctorLevel.error, message, path: path, hint: hint),
  );
}

/// What running `patrol --version` gave.
class PatrolCliInfo {
  const PatrolCliInfo.found(String this.version)
    : notFound = false,
      broken = false,
      failure = null;
  const PatrolCliInfo.notFound()
    : notFound = true,
      broken = false,
      version = null,
      failure = null;

  /// [broken]: the command could not be started or exited with an error,
  /// so `patrol test` will not work either. Otherwise only the version
  /// could not be read (unexpected output, or no answer in time).
  const PatrolCliInfo.failed(String this.failure, {this.broken = true})
    : notFound = false,
      version = null;

  /// The version printed, such as `4.10.0`.
  final String? version;
  final bool notFound;

  /// Whether the command failed, rather than only its version being
  /// unreadable. See [PatrolCliInfo.failed].
  final bool broken;

  /// Why the version could not be read.
  final String? failure;
}

/// Reads the installed patrol_cli version. Replaced in tests.
typedef PatrolCliProbe = Future<PatrolCliInfo> Function();

/// Runs `patrol --version`, which prints a line like `patrol_cli v4.10.0`.
///
/// [executable] and [timeout] are for tests.
Future<PatrolCliInfo> probePatrolCli({
  String executable = 'patrol',
  Duration timeout = const Duration(seconds: 60),
}) async {
  try {
    final result = await runWithTimeout(
      executable,
      ['--version'],
      timeout,
      runInShell: Platform.isWindows,
    );
    // cmd.exe exits with 9009 when it cannot find the command.
    if (Platform.isWindows && result.exitCode == 9009) {
      return const PatrolCliInfo.notFound();
    }
    final output = '${result.stdout}\n${result.stderr}';
    final version = parsePatrolCliVersion(output);
    // A version printed by a run that failed does not show a working CLI.
    if (result.exitCode == 0 && version != null) {
      return PatrolCliInfo.found(version);
    }
    final text = output.trim();
    final exit = 'exit code ${result.exitCode}';
    return PatrolCliInfo.failed(
      text.isEmpty ? exit : '$exit: ${text.split('\n').take(3).join(' / ')}',
      broken: result.exitCode != 0,
    );
  } on ProcessException catch (e) {
    // ENOENT (ERROR_FILE_NOT_FOUND on Windows); anything else, such as a
    // file that is not executable, is a CLI that is there but fails.
    if (e.errorCode == 2) return const PatrolCliInfo.notFound();
    return PatrolCliInfo.failed(e.message.isEmpty ? '$e' : e.message);
  } on TimeoutException {
    // A first run can be slow while patrol_cli compiles itself, so this is
    // not taken as a broken CLI.
    return PatrolCliInfo.failed(
      'timed out after ${timeout.inSeconds} seconds',
      broken: false,
    );
  }
}

/// Runs [executable] and waits up to [timeout] for it to exit. On timeout
/// the process is killed with [kill] (by default with the processes it
/// started, see [killProcessTree]) and [TimeoutException] is thrown, so a
/// hanging check does not leave processes behind.
Future<ProcessResult> runWithTimeout(
  String executable,
  List<String> arguments,
  Duration timeout, {
  bool runInShell = false,
  FutureOr<void> Function(Process process) kill = killProcessTree,
}) async {
  final process = await Process.start(
    executable,
    arguments,
    runInShell: runInShell,
  );
  final stdoutBytes = <int>[];
  final stderrBytes = <int>[];
  final stdoutSub = process.stdout.listen(stdoutBytes.addAll);
  final stderrSub = process.stderr.listen(stderrBytes.addAll);
  try {
    // One deadline for the exit and both outputs: a child the process
    // started can keep a pipe open after the process itself exited.
    final (code, _, _) = await (
      process.exitCode,
      stdoutSub.asFuture<void>(),
      stderrSub.asFuture<void>(),
    ).wait.timeout(timeout);
    return ProcessResult(
      process.pid,
      code,
      systemEncoding.decode(stdoutBytes),
      systemEncoding.decode(stderrBytes),
    );
  } on TimeoutException {
    await kill(process);
    await stdoutSub.cancel();
    await stderrSub.cancel();
    rethrow;
  }
}

/// Kills [process]. On Windows its child processes too: `patrol` runs in
/// `cmd.exe`, which starts the Dart process that does the work, and killing
/// only `cmd.exe` would leave that one running. `taskkill /T` ends the whole
/// tree; if it cannot run, the process alone is killed.
///
/// `taskkill` gets [taskkillTimeout]; if it cannot start or does not end in
/// time, only the process itself is killed and its children may be left.
Future<void> killProcessTree(
  Process process, {
  bool? windows,
  Duration taskkillTimeout = const Duration(seconds: 10),
}) async {
  if (windows ?? Platform.isWindows) {
    // By its full path, so that a taskkill in the current directory or
    // early on PATH is not run instead.
    final systemRoot = Platform.environment['SystemRoot'] ?? r'C:\Windows';
    try {
      final taskkill = await Process.start(
        p.windows.join(systemRoot, 'System32', 'taskkill.exe'),
        ['/PID', '${process.pid}', '/T', '/F'],
      );
      // Its output is read and dropped, so that its pipes are released.
      final drained = (
        taskkill.exitCode,
        taskkill.stdout.drain<void>(),
        taskkill.stderr.drain<void>(),
      ).wait;
      try {
        await drained.timeout(taskkillTimeout);
      } on TimeoutException {
        taskkill.kill(ProcessSignal.sigkill);
      } on ParallelWaitError<
        (int?, void, void),
        (AsyncError?, AsyncError?, AsyncError?)
      > {
        // A stream error: nothing more to release.
      }
    } on ProcessException {
      // Fall through to killing the process itself.
    }
  }
  process.kill(ProcessSignal.sigkill);
}

/// Where [name] is found on the `PATH` in [environment], as the shell would
/// find it: the first directory that has it, with an extension from
/// `PATHEXT` on Windows. Null when it is not found.
String? findExecutable(
  String name, {
  Map<String, String>? environment,
  bool? windows,
}) {
  final env = environment ?? Platform.environment;
  final onWindows = windows ?? Platform.isWindows;
  final path = env['PATH'] ?? env['Path'] ?? '';
  final extensions = onWindows
      ? [
          '',
          ...(env['PATHEXT'] ?? '.COM;.EXE;.BAT;.CMD')
              .split(';')
              .where((e) => e.isNotEmpty)
              .map((e) => e.toLowerCase()),
        ]
      : [''];
  for (final dir in path.split(onWindows ? ';' : ':')) {
    if (dir.isEmpty) continue;
    for (final ext in extensions) {
      final candidate = p.join(dir, '$name$ext');
      try {
        final stat = FileStat.statSync(candidate);
        // On POSIX the shell skips a file it cannot execute.
        if (stat.type == FileSystemEntityType.file &&
            (onWindows || stat.mode & 0x49 != 0)) {
          return candidate;
        }
      } on FileSystemException {
        continue;
      }
    }
  }
  return null;
}

/// The version in `patrol --version` output, or null.
String? parsePatrolCliVersion(String output) => RegExp(
  r'patrol_cli\s+v?(\d+\.\d+\.\d+[^\s]*)',
).firstMatch(output)?.group(1);

/// `doctor`: checks the project setup and reports what is missing or wrong
/// before tests run.
class DoctorCommand extends Command<int> {
  DoctorCommand(
    this.root,
    this.out, {
    this.messagesLocale,
    PatrolCliProbe? patrolCli,
  }) : patrolCli = patrolCli ?? probePatrolCli {
    addFormatOption(argParser);
    argParser.addFlag(
      'verbose',
      abbr: 'v',
      negatable: false,
      help: 'Also report which patrol and git executables are first on PATH.',
    );
  }

  final String root;
  final IOSink out;
  final String? messagesLocale;
  final PatrolCliProbe patrolCli;

  @override
  String get name => 'doctor';
  @override
  String get description =>
      'Check the project setup (packages, patrol_cli, Android and iOS, '
      'launch function, editor) and report what is missing (exits 1 on '
      'errors).';

  @override
  Future<int> run() async {
    final sections = await runDoctor(
      root,
      messagesLocale: messagesLocale,
      patrolCli: patrolCli,
      verbose: argResults!.flag('verbose'),
    );
    final code = sections.hasErrors ? 1 : 0;
    if (formatOf(argResults!) == OutputFormat.json) {
      out.writeln(
        const JsonEncoder.withIndent(
          '  ',
        ).convert(doctorJson(sections.sections, code)),
      );
    } else {
      writeDoctorReport(out, sections.sections, sections.messages);
    }
    return code;
  }
}

/// The `--format json` document of `doctor`, in the shape the other
/// commands use (docs/design.md, "JSON output"): errors and warnings are
/// `diagnostics`, and `result.sections` lists every check, passing ones
/// included.
Map<String, Object?> doctorJson(List<DoctorSection> sections, int exitCode) {
  // A finding's path may end with `:line` (the launch function).
  (String?, int?) fileAndLine(String? path) {
    final m = path == null ? null : RegExp(r'^(.*):(\d+)$').firstMatch(path);
    if (m == null) return (path, null);
    return (m.group(1), int.parse(m.group(2)!));
  }

  final findings = sections.expand((s) => s.findings);
  final problems = [
    for (final f in findings)
      if (f.level == DoctorLevel.error || f.level == DoctorLevel.warning) f,
  ];
  final errors = problems.where((f) => f.level == DoctorLevel.error).length;
  return {
    'version': jsonFormatVersion,
    'command': 'doctor',
    'ok': exitCode == 0,
    'summary': {
      'errors': errors,
      'warnings': problems.length - errors,
      'files': null,
    },
    'diagnostics': [
      for (final f in problems)
        if (fileAndLine(f.path) case (final file, final line))
          {
            'severity': f.level.name,
            'message': f.message,
            'hint': f.hint,
            'suggestions': const <String>[],
            'file': file,
            'line': line,
            'column': null,
            'endLine': null,
            'endColumn': null,
            'source': null,
          },
    ],
    'result': {
      'sections': [
        for (final section in sections)
          if (section.findings.isNotEmpty)
            {
              'title': section.title,
              'checks': [
                for (final f in section.findings)
                  if (fileAndLine(f.path) case (final file, final line))
                    {
                      'level': f.level.name,
                      'message': f.message,
                      'hint': f.hint,
                      'file': file,
                      'line': line,
                    },
              ],
            },
      ],
    },
  };
}

/// Prints [sections] with a summary line.
void writeDoctorReport(IOSink out, List<DoctorSection> sections, Messages msg) {
  out.writeln(msg.doctorTitle(generatorVersion));
  var errors = 0;
  var warnings = 0;
  for (final section in sections) {
    if (section.findings.isEmpty) continue;
    out.writeln();
    out.writeln(section.title);
    for (final f in section.findings) {
      final (mark, label) = switch (f.level) {
        DoctorLevel.ok => ('✓', null),
        DoctorLevel.info => ('i', msg.doctorInfo),
        DoctorLevel.warning => ('!', msg.doctorWarning),
        DoctorLevel.error => ('✗', msg.doctorError),
      };
      if (f.level == DoctorLevel.error) errors++;
      if (f.level == DoctorLevel.warning) warnings++;
      final lines = f.message.split('\n');
      out.writeln('  $mark ${label == null ? '' : '$label: '}${lines.first}');
      for (final line in lines.skip(1)) {
        out.writeln('      $line');
      }
      if (f.path != null && f.level != DoctorLevel.ok) {
        out.writeln('      ${msg.doctorFile}: ${f.path}');
      }
      if (f.hint != null) {
        final hint = f.hint!.split('\n');
        out.writeln('      ${msg.doctorFix}: ${hint.first}');
        for (final line in hint.skip(1)) {
          out.writeln('        $line');
        }
      }
    }
  }
  out.writeln();
  out.writeln(msg.doctorSummary(errors, warnings));
}

/// The result of [runDoctor].
class DoctorReport {
  DoctorReport(this.sections, this.messages);
  final List<DoctorSection> sections;
  final Messages messages;

  Iterable<DoctorFinding> get findings => sections.expand((s) => s.findings);
  bool get hasErrors => findings.any((f) => f.level == DoctorLevel.error);
}

/// Runs every check on the project at [root]. Never throws for a missing or
/// unreadable file: it becomes a finding.
///
/// [verbose] adds which `patrol` and `git` executables on the `PATH` in
/// [environment] (the process's by default) were used.
Future<DoctorReport> runDoctor(
  String root, {
  String? messagesLocale,
  PatrolCliProbe patrolCli = probePatrolCli,
  bool verbose = false,
  Map<String, String>? environment,
}) async {
  final diags = Diagnostics();
  final config = ScenarioPatrolConfig.load(
    root,
    diags,
    messagesLocale: messagesLocale,
  );
  final msg = config.messages;
  final d = _Doctor(root, config, msg)
    ..verbose = verbose
    ..environment = environment;

  final configSection = DoctorSection(msg.doctorSectionConfig);
  for (final diag in diags.sorted) {
    final where = diag.span == null
        ? diag.path
        : '${diag.span!.sourceUrl?.toFilePath() ?? configFileName}:'
              '${diag.span!.start.line + 1}';
    if (diag.severity == Severity.error) {
      configSection.error(diag.message, path: where, hint: diag.hint);
    } else {
      configSection.warning(diag.message, path: where, hint: diag.hint);
    }
  }
  if (!diags.hasErrors) configSection.ok(msg.doctorConfigOk(configFileName));

  final packages = d.packages();
  final cli = await d.patrolCli(patrolCli, packages.patrolVersion);
  return DoctorReport([
    configSection,
    packages.section,
    cli,
    d.pubspec(),
    d.android(),
    d.ios(),
    if (config.usable) d.launch(),
    if (config.usable) d.editor(),
    if (config.usable) await d.gitignore(),
  ], msg);
}

class _Packages {
  _Packages(this.section, this.patrolVersion);
  final DoctorSection section;
  final Version? patrolVersion;
}

/// Whether `doctor` checks a platform's setup, and if not, the finding
/// that says why.
class _PlatformPlan {
  const _PlatformPlan.check() : check = true, skipped = null;
  const _PlatformPlan.skip(DoctorFinding this.skipped) : check = false;

  final bool check;
  final DoctorFinding? skipped;
}

class _Doctor {
  _Doctor(this.root, this.config, this.msg);
  final String root;
  final ScenarioPatrolConfig config;
  final Messages msg;
  var verbose = false;
  Map<String, String>? environment;

  /// With [verbose], an info finding in [section] that names the
  /// executable that `name` runs.
  void _addExecutable(DoctorSection section, String name) {
    if (!verbose) return;
    final path = findExecutable(name, environment: environment);
    section.info(
      path == null
          ? msg.doctorExecutableNotOnPath(name)
          : msg.doctorExecutable(name, path),
    );
  }

  late final _android = _plan('android');
  late final _ios = _plan('ios');

  /// Whether to check [platform] (`android` or `ios`): `doctor.platforms`
  /// decides when it is set; otherwise the platform's folder must exist and
  /// some scenario must be able to run on it.
  _PlatformPlan _plan(String platform) {
    final listed = config.doctorPlatforms?.map((p) => p.name).toSet();
    final hasDir = _isDir(platform);
    if (listed != null) {
      if (!listed.contains(platform)) {
        return _PlatformPlan.skip(
          DoctorFinding(
            DoctorLevel.info,
            msg.doctorPlatformNotListed(platform, configFileName),
            path: configFileName,
          ),
        );
      }
      if (!hasDir) {
        return _PlatformPlan.skip(
          DoctorFinding(
            DoctorLevel.warning,
            msg.doctorPlatformListedNoDir(platform, configFileName),
            path: configFileName,
            hint: msg.doctorPlatformListedNoDirHint(platform),
          ),
        );
      }
      return const _PlatformPlan.check();
    }
    if (!hasDir) {
      return _PlatformPlan.skip(
        DoctorFinding(DoctorLevel.info, msg.doctorPlatformSkipped(platform)),
      );
    }
    if (config.usable && _noScenarioRunsOn(platform)) {
      return _PlatformPlan.skip(
        DoctorFinding(
          DoctorLevel.info,
          msg.doctorPlatformNoScenarios(platform),
          hint: msg.doctorPlatformNoScenariosHint(platform, configFileName),
        ),
      );
    }
    return const _PlatformPlan.check();
  }

  /// True only when there are scenarios and every one of them leaves out
  /// [platform] in its own or its file's `platforms`. A file that cannot be
  /// read or has an unexpected shape counts as running everywhere, so that
  /// checks are skipped only when that is certain.
  bool _noScenarioRunsOn(String platform) {
    List<String> files;
    try {
      files = scenarioFiles(config);
    } on FileSystemException {
      return false;
    }
    var scenarios = 0;
    for (final file in files) {
      Object? top;
      try {
        top = loadYaml(File(_abs(file)).readAsStringSync());
      } on Exception {
        return false;
      }
      if (top is! YamlMap) return false;
      final list = top['scenarios'];
      if (list is! YamlList) return false;
      final filePlatforms = top['platforms'];
      for (final scenario in list) {
        if (scenario is! YamlMap) return false;
        final platforms = scenario.containsKey('platforms')
            ? scenario['platforms']
            : filePlatforms;
        if (platforms is! YamlList) return false;
        // A value that is not a platform name (a typo, a variable) is not
        // read as leaving the platform out.
        const names = {'android', 'ios', 'web', 'macos'};
        if (platforms.any((p) => p is! String || !names.contains(p))) {
          return false;
        }
        if (platforms.contains(platform)) return false;
        scenarios++;
      }
    }
    return scenarios > 0;
  }

  /// After a platform's checks: when they found errors and the platform
  /// was checked only because nothing said otherwise, how to stop checking
  /// it in a project that runs Patrol on the other platform only.
  void _addOptOut(DoctorSection section, String platform, String other) {
    if (config.doctorPlatforms != null || !config.usable) return;
    if (!section.findings.any((f) => f.level == DoctorLevel.error)) return;
    final otherPlan = other == 'android' ? _android : _ios;
    if (!otherPlan.check) return;
    section.info(
      msg.doctorPlatformOptOut(platform),
      path: configFileName,
      hint: msg.doctorPlatformOptOutHint(other, configFileName),
    );
  }

  String _abs(String relative) => p.join(root, p.joinAll(relative.split('/')));

  /// The text of [relative], or null after adding why it could not be read
  /// to [section]: as an error, or as a warning for an [optional] file
  /// whose problems are warnings anyway. A missing file is null without a
  /// finding.
  String? _read(
    String relative,
    DoctorSection section, {
    bool optional = false,
  }) {
    final file = File(_abs(relative));
    try {
      if (!file.existsSync()) return null;
      return file.readAsStringSync();
    } on FileSystemException catch (e) {
      final message = msg.doctorFileUnreadable(
        relative,
        e.osError?.message ?? e.message,
      );
      if (optional) {
        section.warning(message, path: relative);
      } else {
        section.error(message, path: relative);
      }
      return null;
    }
  }

  List<String>? _planned;
  var _plannedRead = false;

  /// The test files `generate` would write, or null after adding a warning
  /// to [section] when the scenario folder could not be listed. A missing
  /// folder has no scenarios: an empty list.
  List<String>? _plannedTests(DoctorSection section) {
    if (_plannedRead) return _planned;
    _plannedRead = true;
    try {
      return _planned = [
        for (final f in scenarioFiles(config)) testPathFor(config, f),
      ];
    } on FileSystemException catch (e) {
      // Said once, in the first section that needs them.
      section.warning(
        msg.doctorScenariosUnlisted(
          config.scenarios,
          e.osError?.message ?? e.message,
        ),
        path: config.scenarios,
      );
      return null;
    }
  }

  bool _isDir(String relative) {
    try {
      return Directory(_abs(relative)).existsSync();
    } on FileSystemException {
      return false;
    }
  }

  // pubspec.yaml, read once.
  YamlMap? _pubspecCache;
  var _pubspecRead = false;

  YamlMap? _pubspec(DoctorSection section) {
    if (_pubspecRead) return _pubspecCache;
    _pubspecRead = true;
    const path = 'pubspec.yaml';
    final file = File(_abs(path));
    if (!file.existsSync()) {
      section.error(
        msg.doctorPubspecMissing,
        path: path,
        hint: msg.doctorPubspecMissingHint,
      );
      return null;
    }
    final text = _read(path, section);
    if (text == null) return null;
    try {
      final yaml = loadYaml(text);
      if (yaml is YamlMap) return _pubspecCache = yaml;
      section.error(msg.doctorPubspecInvalid('—'), path: path);
    } on YamlException catch (e) {
      section.error(msg.doctorPubspecInvalid(e.message), path: path);
    }
    return null;
  }

  _Packages packages() {
    final section = DoctorSection(msg.doctorSectionPackages);
    _pubspec(section);
    final resolved = _resolvedPackages(section);
    if (resolved == null) return _Packages(section, null);

    final runtime = resolved['scenario_patrol'];
    final generator = resolved['scenario_patrol_generator'];
    if (runtime == null) {
      section.error(
        msg.doctorPackageMissing('scenario_patrol'),
        path: 'pubspec.yaml',
        hint: msg.doctorAddPackageHint('scenario_patrol'),
      );
    } else if (generator == null) {
      // scenario_patrol depends on it, so the resolution is out of date.
      section.error(
        msg.doctorPackageMissing('scenario_patrol_generator'),
        hint: msg.doctorPubGetHint,
      );
    } else {
      final runtimeVersion = _packageVersion('scenario_patrol', runtime);
      final generatorVersionResolved = _packageVersion(
        'scenario_patrol_generator',
        generator,
      );
      if (runtimeVersion == null || generatorVersionResolved == null) {
        section.warning(
          msg.doctorPackageVersionUnknown(
            runtimeVersion == null
                ? 'scenario_patrol'
                : 'scenario_patrol_generator',
          ),
          hint: msg.doctorPubGetHint,
        );
      } else if (runtimeVersion != generatorVersionResolved) {
        section.error(
          msg.doctorVersionsDiffer(runtimeVersion, generatorVersionResolved),
          path: 'pubspec.yaml',
          hint: msg.doctorVersionsDifferHint,
        );
      } else {
        section.ok(
          msg.doctorVersionsOk(runtimeVersion, generatorVersionResolved),
        );
      }
      // `dart run scenario_patrol` runs the resolved generator, but a
      // globally activated one may be another version.
      if (generatorVersionResolved != null &&
          generatorVersionResolved != generatorVersion) {
        section.warning(
          msg.doctorRunningVersionDiffers(
            generatorVersion,
            generatorVersionResolved,
          ),
          hint: msg.doctorRunningVersionDiffersHint,
        );
      }
    }

    Version? patrolVersion;
    final patrol = resolved['patrol'];
    if (patrol == null) {
      section.error(
        msg.doctorPackageMissing('patrol'),
        path: 'pubspec.yaml',
        hint: msg.doctorAddPackageHint('patrol'),
      );
    } else {
      final text = _packageVersion('patrol', patrol);
      try {
        patrolVersion = text == null ? null : Version.parse(text);
      } on FormatException {
        patrolVersion = null;
      }
      if (patrolVersion == null) {
        section.warning(msg.doctorPatrolVersionUnknown);
      } else if (supportedPatrol.allows(patrolVersion)) {
        section.ok(msg.doctorPatrolOk('$patrolVersion', '$supportedPatrol'));
      } else {
        section.error(
          msg.doctorPatrolUnsupported('$patrolVersion', '$supportedPatrol'),
          path: 'pubspec.yaml',
          hint: msg.doctorPatrolUnsupportedHint('$supportedPatrol'),
        );
      }
    }
    return _Packages(section, patrolVersion);
  }

  /// Package roots by name, from `.dart_tool/package_config.json` in [root]
  /// or the nearest directory above it (a pub workspace keeps it at the
  /// workspace root). Null after adding a finding when it is missing.
  Map<String, String>? _resolvedPackages(DoctorSection section) {
    var dir = p.absolute(root);
    File? config;
    while (true) {
      final candidate = File(p.join(dir, '.dart_tool', 'package_config.json'));
      if (candidate.existsSync()) {
        config = candidate;
        break;
      }
      final parent = p.dirname(dir);
      if (parent == dir) break;
      dir = parent;
    }
    if (config == null) {
      section.error(msg.doctorPackageConfigMissing, hint: msg.doctorPubGetHint);
      return null;
    }
    final lockPath = p.join(dir, 'pubspec.lock');
    final lockShown = p.relative(lockPath, from: root).replaceAll(r'\', '/');
    final (versions, lockProblem) = _readLock(lockPath);
    _lockVersions = versions;
    if (lockProblem != null) {
      section.warning(
        msg.doctorLockUnreadable(lockShown, lockProblem),
        path: lockShown,
        hint: msg.doctorPubGetHint,
      );
    }
    final shown = p.relative(config.path, from: root).replaceAll(r'\', '/');
    try {
      final json = jsonDecode(config.readAsStringSync());
      final packages = (json as Map<String, dynamic>)['packages'] as List;
      final base = Uri.directory(p.dirname(config.path));
      final resolved = {
        for (final entry in packages.cast<Map<String, dynamic>>())
          entry['name'] as String: p.normalize(
            base.resolve(entry['rootUri'] as String).toFilePath(),
          ),
      };
      // A package config above the project counts only for a member of
      // that workspace, which it lists. Another project's config means
      // this one never ran pub get. Paths are compared once symbolic links
      // are resolved, and a mismatch is only a warning.
      if (!p.equals(dir, p.absolute(root))) {
        final self = _canonical(root);
        if (!resolved.values.any((path) => _canonical(path) == self)) {
          section.warning(
            msg.doctorPackageConfigFromParent(shown),
            path: shown,
            hint: msg.doctorPubGetHint,
          );
        }
      }
      return resolved;
    } on FileSystemException catch (e) {
      section.error(
        msg.doctorFileUnreadable(shown, e.osError?.message ?? e.message),
        path: shown,
        hint: msg.doctorPubGetHint,
      );
    } on FormatException catch (e) {
      section.error(
        msg.doctorFileUnreadable(shown, e.message),
        path: shown,
        hint: msg.doctorPubGetHint,
      );
    } on Error {
      // A value of the wrong type, or a rootUri that is not a file path.
      section.error(
        msg.doctorFileUnreadable(shown, 'unexpected format'),
        path: shown,
        hint: msg.doctorPubGetHint,
      );
    }
    return null;
  }

  /// [path] with symbolic links resolved, or normalized when that fails.
  static String _canonical(String path) {
    try {
      return p.normalize(Directory(path).resolveSymbolicLinksSync());
    } on FileSystemException {
      return p.normalize(p.absolute(path));
    }
  }

  /// Resolved versions from the `pubspec.lock` next to the package config.
  var _lockVersions = const <String, String>{};

  /// The versions in the lock file at [path], and why it could not be
  /// read, if so. A missing lock file is no problem: the versions then come
  /// from the packages' pubspec.yaml files.
  (Map<String, String>, String?) _readLock(String path) {
    try {
      final file = File(path);
      if (!file.existsSync()) return (const {}, null);
      final lock = loadYaml(file.readAsStringSync());
      if (lock is! YamlMap) return (const {}, 'unexpected format');
      final packages = lock['packages'];
      // A project without dependencies may have no packages at all.
      if (packages == null) return (const {}, null);
      if (packages is! YamlMap) return (const {}, 'unexpected format');
      return (
        {
          for (final MapEntry(:key, :value) in packages.entries)
            if (value is YamlMap && value['version'] is String)
              '$key': value['version'] as String,
        },
        null,
      );
    } on FileSystemException catch (e) {
      return (const {}, e.osError?.message ?? e.message);
    } on YamlException catch (e) {
      return (const {}, e.message);
    }
  }

  /// The version of package [name] the project resolved: from
  /// `pubspec.lock` (docs/adr/0006), or, for a workspace package that the
  /// lock file does not list, from its pubspec.yaml.
  String? _packageVersion(String name, String packageRoot) {
    final locked = _lockVersions[name];
    if (locked != null) return locked;
    try {
      final pubspec = File(p.join(packageRoot, 'pubspec.yaml'));
      if (!pubspec.existsSync()) return null;
      return RegExp(
        r'^version:\s*["'
        "'"
        r']?([^\s"'
        "'"
        r']+)',
        multiLine: true,
      ).firstMatch(pubspec.readAsStringSync())?.group(1);
    } on FileSystemException {
      return null;
    }
  }

  Future<DoctorSection> patrolCli(
    PatrolCliProbe probe,
    Version? patrolVersion,
  ) async {
    final section = DoctorSection(msg.doctorSectionPatrolCli);
    _addExecutable(section, 'patrol');
    final PatrolCliInfo info;
    try {
      info = await probe();
    } on Object catch (e) {
      section.warning(msg.doctorPatrolCliFailed('$e'));
      return section;
    }
    if (info.notFound) {
      section.error(
        msg.doctorPatrolCliMissing,
        hint: msg.doctorPatrolCliMissingHint,
      );
      return section;
    }
    if (info.failure != null) {
      if (info.broken) {
        section.error(
          msg.doctorPatrolCliFailed(info.failure!),
          hint: msg.doctorPatrolCliMissingHint,
        );
      } else {
        section.warning(
          msg.doctorPatrolCliFailed(info.failure!),
          hint: msg.doctorPatrolCliMissingHint,
        );
      }
      return section;
    }
    Version version;
    try {
      version = Version.parse(info.version!);
    } on FormatException {
      section.warning(msg.doctorPatrolCliFailed(info.version!));
      return section;
    }
    if (version < minimumPatrolCli) {
      section.error(
        msg.doctorPatrolCliTooOld('$version', '$minimumPatrolCli'),
        hint: msg.doctorPatrolCliUpgradeHint,
      );
      return section;
    }
    section.ok(msg.doctorPatrolCliOk('$version'));
    // Patrol's compatibility table lists 4.x only; for 5.x it is up to
    // the reader to check.
    if (patrolVersion != null && patrolVersion >= Version(5, 0, 0)) {
      section.info(
        msg.doctorPatrolCliCheckTable('$patrolVersion', '$version'),
        hint: patrolCompatibilityUrl,
      );
    }
    return section;
  }

  /// The `patrol:` section of pubspec.yaml.
  DoctorSection pubspec() {
    final section = DoctorSection(msg.doctorSectionPubspec);
    const path = 'pubspec.yaml';
    final pubspec = _pubspec(DoctorSection(''));
    if (pubspec == null) {
      // Already reported under the packages.
      section.info(msg.doctorPubspecSkipped);
      return section;
    }
    final patrol = pubspec['patrol'];
    final hasAndroid = _android.check;
    final hasIos = _ios.check;
    if (patrol == null) {
      section.error(
        msg.doctorPatrolSectionMissing,
        path: path,
        hint: msg.doctorPatrolSectionHint(
          '${pubspec['name'] ?? 'my_app'}',
          _androidApplicationId() ?? 'com.example.my_app',
          _iosBundleIds().firstOrNull ?? 'com.example.myApp',
        ),
      );
      return section;
    }
    if (patrol is! YamlMap) {
      section.error(msg.doctorPatrolSectionNotMap, path: path);
      return section;
    }

    final appName = patrol['app_name'];
    if (appName is! String || appName.isEmpty) {
      section.warning(
        msg.doctorAppNameMissing,
        path: path,
        hint: msg.doctorAppNameHint,
      );
    } else {
      section.ok(msg.doctorAppNameOk(appName));
    }

    String? nested(String platform, String key) {
      final map = patrol[platform];
      if (map is! YamlMap) return null;
      final value = map[key];
      return value is String && value.isNotEmpty ? value : null;
    }

    if (hasAndroid) {
      final packageName = nested('android', 'package_name');
      final applicationId = _androidApplicationId();
      if (packageName == null) {
        section.error(
          msg.doctorPackageNameMissing,
          path: path,
          hint: msg.doctorPackageNameHint(
            applicationId ?? 'com.example.app',
            hasMap: patrol['android'] is YamlMap,
          ),
        );
      } else if (applicationId != null && applicationId != packageName) {
        section.warning(
          msg.doctorPackageNameDiffers(packageName, applicationId),
          path: path,
          hint: msg.doctorPackageNameDiffersHint,
        );
      } else {
        section.ok(msg.doctorPackageNameOk(packageName));
      }
    }
    if (hasIos) {
      final bundleId = nested('ios', 'bundle_id');
      final found = _iosBundleIds();
      if (bundleId == null) {
        section.error(
          msg.doctorBundleIdMissing,
          path: path,
          hint: msg.doctorBundleIdHint(
            found.firstOrNull ?? 'com.example.app',
            hasMap: patrol['ios'] is YamlMap,
          ),
        );
      } else if (found.isNotEmpty && !found.contains(bundleId)) {
        section.warning(
          msg.doctorBundleIdDiffers(bundleId, found.join(', ')),
          path: path,
          hint: msg.doctorPackageNameDiffersHint,
        );
      } else {
        section.ok(msg.doctorBundleIdOk(bundleId));
      }
    }

    // Patrol looks for tests in test_directory (default patrol_test), so the
    // generated tests must be under it.
    final rawDir = patrol['test_directory'];
    if (rawDir != null && rawDir is! String) {
      section.error(msg.doctorTestDirInvalid, path: path);
    } else if (config.usable) {
      final testDir = p.posix.normalize(
        ((rawDir as String?) ?? 'patrol_test').replaceAll(r'\', '/'),
      );
      final output = p.posix.normalize(config.output);
      if (testDir == output || p.posix.isWithin(testDir, output)) {
        section.ok(msg.doctorTestDirOk(testDir, output));
      } else {
        section.error(
          msg.doctorTestDirMismatch(testDir, output),
          path: path,
          hint: msg.doctorTestDirHint(p.posix.dirname(output)),
        );
      }
    }

    // Build-time test discovery runs the tests on the host with
    // `flutter test`, which treats anything under integration_test/ as a
    // device test, so discovery cannot run there (Patrol's docs).
    if (config.usable &&
        patrol['emit_test_manifest'] == true &&
        p.posix.split(p.posix.normalize(config.output)).first ==
            'integration_test') {
      section.error(
        msg.doctorManifestIntegrationTest(p.posix.normalize(config.output)),
        path: path,
        hint: msg.doctorManifestIntegrationTestHint,
      );
    }

    // patrol_cli only runs files whose names end with test_file_suffix
    // (default _test.dart); generated tests end with _test.dart.
    final suffix = patrol['test_file_suffix'];
    if (suffix != null) {
      // Compared with the files `generate` writes: a suffix such as
      // `login_test.dart` is right while every one ends with it. With no
      // scenario yet, only a suffix every `_test.dart` name ends with is
      // known to be right; any other is left to a later run.
      // Null when the scenarios could not be listed (a warning says so):
      // then only the value itself is checked.
      final planned = config.usable ? _plannedTests(section) : const <String>[];
      final valid = suffix is String && suffix.isNotEmpty;
      final missed = valid && planned != null
          ? planned.where((f) => !f.endsWith(suffix)).toList()
          : const <String>[];
      if (valid && planned == null) {
        // Not known yet either way.
      } else if (valid && (planned!.isEmpty || missed.isEmpty)) {
        if (planned.isNotEmpty || '_test.dart'.endsWith(suffix)) {
          section.ok(msg.doctorTestSuffixOk(suffix));
        } else {
          section.info(
            msg.doctorTestSuffixUnchecked(suffix),
            path: path,
            hint: msg.doctorTestSuffixHint,
          );
        }
      } else if (valid) {
        section.error(
          msg.doctorTestSuffixMissed(
            suffix,
            [...missed.take(3), if (missed.length > 3) '...'].join(', '),
          ),
          path: path,
          hint: msg.doctorTestSuffixHint,
        );
      } else {
        section.error(
          msg.doctorTestSuffixMismatch('$suffix'),
          path: path,
          hint: msg.doctorTestSuffixHint,
        );
      }
    }
    return section;
  }

  /// The app's Gradle file, relative to the root, if there is one.
  String? _gradleFile() {
    for (final name in [
      'android/app/build.gradle.kts',
      'android/app/build.gradle',
    ]) {
      try {
        if (File(_abs(name)).existsSync()) return name;
      } on FileSystemException {
        continue;
      }
    }
    return null;
  }

  String? _gradleText() {
    final file = _gradleFile();
    if (file == null) return null;
    try {
      return _withoutComments(
        File(_abs(file)).readAsStringSync(),
        kotlin: file.endsWith('.kts'),
      );
    } on FileSystemException {
      return null;
    }
  }

  String? _androidApplicationId() {
    final text = _gradleText();
    if (text == null) return null;
    final m = _codeMatches(
      RegExp(r'''\bapplicationId\s*(?:=\s*|\(\s*)?["']([^"']+)["']'''),
      text,
      kotlin: _gradleFile()?.endsWith('.kts') ?? false,
    ).firstOrNull;
    return m?.group(1);
  }

  /// The Android flavor `patrol test` builds when no `--flavor` is given:
  /// `patrol.android.flavor`, else `patrol.flavor` in pubspec.yaml.
  String? _patrolFlavor() {
    final patrol = _pubspec(DoctorSection(''))?['patrol'];
    if (patrol is! YamlMap) return null;
    final android = patrol['android'];
    final flavor = android is YamlMap && android['flavor'] is String
        ? android['flavor']
        : patrol['flavor'];
    return flavor is String && flavor.isNotEmpty ? flavor : null;
  }

  /// The body of the block of [flavor] under `productFlavors`: `dev { }`
  /// (Groovy) or `create("dev") { }` (Kotlin; also `register`, `getByName`
  /// and `maybeCreate`).
  String? _flavorBlock(String text, String flavor, {required bool kotlin}) {
    final flavors = _blockBody(
      text,
      RegExp(r'\bproductFlavors\s*\{'),
      kotlin: kotlin,
    );
    if (flavors == null) return null;
    final name = RegExp.escape(flavor);
    return _blockBody(
      flavors,
      RegExp(
        '(?:\\b(?:create|register|getByName|maybeCreate)\\s*\\(\\s*'
        '["\']$name["\']\\s*\\)|(?<![\\w.])$name|["\']$name["\'])\\s*\\{',
      ),
      kotlin: kotlin,
    );
  }

  /// The `PRODUCT_BUNDLE_IDENTIFIER` values in the Xcode project.
  List<String> _iosBundleIds() {
    try {
      final file = File(_abs('ios/Runner.xcodeproj/project.pbxproj'));
      if (!file.existsSync()) return const [];
      final ids = <String>{};
      for (final m in RegExp(
        r'PRODUCT_BUNDLE_IDENTIFIER = "?([^";]+)"?;',
      ).allMatches(file.readAsStringSync())) {
        final id = m.group(1)!;
        // Test targets append their own suffix.
        if (id.endsWith('Tests')) continue;
        ids.add(id);
      }
      return ids.toList();
    } on FileSystemException {
      return const [];
    }
  }

  DoctorSection android() {
    final section = DoctorSection(msg.doctorSectionAndroid);
    if (_android.skipped case final skipped?) {
      section.findings.add(skipped);
      return section;
    }
    final gradle = _gradleFile();
    if (gradle == null) {
      section.error(
        msg.doctorGradleMissing,
        path: 'android/app/build.gradle.kts',
        hint: msg.doctorRunnerHint('android/app/build.gradle.kts'),
      );
    } else {
      final raw = _read(gradle, section);
      if (raw != null) {
        _checkGradle(
          section,
          gradle,
          _withoutComments(raw, kotlin: gradle.endsWith('.kts')),
        );
      }
    }
    _checkMainActivityTest(section);
    _addOptOut(section, 'android', 'ios');
    return section;
  }

  void _checkGradle(DoctorSection section, String gradle, String text) {
    final kotlin = gradle.endsWith('.kts');
    // `= "..."` (Kotlin), `"..."` or `("...")` (Groovy).
    final runnerPattern = RegExp(
      r'''\btestInstrumentationRunner\s*(?:=\s*|\(\s*)?["']([^"']*)["']''',
    );
    String? runnerIn(String? block) => block == null
        ? null
        : _codeMatches(
            runnerPattern,
            block,
            kotlin: kotlin,
          ).firstOrNull?.group(1);
    const patrolRunner = 'pl.leancode.patrol.PatrolJUnitRunner';
    final all = [
      for (final m in _codeMatches(runnerPattern, text, kotlin: kotlin))
        m.group(1)!,
    ];
    // Outside defaultConfig, a runner counts as the default only when it is
    // not in a flavor (such as `defaultConfig.testInstrumentationRunner =`).
    final flavorsBody = _blockBody(
      text,
      RegExp(r'\bproductFlavors\s*\{'),
      kotlin: kotlin,
    );
    final flavorsStart = flavorsBody == null ? -1 : text.indexOf(flavorsBody);
    final outsideFlavors = [
      for (final m in _codeMatches(runnerPattern, text, kotlin: kotlin))
        if (flavorsStart < 0 ||
            m.start < flavorsStart ||
            m.start >= flavorsStart + flavorsBody!.length)
          m.group(1)!,
    ];
    // The flavor `patrol test` builds (pubspec.yaml) overrides defaultConfig
    // when it sets its own runner.
    final flavor = _patrolFlavor();
    final flavorRunner = flavor == null
        ? null
        : runnerIn(_flavorBlock(text, flavor, kotlin: kotlin));
    final runner =
        flavorRunner ??
        runnerIn(
          _blockBody(text, RegExp(r'\bdefaultConfig\s*\{'), kotlin: kotlin),
        ) ??
        outsideFlavors.firstOrNull;
    if (runner == patrolRunner) {
      section.ok(
        flavorRunner == null
            ? msg.doctorRunnerOk
            : msg.doctorFlavorRunnerOk(flavor!),
      );
    } else if (flavorRunner != null) {
      // A --flavor option on the command line may pick another flavor that
      // gets the Patrol runner set elsewhere: only certain when there is
      // none.
      final finding = all.contains(patrolRunner)
          ? section.warning
          : section.error;
      finding(
        msg.doctorFlavorRunnerWrong(flavor!, flavorRunner),
        path: gradle,
        hint: msg.doctorFlavorRunnerHint(gradle, flavor),
      );
    } else if (all.contains(patrolRunner)) {
      // Set somewhere other than defaultConfig, such as a flavor that a
      // --flavor option on the command line may select: not known to be
      // wrong.
      section.warning(
        msg.doctorRunnerElsewhere(runner ?? '—'),
        path: gradle,
        hint: msg.doctorRunnerHint(gradle),
      );
    } else {
      section.error(
        runner == null
            ? msg.doctorRunnerMissing
            : msg.doctorRunnerWrong(runner),
        path: gradle,
        hint: msg.doctorRunnerHint(gradle),
      );
    }

    // Kotlin: testInstrumentationRunnerArguments["clearPackageData"] = "true"
    // Groovy: testInstrumentationRunnerArguments clearPackageData: "true"
    final clear = RegExp(
      r'''clearPackageData["']?\s*(?:\]\s*=|:|,)\s*["']true["']''',
    ).hasMatch(text);
    if (clear) {
      section.ok(msg.doctorClearPackageDataOk);
    } else {
      section.warning(
        msg.doctorClearPackageDataMissing,
        path: gradle,
        hint: msg.doctorClearPackageDataHint(gradle),
      );
    }

    final orchestrator = _codeMatches(
      RegExp(r'''\bexecution\s*=?\s*["']ANDROIDX_TEST_ORCHESTRATOR["']'''),
      text,
      kotlin: kotlin,
    ).isNotEmpty;
    final orchestratorDependency = _codeMatches(
      RegExp(r'''androidTestUtil\s*\(?\s*["']androidx\.test:orchestrator:'''),
      text,
      kotlin: kotlin,
    ).isNotEmpty;
    if (orchestrator && orchestratorDependency) {
      section.ok(msg.doctorOrchestratorOk);
    } else {
      section.warning(
        orchestrator
            ? msg.doctorOrchestratorDependencyMissing
            : msg.doctorOrchestratorMissing,
        path: gradle,
        hint: msg.doctorOrchestratorHint(gradle),
      );
    }
  }

  void _checkMainActivityTest(DoctorSection section) {
    const testRoot = 'android/app/src/androidTest';
    final package = _androidApplicationId() ?? 'com.example.app';
    final expected =
        '$testRoot/java/${package.replaceAll('.', '/')}/MainActivityTest.java';
    final found = <String>[];
    try {
      final dir = Directory(_abs(testRoot));
      if (dir.existsSync()) {
        for (final entity in dir.listSync(
          recursive: true,
          followLinks: false,
        )) {
          final name = p.basename(entity.path);
          if (entity is File &&
              (name == 'MainActivityTest.java' ||
                  name == 'MainActivityTest.kt')) {
            found.add(
              p.relative(entity.path, from: root).replaceAll(r'\', '/'),
            );
          }
        }
      }
    } on FileSystemException catch (e) {
      section.error(
        msg.doctorFileUnreadable(testRoot, e.osError?.message ?? e.message),
        path: testRoot,
      );
      return;
    }
    if (found.isEmpty) {
      section.error(
        msg.doctorMainActivityTestMissing,
        path: expected,
        hint: msg.doctorMainActivityTestHint,
      );
      return;
    }
    found.sort();
    for (final path in found) {
      final raw = _read(path, section);
      if (raw == null) continue;
      // The class must hand the Dart tests to Patrol, not only import it.
      final text = _withoutComments(raw);
      if (RegExp(r'\.listDartTests\s*\(').hasMatch(text) &&
          RegExp(r'\.runDartTest\s*\(').hasMatch(text)) {
        section.ok(msg.doctorMainActivityTestOk(path));
        return;
      }
    }
    section.error(
      msg.doctorMainActivityTestNotPatrol(found.first),
      path: found.first,
      hint: msg.doctorMainActivityTestHint,
    );
  }

  DoctorSection ios() {
    final section = DoctorSection(msg.doctorSectionIos);
    if (_ios.skipped case final skipped?) {
      section.findings.add(skipped);
      return section;
    }
    const project = 'ios/Runner.xcodeproj/project.pbxproj';
    final pbxproj = _read(project, section);
    if (pbxproj == null) {
      if (!File(_abs(project)).existsSync()) {
        section.error(
          msg.doctorXcodeProjectMissing,
          path: project,
          hint: msg.doctorUiTestTargetHint,
        );
      }
    } else if (RegExp(
      r'/\* RunnerUITests \*/ = \{\s*isa = PBXNativeTarget;',
    ).hasMatch(pbxproj)) {
      section.ok(msg.doctorUiTestTargetOk);
    } else {
      section.error(
        msg.doctorUiTestTargetMissing,
        path: project,
        hint: msg.doctorUiTestTargetHint,
      );
    }

    const runner = 'ios/RunnerUITests/RunnerUITests.m';
    final runnerText = _read(runner, section);
    // With build-time test discovery (`emit_test_manifest: true`), the
    // runner is declared with the STATIC_BASE macro instead (patrol 4.10
    // changelog). A `--emit-test-manifest` flag on the command line is not
    // seen here.
    final patrol = _pubspec(DoctorSection(''))?['patrol'];
    final manifest = patrol is YamlMap && patrol['emit_test_manifest'] == true;
    bool calls(String macro, String text) => RegExp(
      '^\\s*$macro\\s*\\(\\s*RunnerUITests\\s*\\)',
      multiLine: true,
    ).hasMatch(text);
    if (runnerText == null) {
      if (!File(_abs(runner)).existsSync()) {
        section.error(
          msg.doctorUiTestRunnerMissing(runner),
          path: runner,
          hint: manifest
              ? msg.doctorUiTestRunnerStaticHint
              : msg.doctorUiTestRunnerHint,
        );
      }
    } else {
      final text = _withoutComments(runnerText);
      final plain = calls('PATROL_INTEGRATION_TEST_IOS_RUNNER', text);
      final staticBase = calls(
        'PATROL_INTEGRATION_TEST_IOS_RUNNER_STATIC_BASE',
        text,
      );
      // The macro only declares a base class; the generated tests come in
      // through the #include (patrol_cli checks both).
      final include = RegExp(
        r'^\s*#include\s*"PatrolGeneratedTests\.inc"',
        multiLine: true,
      ).firstMatch(text);
      final staticRunner = staticBase && include != null;
      // The included file declares test classes based on the class the
      // macro declares, so it has to come after the macro.
      final includeFirst =
          staticRunner &&
          include.start <
              RegExp(
                r'^\s*PATROL_INTEGRATION_TEST_IOS_RUNNER_STATIC_BASE\s*\(',
                multiLine: true,
              ).firstMatch(text)!.start;
      if (manifest && includeFirst) {
        section.warning(
          msg.doctorUiTestRunnerIncludeFirst(runner),
          path: runner,
          hint: msg.doctorUiTestRunnerStaticHint,
        );
      } else if (manifest ? staticRunner : plain) {
        section.ok(msg.doctorUiTestRunnerOk(runner));
      } else if (manifest) {
        section.error(
          msg.doctorUiTestRunnerStaticMissing(runner),
          path: runner,
          hint: msg.doctorUiTestRunnerStaticHint,
        );
      } else if (staticRunner) {
        // Right when every run passes --emit-test-manifest, which doctor
        // cannot see: a warning, not an error.
        section.warning(
          msg.doctorUiTestRunnerStaticWithoutManifest(runner),
          path: runner,
          hint: msg.doctorUiTestRunnerStaticWithoutManifestHint,
        );
      } else if (staticBase) {
        // Without the #include no generated test is compiled in, with or
        // without --emit-test-manifest.
        section.error(
          msg.doctorUiTestRunnerStaticIncomplete(runner),
          path: runner,
          hint: msg.doctorUiTestRunnerStaticHint,
        );
      } else {
        section.error(
          msg.doctorUiTestRunnerMissing(runner),
          path: runner,
          hint: msg.doctorUiTestRunnerHint,
        );
      }
    }

    // Only for CocoaPods projects; Swift Package Manager ones have no
    // Podfile.
    const podfile = 'ios/Podfile';
    final pods = _read(podfile, section, optional: true);
    if (pods != null) {
      final uncommented = pods
          .split('\n')
          .where((l) => !l.trimLeft().startsWith('#'))
          .join('\n');
      if (RegExp(r'''target\s+['"]RunnerUITests['"]''').hasMatch(uncommented)) {
        section.ok(msg.doctorPodfileOk);
      } else {
        section.warning(
          msg.doctorPodfileMissing,
          path: podfile,
          hint: msg.doctorPodfileHint,
        );
      }
    }
    _addOptOut(section, 'ios', 'android');
    return section;
  }

  DoctorSection launch() {
    final section = DoctorSection(msg.doctorSectionLaunch);
    final diags = Diagnostics();
    final DartDiscovery dart;
    try {
      dart = discoverDart(
        config,
        diags,
        msg,
        builtInSteps: reservedStepNames,
        needLaunch: config.launch == LaunchMode.function,
      );
    } on FileSystemException catch (e) {
      section.error(
        msg.doctorFileUnreadable(
          e.path ?? config.dartSearchDirs.join(', '),
          e.osError?.message ?? e.message,
        ),
      );
      return section;
    }
    for (final diag in diags.sorted) {
      final where = diag.span == null
          ? diag.path
          : '${diag.span!.sourceUrl?.toFilePath() ?? ''}:'
                '${diag.span!.start.line + 1}';
      if (diag.severity == Severity.error) {
        section.error(diag.message, path: where, hint: diag.hint);
      } else {
        section.warning(diag.message, path: where, hint: diag.hint);
      }
    }
    if (config.launch != LaunchMode.function) {
      section.info(msg.doctorLaunchNotUsed(config.launch.name));
      return section;
    }
    final launch = dart.launch;
    if (launch == null) return section;
    section.ok(msg.doctorLaunchOk(launch.function, launch.location));
    if (dart.presets.isNotEmpty && !launch.callsWrap) {
      final names = dart.presets.keys.toList()..sort();
      section.warning(
        msg.doctorLaunchNoWrap(launch.function, names.join(', ')),
        path: launch.location,
        hint: msg.doctorLaunchNoWrapHint,
      );
    }
    return section;
  }

  /// [text] read as JSON with comments and trailing commas, as VS Code
  /// allows in settings. Null when it is not valid even so.
  Object? _jsonc(String text) {
    final plain = _withoutComments(
      text,
    ).replaceAllMapped(RegExp(r',(\s*[}\]])'), (m) => m.group(1)!);
    try {
      return jsonDecode(plain);
    } on FormatException {
      return null;
    }
  }

  /// The scenario and flow directories that `yaml.schemas` does not map to
  /// [schemaPath]. Flows count only when their directory exists.
  List<String> _unmappedDirs(Object? schemas) {
    String clean(String path) =>
        path.replaceAll(r'\', '/').replaceFirst(RegExp(r'^\.?/'), '');
    final globs = <String>[];
    if (schemas is Map) {
      for (final MapEntry(:key, :value) in schemas.entries) {
        if (clean('$key') != schemaPath) continue;
        if (value is String) globs.add(clean(value));
        if (value is List) globs.addAll(value.whereType<String>().map(clean));
      }
    }
    bool covered(String dir) =>
        globs.any((g) => g.startsWith('**') || g.startsWith('$dir/'));
    return [
      if (!covered(config.scenarios)) config.scenarios,
      if (_isDir(config.flows) && !covered(config.flows)) config.flows,
    ];
  }

  DoctorSection editor() {
    final section = DoctorSection(msg.doctorSectionEditor);
    const settings = '.vscode/settings.json';
    final snippet = const JsonEncoder.withIndent(
      '  ',
    ).convert(vscodeSettings(config));
    final text = _read(settings, section, optional: true);
    if (text == null) {
      if (!File(_abs(settings)).existsSync()) {
        section.warning(
          msg.doctorVscodeMissing,
          path: settings,
          hint: msg.doctorVscodeHint(snippet),
        );
      }
    } else if (_jsonc(text) case final Map<String, dynamic> json?) {
      final missing = _unmappedDirs(json['yaml.schemas']);
      if (missing.isEmpty) {
        section.ok(msg.doctorVscodeOk(settings));
      } else {
        section.warning(
          msg.doctorVscodeNotMapped(missing.join(', ')),
          path: settings,
          hint: msg.doctorVscodeHint(snippet),
        );
      }
    } else if (_jsonc(text) == null) {
      section.warning(
        msg.doctorVscodeInvalid,
        path: settings,
        hint: msg.doctorVscodeHint(snippet),
      );
    } else {
      section.warning(
        msg.doctorVscodeNoSchema,
        path: settings,
        hint: msg.doctorVscodeHint(snippet),
      );
    }
    if (!File(_abs(schemaPath)).existsSync()) {
      section.info(
        msg.doctorSchemaMissing(schemaPath),
        path: schemaPath,
        hint: msg.doctorSchemaMissingHint,
      );
    }
    return section;
  }

  /// Whether git ignores [path] (`git check-ignore`, which reads every
  /// .gitignore and the global excludes). Null when git is not installed
  /// or the project is not in a repository.
  /// Set once git could not answer, so that the rest of the run reads the
  /// .gitignore instead of waiting for git again for every file.
  var _gitUnusable = false;

  Future<bool?> _gitIgnored(String path, {required bool isDir}) async {
    if (_gitUnusable) return null;
    try {
      final result = await runWithTimeout('git', [
        '-C',
        root,
        'check-ignore',
        '-q',
        // Also for files git already tracks: a pattern that matches them
        // still keeps new ones out of commits.
        '--no-index',
        '--',
        isDir ? '$path/' : path,
      ], const Duration(seconds: 20));
      return switch (result.exitCode) {
        0 => true,
        1 => false,
        // Not a repository, or another failure that the next file would
        // hit as well.
        _ => _giveUpOnGit(),
      };
    } on ProcessException {
      return _giveUpOnGit();
    } on TimeoutException {
      return _giveUpOnGit();
    }
  }

  bool? _giveUpOnGit() {
    _gitUnusable = true;
    return null;
  }

  Future<DoctorSection> gitignore() async {
    final section = DoctorSection(msg.doctorSectionGitignore);
    const path = '.gitignore';
    List<String>? patterns;
    // Without git, only the project's own .gitignore is read.
    Future<bool> ignored(String target, {required bool isDir}) async {
      final byGit = await _gitIgnored(target, isDir: isDir);
      if (byGit != null) return byGit;
      patterns ??= [
        for (final line in (_read(path, section, optional: true) ?? '').split(
          '\n',
        ))
          if (line.trim().isNotEmpty &&
              !line.trim().startsWith('#') &&
              !line.trim().startsWith('!'))
            line.trim(),
      ];
      return _ignored(patterns!, target, isDir: isDir);
    }

    Future<void> expectIgnored(
      String target,
      bool shouldIgnore,
      String entry, {
      required bool isDir,
      List<String>? files,
    }) async {
      // Every file asked about must agree; the first ones that do not are
      // named.
      final wrong = <String>[];
      for (final file in files ?? [target]) {
        final isIgnored = await ignored(file, isDir: files == null && isDir);
        if (isIgnored != shouldIgnore) wrong.add(file);
      }
      final named = wrong.isNotEmpty && files != null
          ? [...wrong.take(3), if (wrong.length > 3) '...'].join(', ')
          : target;
      if (wrong.isEmpty) {
        section.ok(
          shouldIgnore
              ? msg.doctorIgnoredOk(target)
              : msg.doctorNotIgnoredOk(target),
        );
      } else if (shouldIgnore) {
        section.warning(
          msg.doctorNotIgnored(named),
          path: path,
          hint: msg.doctorNotIgnoredHint(entry),
        );
      } else {
        section.warning(
          msg.doctorIgnoredButCommitted(named),
          path: path,
          hint: msg.doctorIgnoredButCommittedHint,
        );
      }
    }

    final output = p.posix.normalize(config.output);
    // Asked for the test files `generate` writes, not only the directory:
    // a rule such as `*.dart` ignores the files but not the directory, and
    // one for a single file misses the rest. With no scenario yet, the
    // directory is asked about.
    final planned = _plannedTests(section);
    await expectIgnored(
      output,
      !config.commitTests,
      '/$output/',
      isDir: true,
      files: planned == null || planned.isEmpty ? null : planned,
    );
    await expectIgnored(
      config.idsDart,
      !config.commitIds,
      '/${config.idsDart}',
      isDir: false,
    );
    final schemaDir = p.posix.dirname(schemaPath);
    if (await ignored(schemaDir, isDir: true)) {
      section.ok(msg.doctorIgnoredOk(schemaDir));
    } else {
      section.info(
        msg.doctorSchemaNotIgnored(schemaDir),
        path: path,
        hint: msg.doctorSchemaNotIgnoredHint('/$schemaDir/'),
      );
    }
    if (verbose) {
      if (_gitUnusable) {
        section.info(msg.doctorGitNotUsed(path));
      } else {
        _addExecutable(section, 'git');
      }
    }
    return section;
  }
}

/// Whether one of [patterns] (lines of the root .gitignore) ignores
/// [target] or a directory that holds it. Only literal paths are
/// understood (`dir`, `/dir`, `dir/`, `/dir/`, `dir/**`, `**/dir`); patterns
/// with other wildcards are not matched.
bool _ignored(List<String> patterns, String target, {required bool isDir}) {
  final parts = target.split('/');
  for (var raw in patterns) {
    var pattern = raw;
    if (pattern.endsWith('/**')) {
      pattern = pattern.substring(0, pattern.length - 3);
    }
    final dirOnly = pattern.endsWith('/');
    if (dirOnly) pattern = pattern.substring(0, pattern.length - 1);
    var anyDepth = false;
    if (pattern.startsWith('**/')) {
      pattern = pattern.substring(3);
      anyDepth = true;
    }
    // A pattern with a slash (other than at the end) is relative to the
    // root; one without matches at any depth.
    final anchored = pattern.startsWith('/') || pattern.contains('/');
    if (pattern.startsWith('/')) pattern = pattern.substring(1);
    if (pattern.isEmpty || pattern.contains('*')) continue;
    for (var i = 1; i <= parts.length; i++) {
      // A directory-only pattern cannot match the file itself.
      if (dirOnly && i == parts.length && !isDir) continue;
      if (anchored && !anyDepth) {
        if (parts.take(i).join('/') == pattern) return true;
      } else {
        final segments = pattern.split('/');
        if (i >= segments.length &&
            parts.sublist(i - segments.length, i).join('/') == pattern) {
          return true;
        }
      }
    }
  }
  return false;
}

/// [text] without `//` and `/* */` comments (Gradle, Java, Kotlin and
/// Objective-C), so that a commented-out setting does not count. Text in
/// string literals is kept, so `"https://..."` stays whole.
///
/// In Kotlin ([kotlin]), a `\` in a `"""` string is not an escape.
String _withoutComments(String text, {bool kotlin = false}) {
  final out = StringBuffer();
  // The open quote: `'` or `"`, which ends at the line's end at the latest,
  // or `'''` / `"""`, which may span lines (as in [_stringRanges]).
  String? quote;
  var i = 0;
  while (i < text.length) {
    final c = text[i];
    final next = i + 1 < text.length ? text[i + 1] : '';
    if (quote != null) {
      if (c == r'\' && next.isNotEmpty && !(kotlin && quote.length == 3)) {
        out.write('$c$next');
        i += 2;
        continue;
      }
      if (text.startsWith(quote, i)) {
        out.write(quote);
        i += quote.length;
        quote = null;
        continue;
      }
      out.write(c);
      if (c == '\n' && quote.length == 1) quote = null;
      i++;
    } else if (c == '/' && next == '/') {
      final end = text.indexOf('\n', i);
      if (end < 0) break;
      i = end;
    } else if (c == '/' && next == '*') {
      final end = text.indexOf('*/', i + 2);
      if (end < 0) break;
      // Keep line breaks, so that line-based matches still work.
      out.write('\n' * '\n'.allMatches(text.substring(i, end)).length);
      i = end + 2;
    } else if (c == '"' || c == "'") {
      quote = text.startsWith(c * 3, i) ? c * 3 : c;
      out.write(quote);
      i += quote.length;
    } else {
      out.write(c);
      i++;
    }
  }
  return out.toString();
}

/// The matches of [pattern] in [text] that start outside string literals,
/// so that a setting quoted in a string, such as
/// `def x = 'testInstrumentationRunner "..."'`, does not count.
List<RegExpMatch> _codeMatches(
  RegExp pattern,
  String text, {
  bool kotlin = false,
}) {
  final strings = _stringRanges(text, kotlin: kotlin);
  return [
    for (final m in pattern.allMatches(text))
      if (!strings.any((r) => m.start > r.$1 && m.start < r.$2)) m,
  ];
}

/// The string literals in [text] (Gradle, Kotlin, Java), as the index of the
/// opening quote and the index after the closing one: `'...'` and `"..."`
/// end at the line's end at the latest, `"""..."""` and `'''...'''` may
/// span lines. In Kotlin ([kotlin]), a `\` in a `"""` string is not an
/// escape. Comments must already be removed.
List<(int, int)> _stringRanges(String text, {bool kotlin = false}) {
  final ranges = <(int, int)>[];
  var i = 0;
  while (i < text.length) {
    final c = text[i];
    if (c != '"' && c != "'") {
      i++;
      continue;
    }
    final start = i;
    final triple = text.startsWith(c * 3, i);
    i += triple ? 3 : 1;
    while (i < text.length) {
      if (text[i] == r'\' && !(kotlin && triple)) {
        i += 2;
        continue;
      }
      if (triple ? text.startsWith(c * 3, i) : text[i] == c) {
        i += triple ? 3 : 1;
        break;
      }
      if (!triple && text[i] == '\n') break;
      i++;
    }
    ranges.add((start, i));
  }
  return ranges;
}

/// The text between the braces of the first block whose [header] (ending
/// with `{`) is outside string literals in [text], or null.
String? _blockBody(String text, RegExp header, {bool kotlin = false}) {
  final match = _codeMatches(header, text, kotlin: kotlin).firstOrNull;
  if (match == null) return null;
  final strings = _stringRanges(text, kotlin: kotlin);
  var depth = 1;
  for (var i = match.end; i < text.length; i++) {
    final inString = strings.any((r) => i >= r.$1 && i < r.$2);
    if (inString) continue;
    if (text[i] == '{') depth++;
    if (text[i] == '}' && --depth == 0) return text.substring(match.end, i);
  }
  return null;
}
