import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../config/config.dart';
import '../model/model.dart';
import '../parser/values.dart';
import '../parser/yaml_source.dart';
import '../validator/diagnostic.dart';
import '../validator/messages.dart';

/// Flow names: lowercase snake_case, like preset names.
final flowNamePattern = RegExp(r'^[a-z][a-z0-9_]*$');

/// Parameter names: what `${name}` can refer to.
final _paramPattern = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');

/// A flow file (`flow`, `params`, `steps`) under `paths.flows`: steps that
/// scenarios reuse with `include`.
///
/// Its steps are resolved for each test file that includes it, against the
/// platforms of the scenarios that do (see `ScenarioResolver`).
class FlowDef {
  FlowDef({
    required this.name,
    required this.source,
    required this.params,
    required this.paramNodes,
    required this.steps,
    required this.includes,
    this.description,
  });

  final String name;
  final YamlSource source;
  String get path => source.path;

  /// Parameter names, in the order written; the generated function takes
  /// them in this order.
  final List<String> params;
  final Map<String, YamlNode> paramNodes;
  final String? description;

  /// The `steps` list.
  final YamlNode steps;

  /// The `include` steps written in [steps], read without resolving them.
  final List<IncludeSite> includes;
}

/// An `include` step as written: the flow it names and its arguments as
/// text. Read before steps are resolved, to work out which flows a test file
/// needs and on which platforms.
class IncludeSite {
  IncludeSite(this.flow, this.args, this.node, {this.only});
  final String flow;
  final Map<String, String> args;

  /// The platform of the `onPlatform` branch the step is in, if any: its
  /// steps are checked for that platform alone.
  final Set<Platform>? only;

  /// The platforms the step runs on, in steps that run on [platforms].
  Set<Platform>? within(Set<Platform>? platforms) => only ?? platforms;

  /// The step, for diagnostics about it.
  final YamlNode node;

  static final _variable = RegExp(r'\$\{([^}]*)\}');
  static final _envName = RegExp(r'^env\.[A-Za-z_][A-Za-z0-9_]*$');

  /// Whether the argument for [param] uses a `--dart-define` value, or one
  /// of [secret] (the caller's parameters that carry one).
  ///
  /// `${...}` is read as `ValueReader.text` reads it, trimmed with
  /// [String.trim], so that whatever it takes for an env value counts here
  /// too.
  bool passesSecret(String param, Set<String> secret) {
    final text = args[param];
    if (text == null) return false;
    for (final m in _variable.allMatches(text)) {
      final expression = m.group(1)!.trim();
      if (_envName.hasMatch(expression) || secret.contains(expression)) {
        return true;
      }
    }
    return false;
  }
}

/// Every `include` step in [node] (a list of steps), at any depth, so that
/// steps nested in other steps are found too.
List<IncludeSite> scanIncludes(YamlNode? node) {
  final sites = <IncludeSite>[];
  void visit(YamlNode n, Set<Platform>? only) {
    if (n is YamlList) {
      for (final item in n.nodes) {
        visit(item, only);
      }
    } else if (n is YamlMap) {
      final key = n.length == 1 ? n.nodes.keys.single as YamlNode : null;
      if (key?.value == 'include') {
        final value = n.nodes.values.single;
        if (value is YamlScalar && value.value is String) {
          sites.add(
            IncludeSite(value.value as String, const {}, n, only: only),
          );
          return;
        }
        final flow = value is YamlMap ? value.nodes['flow'] : null;
        if (value is YamlMap && flow is YamlScalar && flow.value is String) {
          sites.add(
            IncludeSite(
              flow.value as String,
              {
                for (final MapEntry(:key, :value) in value.nodes.entries)
                  if ((key as YamlNode).value != 'flow' && value is YamlScalar)
                    key.value.toString(): value.value?.toString() ?? '',
              },
              n,
              only: only,
            ),
          );
          return;
        }
      }
      // `onPlatform` checks each branch for its platform alone.
      if (key?.value == 'onPlatform' && n.nodes.values.single is YamlMap) {
        final branches = n.nodes.values.single as YamlMap;
        for (final MapEntry(:key, :value) in branches.nodes.entries) {
          final platform = Platform.tryParse(
            (key as YamlNode).value.toString(),
          );
          visit(value, platform == null ? only : {platform});
        }
        return;
      }
      for (final v in n.nodes.values) {
        visit(v, only);
      }
    }
  }

  if (node != null) visit(node, null);
  return sites;
}

/// The flows of a project, read from `paths.flows`.
class FlowLibrary {
  FlowLibrary(this.flows, {this.rejected = const {}, this.dir = 'e2e/flows'});

  /// An empty library, for projects (and tests) without flows.
  FlowLibrary.empty() : this(const {});

  /// Valid flows by name.
  final Map<String, FlowDef> flows;

  /// Names of flows that were found but have errors, so that including
  /// them is not reported again as an unknown flow.
  final Set<String> rejected;

  /// `paths.flows`, for messages.
  final String dir;

  /// Reads every flow file under `paths.flows`. A missing directory is not
  /// an error: a project need not have flows.
  static FlowLibrary load(
    ScenarioPatrolConfig config,
    Diagnostics diags,
    Messages msg,
  ) {
    final flows = <String, FlowDef>{};
    final rejected = <String>{};
    for (final path in flowFiles(config)) {
      final String content;
      try {
        content = File(config.abs(path)).readAsStringSync();
      } on FileSystemException catch (e) {
        diags.error(
          msg.flowUnreadable(path, e.osError?.message ?? e.message),
          path: path,
          hint: msg.unreadableFileHint,
        );
        continue;
      }
      final source = parseYaml(path, content, diags, msg);
      final (name, flow) = _read(source, diags, msg);
      if (name == null) continue;
      final other = flows[name];
      if (other != null) {
        diags.error(
          msg.duplicateFlow(name, other.path),
          span: spanOf((source.root! as YamlMap).nodes['flow']!),
        );
        continue;
      }
      if (flow == null) {
        rejected.add(name);
      } else {
        flows[name] = flow;
      }
    }
    final library = FlowLibrary(flows, rejected: rejected, dir: config.flows);
    library._checkCycles(diags, msg);
    return library;
  }

  /// Reads one flow file. Returns its name (null when it has none) and the
  /// flow (null when the file has errors).
  static (String?, FlowDef?) _read(
    YamlSource source,
    Diagnostics diags,
    Messages msg,
  ) {
    final root = source.root;
    if (root == null) return (null, null);
    final read = ValueReader(diags, msg);
    final top = read.map(root, source.path);
    if (top == null) return (null, null);
    var ok = checkKeys(
      top,
      diags,
      msg,
      where: msg.flowWhere,
      allowed: const ['flow', 'description', 'params', 'steps'],
      required: const ['flow', 'steps'],
    );
    String? name;
    if (top.nodes['flow'] case final n?) {
      name = read.string(n, 'flow');
      if (name != null && !flowNamePattern.hasMatch(name)) {
        diags.error(msg.flowNameFormat(name), span: spanOf(n));
        name = null;
      }
    }
    String? description;
    if (top.nodes['description'] case final n?) {
      description = read.string(n, 'description');
      ok &= description != null;
    }
    final params = <String>[];
    final paramNodes = <String, YamlNode>{};
    if (top.nodes['params'] case final n?) {
      if (n is! YamlList) {
        diags.error(msg.flowParamsValue, span: spanOf(n));
        ok = false;
      } else {
        for (final item in n.nodes) {
          final value = item is YamlScalar ? item.value : null;
          if (value is! String || !_paramPattern.hasMatch(value)) {
            diags.error(
              msg.flowParamFormat(item is YamlScalar ? item.span.text : ''),
              span: spanOf(item),
            );
            ok = false;
          } else if (value == 'flow') {
            // `flow` names the flow in `include`, so it cannot be an
            // argument too.
            diags.error(msg.flowParamReserved(value), span: spanOf(item));
            ok = false;
          } else if (paramNodes.containsKey(value)) {
            diags.error(msg.duplicateFlowParam(value), span: spanOf(item));
            ok = false;
          } else {
            params.add(value);
            paramNodes[value] = item;
          }
        }
      }
    }
    final steps = top.nodes['steps'];
    if (steps != null && read.list(steps, 'steps') == null) ok = false;
    if (!ok || name == null || steps == null) return (name, null);
    return (
      name,
      FlowDef(
        name: name,
        source: source,
        params: params,
        paramNodes: paramNodes,
        steps: steps,
        includes: scanIncludes(steps),
        description: description,
      ),
    );
  }

  /// Names of flows that include themselves, directly or through others.
  final Set<String> circular = {};

  /// Reports each cycle of includes once, at the step that closes it.
  void _checkCycles(Diagnostics diags, Messages msg) {
    final done = <String>{};
    final stack = <String>[];
    void visit(String name) {
      stack.add(name);
      for (final site in flows[name]!.includes) {
        final target = site.flow;
        if (!flows.containsKey(target) || done.contains(target)) continue;
        final at = stack.indexOf(target);
        if (at >= 0) {
          final chain = [...stack.sublist(at), target];
          circular.addAll(stack.sublist(at));
          diags.error(
            msg.circularInclude(chain.join(' → ')),
            span: spanOf(site.node),
          );
          continue;
        }
        visit(target);
      }
      stack.removeLast();
      done.add(name);
    }

    for (final name in flows.keys.toList()..sort()) {
      if (!done.contains(name)) visit(name);
    }
  }
}

/// Flow files under `paths.flows`, relative to the project root, sorted.
/// When `paths.scenarios` is inside it, the scenario files are left out.
List<String> flowFiles(ScenarioPatrolConfig config) {
  final dir = Directory(config.abs(config.flows));
  if (config.flows == config.scenarios || !dir.existsSync()) return const [];
  final skip = p.posix.isWithin(config.flows, config.scenarios)
      ? config.scenarios
      : null;
  return [
    for (final entity in dir.listSync(recursive: true))
      if (entity is File && RegExp(r'\.ya?ml$').hasMatch(entity.path))
        if (p.relative(entity.path, from: config.root).replaceAll(r'\', '/')
            case final path when skip == null || !p.posix.isWithin(skip, path))
          path,
  ]..sort();
}

/// What a test file's copy of a flow is resolved against: the platforms of
/// every scenario that includes it (directly or through other flows), and
/// the parameters some caller passes a `--dart-define` value to.
class FlowUse {
  /// Every platform some caller runs on; null means every platform. The
  /// generated function is checked against these, since every caller runs
  /// the same code.
  Set<Platform>? platforms = {};
  final Set<String> secret = {};

  /// The platforms of each scenario that includes the flow, by [_key]. The
  /// flow is also checked against each of them: a check that "every
  /// platform" passes, such as native steps in a web scenario, must not
  /// pass because another scenario has no `platforms`.
  final Map<String, Set<Platform>?> callers = {};

  static String _key(Set<Platform>? platforms) => platforms == null
      ? '*'
      : ([for (final p in platforms) p.name]..sort()).join(',');

  /// Adds the platforms of one caller (null: every platform). Returns
  /// whether anything changed.
  bool addPlatforms(Set<Platform>? more) {
    var changed = false;
    final key = _key(more);
    if (!callers.containsKey(key)) {
      callers[key] = more == null ? null : {...more};
      changed = true;
    }
    final current = platforms;
    if (current == null) return changed;
    if (more == null) {
      platforms = null;
      return true;
    }
    final before = current.length;
    current.addAll(more);
    return changed || current.length != before;
  }

  /// The callers' platform sets other than [platforms] itself, in a fixed
  /// order.
  List<Set<Platform>?> get otherCallers => [
    for (final key in callers.keys.toList()..sort())
      if (key != _key(platforms)) callers[key],
  ];
}

/// Works out, for one test file, which flows it needs and how each is
/// used. [sites] are the file's own `include` steps, each with the
/// platforms of the scenarios it runs in.
///
/// Returns them by name, sorted.
Map<String, FlowUse> flowUses(
  FlowLibrary library,
  List<(IncludeSite, Set<Platform>?)> sites,
) {
  final uses = <String, FlowUse>{};
  final pending = <String>[];
  bool add(IncludeSite site, Set<Platform>? platforms, Set<String> secret) {
    final flow = library.flows[site.flow];
    if (flow == null) return false;
    var changed = !uses.containsKey(site.flow);
    final use = uses.putIfAbsent(site.flow, FlowUse.new);
    changed |= use.addPlatforms(platforms);
    for (final param in flow.params) {
      if (site.passesSecret(param, secret)) changed |= use.secret.add(param);
    }
    return changed;
  }

  for (final (site, platforms) in sites) {
    if (add(site, site.within(platforms), const {})) {
      pending.add(site.flow);
    }
  }
  // Until nothing changes: sets only grow, so this ends, cycles included.
  while (pending.isNotEmpty) {
    final name = pending.removeLast();
    final use = uses[name]!;
    for (final site in library.flows[name]!.includes) {
      var changed = false;
      for (final platforms in [...use.callers.values]) {
        changed |= add(site, site.within(platforms), use.secret);
      }
      if (changed) pending.add(site.flow);
    }
  }
  return {for (final name in uses.keys.toList()..sort()) name: uses[name]!};
}
