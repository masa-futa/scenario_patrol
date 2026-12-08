import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../model/values.dart';
import '../resolver/patrol_api.dart';
import '../resolver/values.dart';
import '../validator/diagnostic.dart';
import 'step_definition.dart';

/// `platform: <method>` / `platform: { <method>: <args> }`: calls a
/// `$.platform` method of the patrol package the project resolves
/// (ADR 0002).
///
/// Methods of `$.platform.mobile` work on Android and iOS. Methods that only
/// `$.platform.android`, `$.platform.ios`, `$.platform.web` or
/// `$.platform.macos` has need `platforms` to be that platform alone; a
/// scenario for web or macOS alone calls that platform's automator first.
class PlatformStepDefinition extends StepDefinition {
  const PlatformStepDefinition();

  @override
  String get name => 'platform';
  @override
  String get example => 'platform: enableWifi';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    final node = value!;
    final YamlNode nameNode;
    final YamlNode? argsNode;
    if (node is YamlMap) {
      if (node.length != 1) {
        ctx.diags.error(
          ctx.msg.expectedMap('"platform"'),
          span: spanOf(node),
          hint: ctx.msg.exampleHint(
            'platform: { tapOnNotificationByIndex: 0 }',
          ),
        );
        return null;
      }
      nameNode = node.nodes.keys.single as YamlNode;
      argsNode = node.nodes.values.single;
    } else {
      nameNode = node;
      argsNode = null;
    }
    final method = ctx.read.string(nameNode, 'platform');
    if (method == null) return null;
    final api = ctx.patrolApi(nameNode);
    if (api == null) return null;

    final String automator;
    final NativeMethod definition;
    final step = 'platform: $method';
    final web = api.web[method];
    final macos = api.macos[method];
    if (web != null && ctx.runsOnlyOn(Platform.web)) {
      // A scenario for web alone calls `$.platform.web`, also for a method
      // `$.platform.mobile` has too (`enableDarkMode`, `tap`, ...).
      (automator, definition) = ('web', web);
    } else if (macos != null && ctx.runsOnlyOn(Platform.macos)) {
      (automator, definition) = ('macos', macos);
    } else if (api.mobile[method] case final m?) {
      if (!ctx.checkMobile(stepNode, step)) return null;
      automator = 'mobile';
      definition = m;
    } else {
      final android = api.android[method];
      final ios = api.ios[method];
      if (android != null && ios != null) {
        if (ctx.runsOnlyOn(Platform.android)) {
          (automator, definition) = ('android', android);
        } else if (ctx.runsOnlyOn(Platform.ios)) {
          (automator, definition) = ('ios', ios);
        } else {
          ctx.diags.error(
            ctx.msg.platformMethodPerPlatform(method),
            span: spanOf(stepNode),
          );
          return null;
        }
      } else if (android != null) {
        if (!ctx.checkOnly(stepNode, step, Platform.android)) return null;
        (automator, definition) = ('android', android);
      } else if (ios != null) {
        if (!ctx.checkOnly(stepNode, step, Platform.ios)) return null;
        (automator, definition) = ('ios', ios);
      } else if (web != null && macos != null) {
        ctx.diags.error(
          ctx.msg.platformMethodWebOrMacos(method),
          span: spanOf(stepNode),
        );
        return null;
      } else if (web != null) {
        if (!ctx.checkOnly(stepNode, step, Platform.web)) return null;
        (automator, definition) = ('web', web);
      } else if (macos != null) {
        if (!ctx.checkOnly(stepNode, step, Platform.macos)) return null;
        (automator, definition) = ('macos', macos);
      } else {
        ctx.diags.error(
          ctx.msg.unknownPlatformMethod(method, api.version),
          span: spanOf(nameNode),
          suggestions: suggest(method, api.allMethods),
        );
        return null;
      }
    }

    final args = _arguments(definition, argsNode, nameNode, ctx);
    if (args == null) return null;
    return PlatformStep(automator, definition, args.$1, args.$2);
  }

  /// The argument values by parameter name, and the env values they use.
  (Map<String, DartValue>, Set<String>)? _arguments(
    NativeMethod method,
    YamlNode? node,
    YamlNode nameNode,
    StepContext ctx,
  ) {
    final params = {for (final p in method.params) p.name: p};
    final env = <String>{};
    final nodes = <String, YamlNode>{};
    final keys = <String, YamlNode>{};
    final positional = method.positional;
    // A map is the argument map, unless the single positional parameter
    // takes a map itself (a selector) and the keys are not all parameters.
    // A scalar positional parameter never takes a map, so a map with a
    // misspelled argument name reports that name.
    final positionalTakesMap =
        positional.length == 1 && positional.single.kind.isSelector;
    final isArgMap =
        node is YamlMap &&
        node.isNotEmpty &&
        (!positionalTakesMap ||
            node.keys.every((k) => params.containsKey(k.toString())));
    if (node == null || (node is YamlScalar && node.value == null)) {
      // No arguments.
    } else if (positional.length == 1 && !isArgMap) {
      // A single positional parameter takes the value directly.
      nodes[positional.single.name] = node;
    } else if (node is YamlMap) {
      for (final MapEntry(:key, :value) in node.nodes.entries) {
        final k = (key as YamlNode).value.toString();
        nodes[k] = value;
        keys[k] = key;
      }
    } else {
      ctx.diags.error(
        ctx.msg.expectedMap('"${method.name}"'),
        span: spanOf(node),
      );
      return null;
    }

    var ok = true;
    for (final k in nodes.keys) {
      if (!params.containsKey(k)) {
        ok = false;
        ctx.diags.error(
          ctx.msg.unknownPlatformArgument(method.name, k),
          span: spanOf(keys[k] ?? nodes[k]!),
          suggestions: suggest(k, params.keys),
        );
      }
    }
    final values = <String, DartValue>{};
    for (final param in method.params) {
      final n = nodes[param.name];
      if (n == null) {
        if (param.required) {
          ok = false;
          ctx.diags.error(
            ctx.msg.missingPlatformArgument(method.name, param.name),
            span: spanOf(node ?? nameNode),
          );
        }
        continue;
      }
      final v = ctx.nativeValue(n, param.name, param.kind, env);
      if (v == null) {
        ok = false;
      } else {
        values[param.name] = v;
      }
    }
    return ok ? (values, env) : null;
  }
}

class PlatformStep extends ResolvedStep {
  PlatformStep(this.automator, this.method, this.args, this.env);

  /// `mobile`, `android`, `ios`, `web` or `macos`.
  final String automator;
  final NativeMethod method;
  final Map<String, DartValue> args;

  @override
  final Set<String> env;

  // A failure of a native method can quote its arguments.
  @override
  Set<String> get envInFailures => env;

  @override
  String emit(EmitContext ctx) {
    final list = [
      for (final p in method.params)
        if (args[p.name] case final v?)
          p.positional ? v.toDart(ctx) : '${p.name}: ${v.toDart(ctx)}',
    ];
    return 'await \$.platform.$automator.${method.name}(${list.join(', ')});';
  }
}
