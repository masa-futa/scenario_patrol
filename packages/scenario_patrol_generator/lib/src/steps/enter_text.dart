import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../model/selector.dart';
import '../model/values.dart';
import 'step_definition.dart';

/// `enterText: { target, text }` → `await T.enterText(text)`.
///
/// `hideKeyboard` is Patrol's parameter of the same name (default true).
class EnterTextDefinition extends StepDefinition {
  const EnterTextDefinition();

  @override
  String get name => 'enterText';
  @override
  String get example =>
      'enterText: { target: login_email, text: user@example.com }';

  static const params = [
    'text',
    'hideKeyboard',
    'settlePolicy',
    'visibleTimeout',
    'settleTimeout',
  ];

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    final target = ctx.target(
      value!,
      name,
      params: params,
      requiredParams: const ['text'],
      example: example,
    );
    if (target == null) return null;
    final (selector, nodes) = target;
    final field = ctx.checkFieldTarget(value, selector, name);
    final text = ctx.read.text(nodes['text']!, 'text');
    final args = ctx.patrolParams(nodes);
    if (!field || text == null || args == null) return null;
    return EnterTextStep(selector, text, args);
  }
}

class EnterTextStep extends ResolvedStep {
  EnterTextStep(this.target, this.text, this.args);
  final FlutterSelector target;
  final DartText text;
  final Map<String, DartValue> args;

  @override
  Set<String> get env => {...target.env, ...text.env};

  @override
  Set<String> get envInFailures => target.env;

  @override
  String emit(EmitContext ctx) {
    final named = namedArgs(args, ctx);
    return 'await ${target.toDart(ctx)}.enterText(${text.toDart(ctx)}'
        '${named.isEmpty ? '' : ', $named'});';
  }
}
