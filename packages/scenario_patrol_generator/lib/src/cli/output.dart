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

  /// Applies the plan. A file whose content is already [writes]' is left
  /// alone. If a change fails, the changes made so far are undone and the
  /// [OutputFailure] names the file that failed.
  void apply() {
    // Original content of each changed file; null if it did not exist.
    final undo = <String, List<int>?>{};
    void change(String path, void Function(File file) action) {
      final file = File(abs(path));
      try {
        undo[path] = file.existsSync() ? file.readAsBytesSync() : null;
        action(file);
      } on FileSystemException catch (e) {
        _undo(undo);
        throw OutputFailure(path, e);
      }
    }

    for (final MapEntry(key: path, value: content) in writes.entries) {
      final file = File(abs(path));
      if (file.existsSync() && file.readAsStringSync() == content) continue;
      change(path, (file) {
        file.parent.createSync(recursive: true);
        file.writeAsStringSync(content, flush: true);
      });
    }
    for (final path in deletes) {
      change(path, (file) => file.deleteSync());
    }
  }

  void _undo(Map<String, List<int>?> undo) {
    for (final MapEntry(key: path, value: bytes) in undo.entries) {
      final file = File(abs(path));
      try {
        if (bytes == null) {
          if (file.existsSync()) file.deleteSync();
        } else {
          file.writeAsBytesSync(bytes, flush: true);
        }
      } on FileSystemException {
        // Undo what can be undone; the failure is reported either way.
      }
    }
  }
}

/// A change in an [OutputPlan] that could not be made.
class OutputFailure implements Exception {
  OutputFailure(this.path, this.cause);
  final String path;
  final FileSystemException cause;

  /// The OS message, or the exception's own message if there is none.
  String get reason => cause.osError?.message ?? cause.message;
}

/// Whether [path] is [root] or inside it, after resolving symbolic links in
/// both. For a path that does not exist yet, the links in its nearest
/// existing ancestor are resolved. A link that cannot be resolved (it points
/// nowhere, or loops) counts as outside.
bool isInsideProject(String root, String path) {
  try {
    final realRoot = Directory(root).resolveSymbolicLinksSync();
    var existing = p.normalize(p.absolute(path));
    final rest = <String>[];
    while (FileSystemEntity.typeSync(existing, followLinks: false) ==
        FileSystemEntityType.notFound) {
      final parent = p.dirname(existing);
      if (parent == existing) break;
      rest.insert(0, p.basename(existing));
      existing = parent;
    }
    final real = p.joinAll([
      File(existing).resolveSymbolicLinksSync(),
      ...rest,
    ]);
    return p.equals(realRoot, real) || p.isWithin(realRoot, real);
  } on FileSystemException {
    return false;
  }
}
