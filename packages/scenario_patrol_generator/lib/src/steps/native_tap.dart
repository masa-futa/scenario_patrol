import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../model/native_selector.dart';
import '../model/values.dart';
import '../resolver/values.dart';
import 'step_definition.dart';

/// Reads `step: N` or `step: { target: N, ...params }` for a native step.
/// Returns the selector and the parameter nodes, or null when the step's
/// shape is wrong. The selector is null when only the target is invalid, so
/// callers still check the other parameters.
(NativeSelector?, Map<String, YamlNode>)? nativeTarget(
  YamlNode node,
  String step,
  StepContext ctx, {
  List<String> params = const [],
  List<String> requiredParams = const [],
  String? example,
}) {
  final hasParams = node is YamlMap && node.containsKey('target');
  if (!hasParams) {
    if (requiredParams.isNotEmpty) {
      ctx.diags.error(
        ctx.msg.expectedMap('"$step"'),
        span: spanOf(node),
        hint: example == null ? null : ctx.msg.exampleHint(example),
      );
      return null;
    }
    return (ctx.nativeSelector(node, NativeTarget.mobile), const {});
  }
  if (!checkKeys(
    node,
    ctx.diags,
    ctx.msg,
    where: '"$step"',
    allowed: ['target', ...params],
    required: ['target', ...requiredParams],
  )) {
    return null;
  }
  return (
    ctx.nativeSelector(node.nodes['target']!, NativeTarget.mobile),
    {
      for (final e in node.nodes.entries)
        if ((e.key as YamlNode).value != 'target')
          (e.key as YamlNode).value.toString(): e.value,
    },
  );
}

/// `nativeTap: N` → `await $.platform.mobile.tap(<MobileSelector>)`: taps
/// OS UI (inside a WebView, another app, system settings, ...).
class NativeTapDefinition extends StepDefinition {
  const NativeTapDefinition();

  @override
  String get name => 'nativeTap';
  @override
  String get example => 'nativeTap: { text: Agree and continue }';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    if (!ctx.checkMobile(stepNode, name)) return null;
    final target = nativeTarget(value!, name, ctx, params: const ['timeout']);
    if (target == null) return null;
    final (selector, nodes) = target;
    final args = ctx.patrolParams(nodes);
    if (selector == null || args == null) return null;
    return NativeTapStep(selector, args);
  }
}

class NativeTapStep extends ResolvedStep {
  NativeTapStep(this.target, this.args);
  final NativeSelector target;
  final Map<String, DartValue> args;

  @override
  Set<String> get env => target.env;

  @override
  Set<String> get envInFailures => env;

  @override
  String emit(EmitContext ctx) {
    final named = namedArgs(args, ctx);
    return 'await \$.platform.mobile.tap('
        '${target.toDart(NativeTarget.mobile, ctx)}'
        '${named.isEmpty ? '' : ', $named'});';
  }
}
