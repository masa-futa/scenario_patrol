import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../model/selector.dart';
import '../model/values.dart';
import 'step_definition.dart';

/// `seeText: { target, text }`: waits until the element is visible, then
/// asserts the text it shows, through the `expectText` runtime helper.
class SeeTextDefinition extends StepDefinition {
  const SeeTextDefinition();

  @override
  String get name => 'seeText';
  @override
  String get example => 'seeText: { target: cart_total, text: "¥3,000" }';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    final target = ctx.target(
      value!,
      name,
      params: const ['text', 'timeout'],
      requiredParams: const ['text'],
      example: example,
    );
    if (target == null) return null;
    final (selector, nodes) = target;
    final text = ctx.read.text(nodes['text']!, 'text');
    final args = ctx.patrolParams(nodes);
    if (text == null || args == null) return null;
    return SeeTextStep(selector, text, args);
  }
}

class SeeTextStep extends ResolvedStep {
  SeeTextStep(this.target, this.text, this.args);
  final FlutterSelector target;
  final DartText text;
  final Map<String, DartValue> args;

  @override
  Set<String> get env => {...target.env, ...text.env};

  @override
  String emit(EmitContext ctx) {
    // A failure message must not print a `--dart-define` value, whether the
    // target or the expected text uses it.
    final named = namedArgs({
      ...args,
      if (env.isNotEmpty) 'secret': DartLiteral('true'),
    }, ctx);
    return 'await expectText(${target.toDart(ctx)}, ${text.toDart(ctx)}'
        "${named.isEmpty ? '' : ', $named'});";
  }
}
