import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:watcher/watcher.dart';

import '../config/config.dart';
import '../schema/schema.dart' show schemaPath;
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
/// identifier catalog, custom steps, presets and the launch function,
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
    this.options = const WatchOptions(),
  });

  /// Absolute path of the project root.
  final String root;

  /// Runs `generate` once, printing its diagnostics.
  final WatchRun Function() generate;
  final IOSink out;
  final WatchOptions options;

  final _subscriptions = <StreamSubscription<Object>>[];
  Set<String> _watched = {};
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
      final result = generate();
      _config = result.config;
      if (!result.ok) out.writeln(_msg.watchKept);
      if (!_stopped) await _watch(result.config);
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

  /// Watches the directories [config] reads from. Runs after every run, as
  /// a changed `scenario_patrol.yaml` may move them.
  Future<void> _watch(ScenarioPatrolConfig config) async {
    final recursive = <String>{};
    for (final dir in [
      config.scenarios,
      config.flows,
      ...config.dartSearchDirs,
    ]) {
      recursive.add(p.posix.normalize(dir));
    }
    // A directory inside another is watched with it.
    recursive.removeWhere(
      (d) =>
          recursive.any((o) => o != d && (o == '.' || p.posix.isWithin(o, d))),
    );
    bool covered(String path) => recursive.any(
      (d) => d == '.' || d == path || p.posix.isWithin(d, path),
    );

    // Files outside those, and directories that do not exist yet, are seen
    // from their parent: only its own entries.
    final flat = <String>{'.'};
    final ids = p.posix.dirname(config.ids);
    if (!covered(ids)) flat.add(ids);
    final existing = <String>{};
    for (final dir in recursive) {
      if (Directory(config.abs(dir)).existsSync()) {
        existing.add(dir);
      } else {
        flat.add(p.posix.dirname(dir));
      }
    }
    flat.removeWhere(
      (d) => covered(d) || !Directory(config.abs(d)).existsSync(),
    );

    final wanted = {
      for (final d in existing) 'r:$d',
      for (final d in flat) 'f:$d',
    };
    if (_sameSet(wanted, _watched)) return;
    await _unwatch();
    _watched = wanted;
    for (final dir in existing) {
      final watcher = DirectoryWatcher(config.abs(dir));
      _subscriptions.add(
        watcher.events.listen(
          (e) => changed(_relative(e.path)),
          onError: (Object _) {},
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
        }, onError: (Object _) {}),
      );
    }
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
  bool _relevant(String path) {
    final config = _config ?? ScenarioPatrolConfig(root: root);
    if (path == configFileName || path == 'pubspec.lock') return true;
    if (path == config.ids) return true;
    if (path == config.idsDart || path == schemaPath) return false;
    if (_under(config.output, path)) return false;
    // A directory that was created, deleted or renamed.
    for (final dir in [
      config.scenarios,
      config.flows,
      ...config.dartSearchDirs,
    ]) {
      if (p.posix.normalize(dir) == path) return true;
    }
    final name = p.posix.basename(path);
    // Hidden files: editors' swap files and the copies a run moves aside.
    if (name.startsWith('.')) return false;
    if (RegExp(r'\.ya?ml$').hasMatch(name) &&
        (_under(config.scenarios, path) || _under(config.flows, path))) {
      return true;
    }
    if (name.endsWith('.dart')) {
      return config.dartSearchDirs.any((d) => _under(d, path));
    }
    return false;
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
