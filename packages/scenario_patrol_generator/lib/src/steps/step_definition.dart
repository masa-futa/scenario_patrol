import 'package:yaml/yaml.dart';

import '../config/config.dart';
import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../model/selector.dart';
import '../model/values.dart';
import '../resolver/dart_discovery.dart';
import '../resolver/id_catalog.dart';
import '../resolver/values.dart';
import '../validator/diagnostic.dart';
import '../validator/messages.dart';

/// A built-in step: how its YAML is read and checked.
///
/// Each built-in step lives in its own file under `lib/src/steps/`.
abstract class StepDefinition {
  const StepDefinition();

  /// The YAML name, which is Patrol's method name where one exists.
  String get name;

  /// Whether the step takes a value (`tap: login_submit`) or is written as
  /// its name alone (`launch`).
  bool get takesValue => true;

  /// A one-line example, shown when the value is missing.
  String get example;

  /// Reads [value] (null for a bare name). Reports problems to
  /// [StepContext.diags] and returns null if the step is unusable.
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx);
}

/// What a step needs while it is being resolved.
class StepContext {
  StepContext({
    required this.read,
    required this.catalog,
    required this.dart,
    required this.config,
    required this.platforms,
  });

  final ValueReader read;
  final IdCatalog catalog;
  final DartDiscovery dart;
  final ScenarioPatrolConfig config;

  /// The platforms the step runs on; null means all.
  final Set<Platform>? platforms;

  Diagnostics get diags => read.diags;
  Messages get msg => read.msg;

  static const _selectorKeys = [
    'id',
    'key',
    'text',
    'textContains',
    'type',
    'within',
    'containing',
    'index',
  ];

  /// Reads a Flutter selector: a short string or the detailed map form.
  FlutterSelector? selector(YamlNode node) {
    if (node is YamlScalar && node.value != null && node.value is! bool) {
      final raw = read.string(node, 'target');
      if (raw == null) return null;
      // The string's shape alone decides (ADR 0003).
      if (identifierPattern.hasMatch(raw)) return _id(node, raw);
      final text = read.text(node, 'target');
      return text == null ? null : FlutterSelector(TextSelector(text));
    }
    if (node is! YamlMap) {
      diags.error(msg.expectedMap('target'), span: spanOf(node));
      return null;
    }
    if (!checkKeys(node, diags, msg, where: 'target', allowed: _selectorKeys)) {
      return null;
    }
    final bases = [
      for (final k in const ['id', 'key', 'text', 'textContains', 'type'])
        if (node.containsKey(k)) k,
    ];
    if (bases.isEmpty) {
      diags.error(msg.selectorNeedsOne, span: spanOf(node));
      return null;
    }
    if (bases.length > 1) {
      diags.error(msg.selectorConflict(bases), span: spanOf(node));
      return null;
    }
    final baseKey = bases.single;
    final baseNode = node.nodes[baseKey]!;
    SelectorBase? base;
    switch (baseKey) {
      case 'id' || 'key':
        final id = read.string(baseNode, baseKey);
        if (id == null) return null;
        if (!identifierPattern.hasMatch(id)) {
          diags.error(msg.invalidIdentifierName(id), span: spanOf(baseNode));
          return null;
        }
        base = _id(baseNode, id)?.base;
      case 'text':
        final text = read.text(baseNode, 'text');
        if (text != null) base = TextSelector(text);
      case 'textContains':
        final text = read.text(baseNode, 'textContains');
        if (text != null) base = TextContainsSelector(text);
      case 'type':
        diags.error(msg.selectorTypeNotYet, span: spanOf(baseNode));
    }

    FlutterSelector? within;
    FlutterSelector? containing;
    int? index;
    var ok = base != null;
    if (node.nodes['within'] case final w?) {
      within = selector(w);
      ok &= within != null;
    }
    if (node.nodes['containing'] case final c?) {
      containing = selector(c);
      ok &= containing != null;
    }
    if (node.nodes['index'] case final i?) {
      index = read.nonNegativeInt(i, 'index');
      ok &= index != null;
    }
    if (!ok) return null;
    return FlutterSelector(
      base!,
      within: within,
      containing: containing,
      index: index,
    );
  }

  FlutterSelector? _id(YamlNode node, String id) {
    if (catalog.contains(id)) return FlutterSelector(IdSelector(id));
    diags.error(
      msg.unknownIdentifier(id, catalog.path),
      span: spanOf(node),
      suggestions: suggest(id, catalog.byName.keys),
      hint: msg.textLooksLikeIdentifier(id),
    );
    return null;
  }

  /// Reads a step whose value is either a selector, or a map with the
  /// element under `target` plus named parameters:
  ///
  /// ```yaml
  /// - tap: login_submit
  /// - tap: { target: login_submit, settlePolicy: noSettle }
  /// ```
  ///
  /// Returns the selector and the parameter nodes, or null on error.
  (FlutterSelector, Map<String, YamlNode>)? target(
    YamlNode node,
    String step, {
    List<String> params = const [],
    List<String> requiredParams = const [],
    String? example,
  }) {
    final hasParams =
        node is YamlMap &&
        (node.containsKey('target') ||
            node.keys.any((k) => params.contains(k)));
    if (!hasParams) {
      if (requiredParams.isNotEmpty) {
        diags.error(
          msg.expectedMap('"$step"'),
          span: spanOf(node),
          hint: example == null ? null : msg.exampleHint(example),
        );
        return null;
      }
      final s = selector(node);
      return s == null ? null : (s, const {});
    }
    final map = node;
    if (!checkKeys(
      map,
      diags,
      msg,
      where: '"$step"',
      allowed: ['target', ...params],
      required: ['target', ...requiredParams],
    )) {
      return null;
    }
    final s = selector(map.nodes['target']!);
    if (s == null) return null;
    return (
      s,
      {
        for (final e in map.nodes.entries)
          if ((e.key as YamlNode).value != 'target')
            (e.key as YamlNode).value.toString(): e.value,
      },
    );
  }

  /// Reads Patrol's common named parameters (`settlePolicy`, timeouts, ...).
  /// Returns null if any value is invalid.
  Map<String, DartValue>? patrolParams(Map<String, YamlNode> nodes) {
    final values = <String, DartValue>{};
    var ok = true;
    for (final MapEntry(:key, :value) in nodes.entries) {
      DartValue? v;
      switch (key) {
        case 'settlePolicy':
          final policy = read.choice(value, settlePolicies);
          if (policy != null) v = DartLiteral('SettlePolicy.$policy');
        case 'visibleTimeout' ||
            'settleTimeout' ||
            'timeout' ||
            'dragDuration' ||
            'settleBetweenScrollsTimeout':
          v = read.duration(value);
        case 'hideKeyboard':
          final b = read.boolean(value, key);
          if (b != null) v = DartLiteral('$b');
        case 'maxScrolls':
          final i = read.nonNegativeInt(value, key);
          if (i != null) v = DartLiteral('$i');
        case 'step':
          final n = read.number(value, key);
          if (n != null) v = DartLiteral(n.toDouble().toString());
        case 'scrollDirection':
          final d = read.choice(value, const ['up', 'down', 'left', 'right']);
          if (d != null) v = DartLiteral('AxisDirection.$d');
        default:
          continue;
      }
      if (v == null) {
        ok = false;
      } else {
        values[key] = v;
      }
    }
    return ok ? values : null;
  }
}

/// `name: value, ...` for each entry, in the given order.
String namedArgs(Map<String, DartValue> args, EmitContext ctx) {
  if (args.isEmpty) return '';
  return args.entries.map((e) => '${e.key}: ${e.value.toDart(ctx)}').join(', ');
}
