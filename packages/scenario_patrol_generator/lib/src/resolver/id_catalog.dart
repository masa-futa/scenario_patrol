import 'dart:io';

import 'package:source_span/source_span.dart';
import 'package:yaml/yaml.dart';

import '../config/config.dart';
import '../parser/values.dart';
import '../parser/yaml_source.dart';
import '../validator/diagnostic.dart';
import '../validator/messages.dart';

/// Identifier names: lowercase snake_case. Also decides whether a short
/// selector string is an identifier (ADR 0003).
final identifierPattern = RegExp(r'^[a-z][a-z0-9_]*$');

class IdEntry {
  IdEntry(
    this.name,
    this.description,
    this.category,
    this.location, {
    this.span,
  });
  final String name;
  final String description;
  final String category;

  /// `path:line`, for "already defined" messages.
  final String location;

  /// The name in the catalog, for diagnostics about the identifier.
  final FileSpan? span;

  /// 1-based line in the catalog.
  int get line => int.parse(location.substring(location.lastIndexOf(':') + 1));
}

/// `test_ids.yaml`: the single source of identifiers.
class IdCatalog {
  IdCatalog(this.path, this.entries);

  final String path;

  /// In file order.
  final List<IdEntry> entries;

  late final Map<String, IdEntry> byName = {for (final e in entries) e.name: e};

  bool contains(String name) => byName.containsKey(name);

  /// The scenario and flow files whose steps name each identifier, filled in
  /// while scenarios are resolved (for `ids`).
  final Map<String, Set<String>> usedBy = {};

  /// Records that a step in [file] names identifier [name].
  void markUsed(String name, String? file) {
    if (file != null) (usedBy[name] ??= {}).add(file);
  }

  static IdCatalog load(
    ScenarioPatrolConfig config,
    Diagnostics diags,
    Messages msg,
  ) {
    final file = File(config.abs(config.ids));
    if (!file.existsSync()) {
      diags.error(msg.catalogMissing(config.ids), path: config.ids);
      return IdCatalog(config.ids, const []);
    }
    final String content;
    try {
      content = file.readAsStringSync();
    } on FileSystemException catch (e) {
      diags.error(
        msg.catalogUnreadable(config.ids, e.osError?.message ?? e.message),
        path: config.ids,
        hint: msg.unreadableFileHint,
      );
      return IdCatalog(config.ids, const []);
    }
    if (content.trim().isEmpty) return IdCatalog(config.ids, const []);
    final source = parseYaml(config.ids, content, diags, msg, allowEmpty: true);
    final root = source.root;
    if (root == null) return IdCatalog(config.ids, const []);
    final read = ValueReader(diags, msg);
    final top = read.map(root, config.ids);
    if (top == null) return IdCatalog(config.ids, const []);

    final entries = <IdEntry>[];
    final seen = <String, IdEntry>{};
    final constNames = <String, IdEntry>{};
    for (final MapEntry(key: categoryKey, value: categoryNode)
        in top.nodes.entries) {
      final category = (categoryKey as YamlNode).value.toString();
      if (categoryNode is! YamlMap) {
        diags.error(msg.catalogCategory, span: spanOf(categoryNode));
        continue;
      }
      for (final MapEntry(key: idKey, value: descNode)
          in categoryNode.nodes.entries) {
        final keyNode = idKey as YamlNode;
        final name = keyNode.value.toString();
        if (!identifierPattern.hasMatch(name)) {
          diags.error(msg.invalidIdentifierName(name), span: spanOf(keyNode));
          continue;
        }
        final line = keyNode.span.start.line + 1;
        final previous = seen[name];
        if (previous != null) {
          diags.error(
            msg.duplicateIdentifier(name, previous.location),
            span: spanOf(keyNode),
          );
          continue;
        }
        final description = descNode is YamlScalar && descNode.value != null
            ? read.string(descNode, name) ?? ''
            : '';
        final entry = IdEntry(
          name,
          description,
          category,
          '${config.ids}:$line',
          span: spanOf(keyNode),
        );
        // `switch` and `switch_id` both become `TestIds.switchId`.
        final constName = testIdConstName(name);
        final sameConst = constNames[constName];
        if (sameConst != null) {
          diags.error(
            msg.duplicateIdConstName(
              name,
              sameConst.name,
              sameConst.location,
              constName,
            ),
            span: spanOf(keyNode),
          );
          continue;
        }
        constNames[constName] = entry;
        seen[name] = entry;
        entries.add(entry);
      }
    }
    return IdCatalog(config.ids, entries);
  }
}

/// The `TestIds` constant for identifier [snake]: `login_submit` →
/// `loginSubmit`. Dart reserved words get an `Id` suffix (`switch` →
/// `switchId`), and so do `Object`'s members, which a static constant
/// cannot share a name with (`hash_code` → `hashCodeId`).
String testIdConstName(String snake) {
  final parts = snake.split('_').where((s) => s.isNotEmpty).toList();
  final name =
      parts.first +
      parts.skip(1).map((s) => s[0].toUpperCase() + s.substring(1)).join();
  return _reservedConstNames.contains(name) || _objectMembers.contains(name)
      ? '${name}Id'
      : name;
}

const _reservedConstNames = {
  'abstract',
  'as',
  'assert',
  'async',
  'await',
  'base',
  'break',
  'case',
  'catch',
  'class',
  'const',
  'continue',
  'covariant',
  'default',
  'deferred',
  'do',
  'dynamic',
  'else',
  'enum',
  'export',
  'extends',
  'extension',
  'external',
  'factory',
  'false',
  'final',
  'finally',
  'for',
  'function',
  'get',
  'hide',
  'if',
  'implements',
  'import',
  'in',
  'interface',
  'is',
  'late',
  'library',
  'mixin',
  'new',
  'null',
  'of',
  'on',
  'operator',
  'part',
  'required',
  'rethrow',
  'return',
  'sealed',
  'set',
  'show',
  'static',
  'super',
  'switch',
  'sync',
  'this',
  'throw',
  'true',
  'try',
  'type',
  'typedef',
  'var',
  'void',
  'when',
  'while',
  'with',
  'yield',
};

const _objectMembers = {'hashCode', 'runtimeType', 'toString', 'noSuchMethod'};
