import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:watcher/watcher.dart';

import '../config/config.dart';
import '../emitter/test_emitter.dart' show generatedMarker;
import '../schema/schema.dart' show schemaPath;
import '../validator/diagnostic.dart';
import '../validator/messages.dart';

/// What one generation run reports back to [GenerateWatcher].
class WatchRun {
  WatchRun({required this.ok, required this.config});

  /// Whether the files were generated. When false, the diagnostics were
  /// printed and the previous output was left as it was.
  final bool ok;

  /// The configuration the run read, which decides what is watched next.
  final ScenarioPatrolConfig config;
}

/// Options for `generate --watch` that tests set.
class WatchOptions {
  const WatchOptions({
    this.stop,
    this.debounce = const Duration(milliseconds: 300),
    this.onRun,
  });

  /// Stops watching when it completes. Null: Ctrl+C (and SIGTERM where
  /// there is one).
  final Future<void>? stop;

  /// How long to wait after the last change before generating, so that a
  /// burst of saves (an editor writing several files, a `git checkout`)
  /// runs once.
  final Duration debounce;

  /// Called after every run, the first one included, once the files the
  /// run's configuration names are watched.
  final void Function(WatchRun run)? onRun;
}

/// Regenerates when a file generation reads changes: scenarios, flows, the
/// identifier catalog, custom steps, presets and the launch function, the
/// app's `lib/` (widget classes for the `type` selector),
/// `scenario_patrol.yaml` and `pubspec.lock` (which decides the patrol
/// version).
///
/// Each run goes through the same path as `generate`, which builds every
/// output before writing and undoes its changes if a write fails, so a run
/// with errors leaves the previous output as it was.
class GenerateWatcher {
  GenerateWatcher({
    required this.root,
    required this.generate,
    required this.out,
    IOSink? err,
    this.options = const WatchOptions(),
  }) : err = err ?? out;

  /// Absolute path of the project root.
  final String root;

  /// Runs `generate` once, printing its diagnostics.
  final WatchRun Function() generate;
  final IOSink out;

  /// Where a run that could not finish is reported.
  final IOSink err;
  final WatchOptions options;

  final _subscriptions = <StreamSubscription<Object>>[];
  Set<String> _watched = {};

  /// Directories and files the last run reads that did not exist when the
  /// watchers were set up: creating one of their parents matters.
  Set<String> _missing = {};
  ScenarioPatrolConfig? _config;
  Messages get _msg => (_config ?? ScenarioPatrolConfig(root: root)).messages;

  final _changed = <String>{};
  Timer? _timer;
  bool _running = false;
  bool _stopped = false;
  final _done = Completer<void>();

  /// The run started by a change, if one is going on.
  Future<void>? _inFlight;

  /// Generates once, then watches until [WatchOptions.stop] completes or
  /// the process gets Ctrl+C. Returns the exit code: 0 once stopped, as
  /// errors in a run are reported and watching goes on.
  Future<int> run() async {
    final stop = options.stop ?? _signal();
    unawaited(stop.then((_) => _stop()));
    await _generate();
    if (_stopped) return _finish();
    out.writeln(_msg.watchStarted);
    await _done.future;
    return _finish();
  }

  /// Records a change to [path] (relative to [root], `/` separators) and
  /// generates once no change has come for [WatchOptions.debounce].
  /// Changes that do not matter are ignored. Called by the file watchers;
  /// public for tests.
  void changed(String path) {
    if (_stopped || !_relevant(path)) return;
    _changed.add(path);
    _timer?.cancel();
    _timer = Timer(options.debounce, _onQuiet);
  }

  void _onQuiet() {
    // A change during a run is generated after it.
    if (_running || _stopped) return;
    final paths = _changed.toList()..sort();
    _changed.clear();
    if (paths.isEmpty) return;
    out.writeln(_msg.watchChanged(paths));
    final run = _inFlight = _generate();
    unawaited(run.whenComplete(() => _inFlight = null));
  }

  Future<void> _generate() async {
    _running = true;
    try {
      // What the files were before the run, to find changes made before
      // new watchers were ready (#74).
      final before = _snapshot(_loadConfig());
      WatchRun result;
      try {
        result = generate();
      } on Exception catch (e) {
        // A file removed while the run read it (a `git checkout`), for
        // example: say so and wait for the next change.
        err.writeln(_msg.watchRunFailed(_reason(e)));
        result = WatchRun(ok: false, config: _config ?? _loadConfig());
      }
      _config = result.config;
      if (!result.ok) out.writeln(_msg.watchKept);
      if (!_stopped && await _watch(result.config)) {
        final after = _snapshot(result.config);
        for (final path in {...before.keys, ...after.keys}) {
          if (before[path] != after[path]) changed(path);
        }
      }
      options.onRun?.call(result);
    } finally {
      _running = false;
    }
    // Changes that came in during the run.
    if (!_stopped && _changed.isNotEmpty) {
      _timer?.cancel();
      _timer = Timer(options.debounce, _onQuiet);
    }
  }

  Future<void> _stop() async {
    if (_stopped) return;
    _stopped = true;
    _timer?.cancel();
    if (!_done.isCompleted) _done.complete();
  }

  Future<int> _finish() async {
    // A run still setting up its watchers would add them after the
    // watchers are closed, and they would keep the process alive.
    await _inFlight;
    await _unwatch();
    out.writeln(_msg.watchStopped);
    return 0;
  }

  ScenarioPatrolConfig _loadConfig() =>
      ScenarioPatrolConfig.load(root, Diagnostics());

  static String _reason(Exception e) => e is FileSystemException
      ? [e.path, e.osError?.message ?? e.message].whereType<String>().join(': ')
      : e.toString();

  /// The directories [config] reads from, recursively.
  static List<String> _readDirs(ScenarioPatrolConfig config) => [
    for (final dir in [
      config.scenarios,
      config.flows,
      ...config.dartSearchDirs,
      // The app's widget classes, for the `type` selector.
      'lib',
    ])
      p.posix.normalize(dir),
  ];

  /// Modification time and size of every file a run reads, by path.
  Map<String, String> _snapshot(ScenarioPatrolConfig config) {
    final files = <String, String>{};
    void add(File file) {
      final path = _relative(file.path);
      if (!_relevantFor(config, path)) return;
      try {
        final stat = file.statSync();
        if (stat.type == FileSystemEntityType.notFound) return;
        files[path] = '${stat.modified.microsecondsSinceEpoch} ${stat.size}';
      } on FileSystemException {
        // Gone again: not there either way.
      }
    }

    for (final path in [
      configFileName,
      'pubspec.yaml',
      'pubspec.lock',
      config.ids,
    ]) {
      add(File(config.abs(path)));
    }
    for (final dir in _readDirs(config)) {
      final d = Directory(config.abs(dir));
      if (!d.existsSync()) continue;
      try {
        for (final entity in d.listSync(recursive: true, followLinks: false)) {
          if (entity is File) add(entity);
        }
      } on FileSystemException {
        // Unreadable: the run reports it.
      }
    }
    return files;
  }

  /// Watches the directories [config] reads from. Runs after every run, as
  /// a changed `scenario_patrol.yaml` may move them. Returns whether new
  /// watchers were set up.
  Future<bool> _watch(ScenarioPatrolConfig config) async {
    final recursive = _readDirs(config).toSet();
    // A directory inside another is watched with it.
    recursive.removeWhere(
      (d) =>
          recursive.any((o) => o != d && (o == '.' || p.posix.isWithin(o, d))),
    );
    bool covered(String path) => recursive.any(
      (d) => d == '.' || d == path || p.posix.isWithin(d, path),
    );

    bool exists(String dir) => Directory(config.abs(dir)).existsSync();
    // The closest directory of [path] that exists.
    String existingParent(String path) {
      var dir = p.posix.dirname(path);
      while (dir != '.' && !exists(dir)) {
        dir = p.posix.dirname(dir);
      }
      return dir;
    }

    // Files outside those, and directories that do not exist yet, are seen
    // from the closest directory that exists: only its own entries. A
    // created parent is a change (see _relevantFor), and the run after it
    // watches one level further.
    final flat = <String>{'.'};
    final missing = <String>{};
    final existing = <String>{};
    for (final dir in recursive) {
      if (exists(dir)) {
        existing.add(dir);
      } else {
        missing.add(dir);
        flat.add(existingParent(dir));
      }
    }
    if (!covered(config.ids)) {
      final parent = existingParent(config.ids);
      flat.add(parent);
      if (parent != p.posix.dirname(config.ids)) missing.add(config.ids);
    }
    flat.removeWhere((d) => covered(d) || !exists(d));
    _missing = missing;

    final wanted = {
      for (final d in existing) 'r:$d',
      for (final d in flat) 'f:$d',
    };
    if (_sameSet(wanted, _watched)) return false;
    await _unwatch();
    _watched = wanted;
    for (final dir in existing) {
      final watcher = DirectoryWatcher(config.abs(dir));
      _subscriptions.add(
        watcher.events.listen(
          (e) => changed(_relative(e.path)),
          onError: (Object e) => watcherFailed(dir, e),
        ),
      );
      await watcher.ready;
    }
    for (final dir in flat) {
      _subscriptions.add(
        Directory(config.abs(dir)).watch().listen((e) {
          changed(_relative(e.path));
          if (e is FileSystemMoveEvent && e.destination != null) {
            changed(_relative(e.destination!));
          }
        }, onError: (Object e) => watcherFailed(dir, e)),
      );
    }
    return true;
  }

  /// A watcher that failed sees no more changes: say so, and run again,
  /// which sets up every watcher anew and, comparing the files with how
  /// they were before, catches what was missed meanwhile. Called by the
  /// file watchers; public for tests.
  void watcherFailed(String dir, Object error) {
    if (_stopped) return;
    err.writeln(
      _msg.watchWatcherFailed(
        dir,
        error is Exception ? _reason(error) : error.toString(),
      ),
    );
    _watched = {};
    _changed.add(dir);
    _timer?.cancel();
    _timer = Timer(options.debounce, _onQuiet);
  }

  Future<void> _unwatch() async {
    final subscriptions = [..._subscriptions];
    _subscriptions.clear();
    _watched = {};
    await Future.wait(subscriptions.map((s) => s.cancel()));
  }

  /// [root] with symbolic links resolved: some watchers report paths that
  /// way (macOS reports `/private/var/...` for `/var/...`).
  late final String _realRoot = () {
    try {
      return Directory(root).resolveSymbolicLinksSync();
    } on FileSystemException {
      return root;
    }
  }();

  String _relative(String path) {
    final from = p.isWithin(root, path) || !p.isWithin(_realRoot, path)
        ? root
        : _realRoot;
    return p.relative(path, from: from).replaceAll(r'\', '/');
  }

  /// Whether a change to [path] can change what `generate` produces. The
  /// files it writes do not, or every run would start another.
  bool _relevant(String path) =>
      _relevantFor(_config ?? ScenarioPatrolConfig(root: root), path);

  bool _relevantFor(ScenarioPatrolConfig config, String path) {
    // pubspec.yaml: the package name (the `type` selector's imports) and
    // patrol's test_directory and package_name (test names).
    if (path == configFileName ||
        path == 'pubspec.yaml' ||
        path == 'pubspec.lock') {
      return true;
    }
    if (path == config.ids) return true;
    if (path == config.idsDart || path == schemaPath) return false;
    final name = p.posix.basename(path);
    // Generated tests. Only them: the output directory may hold inputs
    // too (`output: .`), hand-written `_test.dart` files with custom steps
    // included.
    if (_isGeneratedTest(config, path)) return false;
    // A directory that was created, deleted or renamed, or a parent of one
    // that did not exist.
    for (final dir in _readDirs(config)) {
      if (dir == path) return true;
    }
    if (_missing.any((m) => p.posix.isWithin(path, m))) return true;
    // Hidden files: editors' swap files and the copies a run moves aside.
    if (name.startsWith('.')) return false;
    if (RegExp(r'\.ya?ml$').hasMatch(name) &&
        (_under(config.scenarios, path) || _under(config.flows, path))) {
      return true;
    }
    if (name.endsWith('.dart')) {
      return [...config.dartSearchDirs, 'lib'].any((d) => _under(d, path));
    }
    return false;
  }

  /// Whether [path] is a test `generate` writes: one that starts with the
  /// generated header, as custom step discovery tells them apart, or, once
  /// deleted, one that a scenario maps to. (A stale test a run deletes has
  /// no scenario, so its deletion gives one more run, which changes
  /// nothing.)
  bool _isGeneratedTest(ScenarioPatrolConfig config, String path) {
    if (!_under(config.output, path) || !path.endsWith('_test.dart')) {
      return false;
    }
    final file = File(config.abs(path));
    try {
      if (file.existsSync()) {
        final head = file.openSync();
        try {
          final bytes = head.readSync(generatedMarker.length);
          return String.fromCharCodes(bytes) == generatedMarker;
        } finally {
          head.closeSync();
        }
      }
    } on FileSystemException {
      // Unreadable: discovery reports it; count it as a change.
      return false;
    }
    final output = p.posix.normalize(config.output);
    final rest = output == '.' ? path : p.posix.relative(path, from: output);
    final base = rest.substring(0, rest.length - '_test.dart'.length);
    return ['yaml', 'yml'].any(
      (ext) => File(
        config.abs(p.posix.join(config.scenarios, '$base.$ext')),
      ).existsSync(),
    );
  }

  static bool _under(String dir, String path) {
    final d = p.posix.normalize(dir);
    return d == '.' || d == path || p.posix.isWithin(d, path);
  }

  static bool _sameSet(Set<String> a, Set<String> b) =>
      a.length == b.length && a.containsAll(b);

  /// Completes on Ctrl+C, or SIGTERM where there is one. Listening keeps
  /// the signal from ending the process, so a run in progress finishes
  /// its writes first.
  static Future<void> _signal() {
    final stop = Completer<void>();
    final subscriptions = <StreamSubscription<ProcessSignal>>[];
    void onSignal(ProcessSignal _) {
      for (final s in subscriptions) {
        unawaited(s.cancel());
      }
      if (!stop.isCompleted) stop.complete();
    }

    subscriptions.add(ProcessSignal.sigint.watch().listen(onSignal));
    if (!Platform.isWindows) {
      subscriptions.add(ProcessSignal.sigterm.watch().listen(onSignal));
    }
    return stop.future;
  }
}
