import 'package:yaml/yaml.dart';

import '../config/config.dart';
import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../model/native_selector.dart';
import '../model/selector.dart';
import '../model/values.dart';
import '../resolver/dart_discovery.dart';
import '../resolver/flows.dart';
import '../resolver/id_catalog.dart';
import '../resolver/patrol_api.dart';
import '../resolver/values.dart';
import '../resolver/widget_types.dart';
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
    required this.patrol,
    FlowLibrary? flows,
    required this.widgetTypes,
    required this.resolveSteps,
  }) : flows = flows ?? FlowLibrary.empty();

  final ValueReader read;
  final IdCatalog catalog;
  final DartDiscovery dart;
  final ScenarioPatrolConfig config;

  /// The platforms the step runs on; null means all.
  final Set<Platform>? platforms;

  /// The native API of the project's patrol package, read on first use.
  final PatrolApiSource patrol;

  /// The project's flows, for `include`.
  final FlowLibrary flows;

  /// The classes the `type` selector can name, read on first use.
  final WidgetTypeSource widgetTypes;

  /// Resolves a list of steps nested in a step (`repeat`, `optional`, ...)
  /// with the same rules as the scenario's own steps.
  final List<StepCall> Function(YamlNode node, String what, StepContext ctx)
  resolveSteps;

  /// This context for steps that run only on [platforms] (`onPlatform`).
  StepContext withPlatforms(Set<Platform>? platforms) => StepContext(
    read: read,
    catalog: catalog,
    dart: dart,
    config: config,
    platforms: platforms,
    patrol: patrol,
    flows: flows,
    widgetTypes: widgetTypes,
    resolveSteps: resolveSteps,
  );

  /// The value of a control-flow step written as a map, or null after an
  /// error that shows [example].
  YamlMap? stepMap(YamlNode node, String step, String example) {
    if (node is YamlMap) return node;
    diags.error(
      msg.expectedMap('"$step"'),
      span: spanOf(node),
      hint: msg.exampleHint(example),
    );
    return null;
  }

  /// Reads the step list nested under [what] in a control-flow step. An
  /// empty list is an error, since it does nothing. Returns null if the list
  /// or any step in it has an error.
  List<StepCall>? nestedSteps(YamlNode node, String what, {StepContext? ctx}) {
    final errorsBefore = diags.errorCount;
    if (node is! YamlList) {
      diags.error(
        msg.expectedList(what),
        span: spanOf(node),
        hint: msg.exampleHint('$what: [tap: close_banner]'),
      );
      return null;
    }
    if (node.nodes.isEmpty) {
      diags.error(msg.emptyNestedSteps(what), span: spanOf(node));
      return null;
    }
    final calls = resolveSteps(node, what, ctx ?? this);
    return diags.errorCount > errorsBefore ? null : calls;
  }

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
      if (identifierPattern.hasMatch(raw)) {
        return _id(node, raw, shortForm: true);
      }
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
        base = _id(baseNode, id, shortForm: false)?.base;
      case 'text':
        final text = read.text(baseNode, 'text');
        if (text != null) base = TextSelector(text);
      case 'textContains':
        final text = read.text(baseNode, 'textContains');
        if (text != null) base = TextContainsSelector(text);
      case 'type':
        base = _type(baseNode);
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

  /// Resolves an identifier from the catalog. [shortForm] is true for a
  /// bare string such as `tap: ok`, which might have been meant as visible
  /// text.
  ///
  /// An unknown name with a close match is most likely a typo, so the error
  /// suggests the match. Without one, the name is most likely a new
  /// identifier the writer needs an engineer to add (#33), so the error says
  /// that first.
  FlutterSelector? _id(YamlNode node, String id, {required bool shortForm}) {
    if (catalog.contains(id)) {
      catalog.markUsed(id, spanOf(node)?.sourceUrl?.toFilePath(windows: false));
      return FlutterSelector(IdSelector(id));
    }
    final suggestions = suggest(id, catalog.byName.keys);
    final String? hint;
    if (suggestions.isNotEmpty) {
      hint = shortForm ? msg.textLooksLikeIdentifier(id) : null;
    } else {
      hint = msg.newIdentifierHint(id, catalog.path, orText: shortForm);
    }
    diags.error(
      msg.unknownIdentifier(id, catalog.path),
      span: spanOf(node),
      suggestions: suggestions,
      hint: hint,
    );
    return null;
  }

  /// A Dart class name: no type arguments, not private.
  static final _className = RegExp(r'^[A-Za-z$][\w$]*$');

  /// Resolves `type: ElevatedButton` to the class and the library that
  /// generated code imports for it (#46). Flutter's material and cupertino
  /// libraries and the app's `lib/` are searched, so a misspelled name is
  /// an error; a class of another package cannot be imported and is
  /// reported the same way.
  TypeSelector? _type(YamlNode node) {
    final name = read.string(node, 'type');
    if (name == null) return null;
    if (!_className.hasMatch(name)) {
      diags.error(msg.invalidTypeName(name), span: spanOf(node));
      return null;
    }
    final types = widgetTypes.types;
    if (types == null) {
      final error = widgetTypes.readError;
      diags.error(
        error == null
            ? msg.flutterNotFound
            : msg.flutterUnreadable(error.pathText, error.reasonText),
        span: spanOf(node),
      );
      return null;
    }
    final found = types.named(name);
    if (found.isEmpty) {
      diags.error(
        msg.unknownWidgetType(name),
        span: spanOf(node),
        suggestions: suggest(name, types.names),
        hint: msg.unknownWidgetTypeHint,
      );
      return null;
    }
    if (found.length > 1) {
      diags.error(
        msg.ambiguousWidgetType(name, [for (final t in found) t.location]),
        span: spanOf(node),
        hint: msg.typeUseIdHint,
      );
      return null;
    }
    final type = found.single;
    if (type.isAbstract) {
      diags.error(
        msg.abstractWidgetType(name, type.location),
        span: spanOf(node),
      );
      return null;
    }
    if (type.isGeneric) {
      diags.error(
        msg.genericWidgetType(name, type.location),
        span: spanOf(node),
        hint: msg.typeUseIdHint,
      );
      return null;
    }
    final library = type.library;
    if (library == null) {
      diags.error(
        msg.widgetTypeNoPackage(name, type.location),
        span: spanOf(node),
      );
      return null;
    }
    return TypeSelector(name, library, fromFlutter: type.fromFlutter);
  }

  /// Reports a text field target given as visible text. Text selectors
  /// leave out what was typed into fields (`shownText`), and a text widget
  /// has no field inside, so such a target can never be found.
  bool checkFieldTarget(YamlNode value, FlutterSelector target, String step) {
    if (target.base is! TextSelector && target.base is! TextContainsSelector) {
      return true;
    }
    final node = value is YamlMap ? (value.nodes['target'] ?? value) : value;
    diags.error(
      msg.fieldByText(step),
      span: spanOf(node),
      hint: msg.fieldByTextHint,
    );
    return false;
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

  /// The patrol API, or null after reporting that patrol was not found.
  PatrolApi? patrolApi(YamlNode node) {
    final api = patrol.api;
    if (api == null) {
      final error = patrol.readError;
      diags.error(
        error == null
            ? msg.patrolNotFound
            : msg.patrolUnreadable(error.pathText, error.reasonText),
        span: spanOf(node),
      );
    }
    return api;
  }

  /// Native steps drive Android and iOS UI: an error when [platforms]
  /// names web or macOS. Returns false on error.
  bool checkMobile(YamlNode stepNode, String step) {
    final desktop = [
      for (final p in platforms ?? const <Platform>{})
        if (p == Platform.web || p == Platform.macos) p.name,
    ];
    if (desktop.isEmpty) return true;
    diags.error(
      msg.nativeNotOnPlatform(step, desktop.join(' / ')),
      span: spanOf(stepNode),
    );
    return false;
  }

  /// Whether [platforms] is exactly [only] (not "all platforms").
  bool runsOnlyOn(Platform only) =>
      platforms != null && platforms!.every((p) => p == only);

  /// An error unless the step runs only on [only]. Returns false on error.
  bool checkOnly(
    YamlNode stepNode,
    String step,
    Platform only, {
    String? hint,
  }) {
    if (runsOnlyOn(only)) return true;
    diags.error(
      msg.platformOnlyStep(step, only.name),
      span: spanOf(stepNode),
      hint: hint,
    );
    return false;
  }

  static const _nativeKeys = ['text', 'textContains', 'id', 'index'];

  /// Reads a selector for OS UI. The short form is always visible text
  /// (ADR 0003), so a snake_case string gets a warning.
  NativeSelector? nativeSelector(YamlNode node, NativeTarget target) {
    final env = <String>{};
    if (node is YamlScalar && node.value != null && node.value is! bool) {
      final raw = read.string(node, 'target');
      if (raw == null) return null;
      if (identifierPattern.hasMatch(raw)) {
        diags.warning(msg.nativeShortLooksLikeId(raw), span: spanOf(node));
      }
      final text = read.text(node, 'target');
      if (text == null) return null;
      return NativeSelector.common({'text': text}, text.env);
    }
    if (node is! YamlMap) {
      diags.error(msg.expectedMap('target'), span: spanOf(node));
      return null;
    }
    if (!checkKeys(
      node,
      diags,
      msg,
      where: 'target',
      allowed: [..._nativeKeys, 'android', 'ios'],
    )) {
      return null;
    }
    final perPlatform = node.containsKey('android') || node.containsKey('ios');
    final common = _nativeKeys.any(node.containsKey);
    if (perPlatform && common) {
      diags.error(msg.nativeSelectorMixed, span: spanOf(node));
      return null;
    }
    if (!perPlatform) {
      if (!['text', 'textContains', 'id'].any(node.containsKey)) {
        diags.error(msg.nativeSelectorNeedsOne, span: spanOf(node));
        return null;
      }
      final fields = <String, DartValue>{};
      var ok = true;
      for (final key in _nativeKeys) {
        final v = node.nodes[key];
        if (v == null) continue;
        final value = key == 'index' ? _intValue(v, key) : read.text(v, key);
        if (value is DartText) env.addAll(value.env);
        if (value == null) {
          ok = false;
        } else {
          fields[key] = value;
        }
      }
      return ok ? NativeSelector.common(fields, env) : null;
    }

    final api = patrolApi(node);
    if (api == null) return null;
    Map<String, DartValue>? side(
      String name,
      Map<String, NativeParamKind> known,
    ) {
      final n = node.nodes[name];
      if (n == null) return null;
      final map = read.map(n, name);
      if (map == null) return null;
      final fields = <String, DartValue>{};
      var ok = true;
      for (final MapEntry(:key, :value) in map.nodes.entries) {
        final field = (key as YamlNode).value.toString();
        final kind = known[field];
        if (kind == null) {
          diags.error(
            msg.unknownSelectorField(field, name),
            span: spanOf(key),
            suggestions: suggest(field, known.keys),
          );
          ok = false;
          continue;
        }
        final v = nativeValue(value, field, kind, env);
        if (v == null) {
          ok = false;
        } else {
          fields[field] = v;
        }
      }
      return ok ? fields : null;
    }

    final android = side('android', api.androidSelectorFields);
    final ios = side('ios', api.iosSelectorFields);
    if ((node.containsKey('android') && android == null) ||
        (node.containsKey('ios') && ios == null)) {
      return null;
    }
    // Each platform the call can run on needs its own selector. A call to
    // one platform's automator always needs that platform's selector, also
    // on macOS, whose automator takes an `IOSSelector`.
    final needed = switch (target) {
      NativeTarget.android => const [Platform.android],
      NativeTarget.ios => const [Platform.ios],
      NativeTarget.mobile => [
        Platform.android,
        Platform.ios,
      ].where((p) => platforms == null || platforms!.contains(p)),
    };
    var ok = true;
    for (final p in needed) {
      if ((p == Platform.android ? android : ios) == null) {
        diags.error(
          msg.nativeSelectorMissingPlatform(p.name),
          span: spanOf(node),
        );
        ok = false;
      }
    }
    return ok ? NativeSelector.perPlatform(android, ios, env) : null;
  }

  DartValue? _intValue(YamlNode node, String what) {
    final i = read.nonNegativeInt(node, what);
    return i == null ? null : DartLiteral('$i');
  }

  /// Reads a value for a native-method parameter or selector field.
  DartValue? nativeValue(
    YamlNode node,
    String what,
    NativeParamKind kind,
    Set<String> env,
  ) {
    switch (kind) {
      case NativeParamKind.string:
        final text = read.text(node, what);
        if (text != null) env.addAll(text.env);
        return text;
      case NativeParamKind.integer:
        return _intValue(node, what);
      case NativeParamKind.decimal:
        final n = read.number(node, what);
        return n == null ? null : DartLiteral(n.toDouble().toString());
      case NativeParamKind.boolean:
        final b = read.boolean(node, what);
        return b == null ? null : DartLiteral('$b');
      case NativeParamKind.duration:
        return read.duration(node);
      case NativeParamKind.mobileSelector:
      case NativeParamKind.androidSelector:
      case NativeParamKind.iosSelector:
        final target = switch (kind) {
          NativeParamKind.androidSelector => NativeTarget.android,
          NativeParamKind.iosSelector => NativeTarget.ios,
          _ => NativeTarget.mobile,
        };
        final s = nativeSelector(node, target);
        if (s == null) return null;
        env.addAll(s.env);
        return NativeSelectorValue(s, target);
      case NativeParamKind.webSelector:
        return webSelector(node, env);
      case NativeParamKind.stringList:
        final list = read.list(node, what);
        if (list == null) return null;
        final items = <DartValue>[];
        var ok = true;
        for (final item in list.nodes) {
          final text = read.text(item, what);
          if (text == null) {
            ok = false;
          } else {
            env.addAll(text.env);
            items.add(text);
          }
        }
        return ok ? DartList(items) : null;
    }
  }

  /// Reads a `WebSelector` for `$.platform.web`. The short form is visible
  /// text, as for OS UI; a map uses the field names of Patrol's
  /// `WebSelector` (`role`, `label`, `testId`, ...).
  DartValue? webSelector(YamlNode node, Set<String> env) {
    if (node is YamlScalar && node.value != null && node.value is! bool) {
      final text = read.text(node, 'target');
      if (text == null) return null;
      env.addAll(text.env);
      return WebSelectorValue({'text': text});
    }
    if (node is! YamlMap) {
      diags.error(msg.expectedMap('target'), span: spanOf(node));
      return null;
    }
    final api = patrolApi(node);
    if (api == null) return null;
    if (node.isEmpty) {
      diags.error(
        msg.webSelectorNeedsOne(api.webSelectorFields.keys.join(' / ')),
        span: spanOf(node),
      );
      return null;
    }
    final fields = <String, DartValue>{};
    var ok = true;
    for (final MapEntry(:key, :value) in node.nodes.entries) {
      final field = (key as YamlNode).value.toString();
      final kind = api.webSelectorFields[field];
      if (kind == null) {
        diags.error(
          msg.unknownSelectorField(field, 'web'),
          span: spanOf(key),
          suggestions: suggest(field, api.webSelectorFields.keys),
        );
        ok = false;
        continue;
      }
      final v = nativeValue(value, field, kind, env);
      if (v == null) {
        ok = false;
      } else {
        fields[field] = v;
      }
    }
    return ok ? WebSelectorValue(fields) : null;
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

/// A native selector used as an argument.
class NativeSelectorValue implements DartValue {
  NativeSelectorValue(this.selector, this.target);
  final NativeSelector selector;
  final NativeTarget target;

  @override
  String toDart(EmitContext ctx) => selector.toDart(target, ctx);
}

/// A `WebSelector` used as an argument.
class WebSelectorValue implements DartValue {
  WebSelectorValue(this.fields);
  final Map<String, DartValue> fields;

  @override
  String toDart(EmitContext ctx) =>
      'WebSelector(${fields.entries.map((e) => '${e.key}: ${e.value.toDart(ctx)}').join(', ')})';
}
