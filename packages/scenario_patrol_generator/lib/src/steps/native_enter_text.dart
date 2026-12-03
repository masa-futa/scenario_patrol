import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../model/native_selector.dart';
import '../model/values.dart';
import 'native_tap.dart';
import 'step_definition.dart';

/// `nativeEnterText: { target, text }` →
/// `await $.platform.mobile.enterText(<MobileSelector>, text: ...)`: types
/// into an OS text field.
class NativeEnterTextDefinition extends StepDefinition {
  const NativeEnterTextDefinition();

  @override
  String get name => 'nativeEnterText';
  @override
  String get example =>
      'nativeEnterText: { target: { text: Email }, text: user@example.com }';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    if (!ctx.checkMobile(stepNode, name)) return null;
    final target = nativeTarget(
      value!,
      name,
      ctx,
      params: const ['text', 'timeout'],
      requiredParams: const ['text'],
      example: example,
    );
    if (target == null) return null;
    final (selector, nodes) = target;
    final text = ctx.read.text(nodes['text']!, 'text');
    final args = ctx.patrolParams(nodes);
    if (selector == null || text == null || args == null) return null;
    return NativeEnterTextStep(selector, text, args);
  }
}

class NativeEnterTextStep extends ResolvedStep {
  NativeEnterTextStep(this.target, this.text, this.args);
  final NativeSelector target;
  final DartText text;
  final Map<String, DartValue> args;

  @override
  Set<String> get env => {...target.env, ...text.env};

  @override
  Set<String> get envInFailures => env;

  @override
  String emit(EmitContext ctx) {
    final named = namedArgs(args, ctx);
    return 'await \$.platform.mobile.enterText('
        '${target.toDart(NativeTarget.mobile, ctx)}, '
        'text: ${text.toDart(ctx)}${named.isEmpty ? '' : ', $named'});';
  }
}
