import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// File changes a command makes in the project, checked before any is
/// applied and undone if one fails.
class OutputPlan {
  OutputPlan(this.root);

  /// Absolute path of the project root.
  final String root;

  /// Path relative to [root] (`/` separators) → new content, in order.
  final writes = <String, String>{};

  /// Paths relative to [root] to delete.
  final deletes = <String>[];

  /// The write that failed, if undoing it failed too.
  String? _failedRestore;

  /// Called after each change [apply] makes, with its path. For tests, to
  /// change the project while a plan runs.
  void Function(String path)? afterChange;

  String abs(String relative) => p.join(root, p.joinAll(relative.split('/')));

  /// Planned paths that are not inside the project once symbolic links are
  /// resolved.
  List<String> get outside => [
    for (final path in [...writes.keys, ...deletes])
      if (!isInsideProject(root, abs(path))) path,
  ];

  /// Planned changes that land on the same file once symbolic links are
  /// resolved, as (path, the earlier path): a later write would replace an
  /// earlier one, and a delete would remove a file just written. Either
  /// would also defeat the undo, which keeps one original per path.
  List<(String, String)> get sameFile {
    final seen = <String, String>{};
    final pairs = <(String, String)>[];
    for (final path in [...writes.keys, ...deletes]) {
      final real = realPath(abs(path));
      if (real == null) continue;
      final other = seen[real];
      if (other == null) {
        seen[real] = path;
      } else {
        pairs.add((path, other));
      }
    }
    return pairs;
  }

  /// Applies the plan. A file whose content is already [writes]' is left
  /// alone. If a change fails, the changes made so far are undone and the
  /// [OutputFailure] names the file that failed, and any file that was not
  /// restored.
  ///
  /// A deleted file is first moved aside, next to itself, and removed only
  /// once every change is made, so that undoing puts the same file back.
  /// Directories a write creates are removed again if they are empty.
  void apply() {
    _failedRestore = null;
    leftAside.clear();
    written.clear();
    deleted.clear();
    final done = <_Change>[];
    void attempt(String path, _Change? Function() action) {
      try {
        if (action() case final change?) {
          done.add(change);
          afterChange?.call(path);
        }
      } on FileSystemException catch (e) {
        throw OutputFailure(
          path,
          e,
          notRestored: [?_failedRestore, ..._undo(done)],
        );
      }
    }

    for (final MapEntry(key: path, value: content) in writes.entries) {
      attempt(path, () => _write(path, content));
    }
    for (final path in deletes) {
      attempt(path, () {
        final file = File(abs(path));
        final real = realPath(file.path);
        final aside = _asidePath(file.path);
        file.renameSync(aside);
        return _Change.delete(path, real, aside);
      });
    }
    // Every change is made: the files moved aside are no longer needed.
    for (final change in done) {
      (change.aside == null ? written : deleted).add(change.path);
      if (change.aside case final aside?) {
        try {
          File(aside).deleteSync();
        } on FileSystemException {
          // No command reads it, but it is reported, so it can be removed.
          leftAside.add(aside);
        }
      }
    }
  }

  /// Files moved aside by the last [apply] that could not be deleted
  /// afterwards (#29).
  final List<String> leftAside = [];

  /// Paths the last successful [apply] wrote: new files and files whose
  /// content changed. A write whose content was already there is not one.
  final List<String> written = [];

  /// Paths the last successful [apply] deleted.
  final List<String> deleted = [];

  _Change? _write(String path, String content) {
    final file = File(abs(path));
    final existed = file.existsSync();
    if (existed && file.readAsStringSync() == content) return null;
    final original = existed ? file.readAsBytesSync() : null;
    final created = _missingDirs(file.parent);
    try {
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(content, flush: true);
    } on FileSystemException {
      // This write is the run's own, even half done: undo it as it is.
      try {
        _restore(file, original);
        _removeEmpty(created);
      } on FileSystemException {
        _failedRestore = path;
      }
      rethrow;
    }
    return _Change.write(path, realPath(file.path), original, content, created);
  }

  /// Undoes [done], last change first. A file is put back only if it is
  /// still what this run left there, at the same place: if something else
  /// changed it meanwhile, or a link now leads elsewhere, it is left alone.
  /// Returns the paths that were not restored.
  List<String> _undo(List<_Change> done) {
    final skipped = <String>[];
    for (final change in done.reversed) {
      final file = File(abs(change.path));
      try {
        if (realPath(file.path) != change.real) {
          skipped.add(change.path);
          continue;
        }
        if (change.aside case final aside?) {
          // Deleted: move the same file back, unless the path is taken.
          if (file.existsSync()) {
            skipped.add(change.path);
          } else {
            File(aside).renameSync(file.path);
          }
          continue;
        }
        final current = file.existsSync() ? file.readAsBytesSync() : null;
        if (current == null || !_sameBytes(current, change.written!)) {
          skipped.add(change.path);
          continue;
        }
        _restore(file, change.original);
        _removeEmpty(change.created);
      } on FileSystemException {
        skipped.add(change.path);
      }
    }
    return skipped;
  }

  /// Writes [original] back to [file], or deletes it if it did not exist.
  /// Throws if that fails.
  static void _restore(File file, List<int>? original) {
    if (original == null) {
      if (file.existsSync()) file.deleteSync();
    } else {
      file.writeAsBytesSync(original, flush: true);
    }
  }

  /// [dir] and its ancestors that do not exist yet, deepest first.
  static List<Directory> _missingDirs(Directory dir) {
    final missing = <Directory>[];
    var current = dir;
    while (!current.existsSync()) {
      missing.add(current);
      final parent = current.parent;
      if (parent.path == current.path) break;
      current = parent;
    }
    return missing;
  }

  /// Removes the directories in [dirs] (deepest first) that are empty.
  static void _removeEmpty(List<Directory> dirs) {
    for (final dir in dirs) {
      try {
        dir.deleteSync();
      } on FileSystemException {
        // Not empty (something else wrote there), or already gone.
        return;
      }
    }
  }

  /// A free name next to [path] for keeping a deleted file until the run
  /// succeeds. It does not end in `.dart`, so no command reads it.
  static String _asidePath(String path) {
    final dir = p.dirname(path);
    final name = p.basename(path);
    for (var i = 0; ; i++) {
      final aside = p.join(
        dir,
        '.$name.scenario_patrol-undo${i == 0 ? '' : i}',
      );
      if (FileSystemEntity.typeSync(aside, followLinks: false) ==
          FileSystemEntityType.notFound) {
        return aside;
      }
    }
  }

  static bool _sameBytes(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// A change [OutputPlan.apply] made, with what undoing it needs.
class _Change {
  _Change.write(
    this.path,
    this.real,
    this.original,
    String content,
    this.created,
  ) : written = utf8.encode(content),
      aside = null;
  _Change.delete(this.path, this.real, this.aside)
    : original = null,
      written = null,
      created = const [];

  final String path;

  /// Where [path] led when the change was made.
  final String? real;

  /// Content before a write; null if the file did not exist.
  final List<int>? original;

  /// Content a write left.
  final List<int>? written;

  /// Directories a write created, deepest first.
  final List<Directory> created;

  /// Where a deleted file was moved.
  final String? aside;
}

/// A change in an [OutputPlan] that could not be made.
class OutputFailure implements Exception {
  OutputFailure(this.path, this.cause, {this.notRestored = const []});
  final String path;
  final FileSystemException cause;

  /// Files the run had changed and could not change back.
  final List<String> notRestored;

  /// The OS message, or the exception's own message if there is none.
  String get reason => cause.osError?.message ?? cause.message;
}

/// [path] with symbolic links resolved. For a path that does not exist yet,
/// the links in its nearest existing ancestor are resolved. Null when a link
/// cannot be resolved (it points nowhere, or loops).
String? realPath(String path) {
  try {
    var existing = p.normalize(p.absolute(path));
    final rest = <String>[];
    while (FileSystemEntity.typeSync(existing, followLinks: false) ==
        FileSystemEntityType.notFound) {
      final parent = p.dirname(existing);
      if (parent == existing) break;
      rest.insert(0, p.basename(existing));
      existing = parent;
    }
    return p.joinAll([File(existing).resolveSymbolicLinksSync(), ...rest]);
  } on FileSystemException {
    return null;
  }
}

/// Whether [path] is [root] or inside it, after resolving symbolic links in
/// both (see [realPath]). A link that cannot be resolved counts as outside.
bool isInsideProject(String root, String path) {
  final realRoot = realPath(root);
  final real = realPath(path);
  if (realRoot == null || real == null) return false;
  return p.equals(realRoot, real) || p.isWithin(realRoot, real);
}
