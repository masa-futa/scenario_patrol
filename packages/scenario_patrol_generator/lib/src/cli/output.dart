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
  /// [OutputFailure] names the file that failed, and any file that could not
  /// be restored.
  void apply() {
    // Original content of each changed file; null if it did not exist.
    final undo = <String, List<int>?>{};
    void attempt(String path, void Function() action) {
      try {
        action();
      } on FileSystemException catch (e) {
        throw OutputFailure(path, e, notRestored: _undo(undo));
      }
    }

    for (final MapEntry(key: path, value: content) in writes.entries) {
      final file = File(abs(path));
      attempt(path, () {
        final existed = file.existsSync();
        if (existed && file.readAsStringSync() == content) return;
        undo[path] = existed ? file.readAsBytesSync() : null;
        file.parent.createSync(recursive: true);
        file.writeAsStringSync(content, flush: true);
      });
    }
    for (final path in deletes) {
      final file = File(abs(path));
      attempt(path, () {
        undo[path] = file.readAsBytesSync();
        file.deleteSync();
      });
    }
  }

  /// Restores [undo]; returns the paths that could not be restored.
  List<String> _undo(Map<String, List<int>?> undo) {
    final failed = <String>[];
    for (final MapEntry(key: path, value: bytes) in undo.entries) {
      final file = File(abs(path));
      try {
        if (bytes == null) {
          if (file.existsSync()) file.deleteSync();
        } else {
          file.parent.createSync(recursive: true);
          file.writeAsBytesSync(bytes, flush: true);
        }
      } on FileSystemException {
        failed.add(path);
      }
    }
    return failed;
  }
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
