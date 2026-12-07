import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../model/values.dart';
import '../resolver/values.dart';
import '../validator/diagnostic.dart';
import 'step_definition.dart';

/// `include: { flow: login, email: ... }` → `await _flow_login($, ...)`:
/// runs the steps of a flow file, generated once per test file as a
/// function. A flow without parameters can be written `include: login`.
class IncludeDefinition extends StepDefinition {
  const IncludeDefinition();

  @override
  String get name => 'include';
  @override
  String get example => 'include: { flow: login, email: "\${env.EMAIL}" }';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    final YamlNode nameNode;
    final YamlMap? map;
    if (value is YamlMap) {
      final flow = value.nodes['flow'];
      if (flow == null) {
        ctx.diags.error(
          ctx.msg.missingKey('flow', '"include"'),
          span: spanOf(value),
          hint: ctx.msg.exampleHint(example),
        );
        return null;
      }
      nameNode = flow;
      map = value;
    } else if (value is YamlScalar && value.value is String) {
      nameNode = value;
      map = null;
    } else {
      ctx.diags.error(
        ctx.msg.includeValue,
        span: spanOf(value!),
        hint: ctx.msg.exampleHint(example),
      );
      return null;
    }
    final name = nameNode is YamlScalar ? nameNode.value : null;
    if (name is! String) {
      ctx.diags.error(ctx.msg.expectedString('flow'), span: spanOf(nameNode));
      return null;
    }
    final flow = ctx.flows.flows[name];
    if (flow == null) {
      // A flow with errors was already reported in its own file.
      if (!ctx.flows.rejected.contains(name)) {
        ctx.diags.error(
          ctx.msg.unknownFlow(name, ctx.flows.dir),
          span: spanOf(nameNode),
          suggestions: suggest(name, ctx.flows.flows.keys),
        );
      }
      return null;
    }

    final args = <String, DartText>{};
    var ok = true;
    for (final MapEntry(:key, :value) in map?.nodes.entries ?? const {}) {
      final arg = (key as YamlNode).value?.toString() ?? '';
      if (arg == 'flow') continue;
      if (!flow.params.contains(arg)) {
        ctx.diags.error(
          ctx.msg.unknownFlowArg(arg, name),
          span: spanOf(key),
          suggestions: suggest(arg, flow.params),
          hint: flow.params.isEmpty
              ? ctx.msg.flowTakesNoArgs(name)
              : ctx.msg.flowParamsHint(name, flow.params.join(', ')),
        );
        ok = false;
        continue;
      }
      final text = value is YamlScalar ? ctx.read.text(value, arg) : null;
      if (text == null) {
        if (value is! YamlScalar) {
          ctx.diags.error(ctx.msg.expectedString(arg), span: spanOf(value));
        }
        ok = false;
        continue;
      }
      args[arg] = text;
    }
    final missing = [
      for (final param in flow.params)
        if (!(map?.containsKey(param) ?? false)) param,
    ];
    if (missing.isNotEmpty) {
      ctx.diags.error(
        ctx.msg.missingFlowArgs(name, missing.join(', ')),
        span: spanOf(map ?? nameNode),
        hint: ctx.msg.exampleHint(
          'include: { flow: $name, '
          '${[for (final p in flow.params) '$p: ...'].join(', ')} }',
        ),
      );
      ok = false;
    }
    if (!ok) return null;
    return IncludeStep(name, [for (final p in flow.params) args[p]!]);
  }
}

class IncludeStep extends ResolvedStep {
  IncludeStep(this.flow, this.args);

  /// The flow's name.
  final String flow;

  /// One value per parameter, in the flow's order.
  final List<DartText> args;

  /// The arguments' run-time values. What the flow's own steps read is
  /// added by the emitter, which knows the flow.
  @override
  Set<String> get env => {for (final a in args) ...a.env};

  @override
  String emit(EmitContext ctx) {
    final values = [
      r'$',
      ?ctx.launchContextVar,
      for (final a in args) a.toDart(ctx),
      // Inside `optional`, the flow's steps report their location too.
      if (ctx.optionalMarker != null) optionalAtParam,
    ];
    return 'await ${flowFunctionName(flow)}(${values.join(', ')});';
  }
}
