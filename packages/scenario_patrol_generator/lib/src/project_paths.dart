import 'dart:io';

import 'package:path/path.dart' as p;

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
