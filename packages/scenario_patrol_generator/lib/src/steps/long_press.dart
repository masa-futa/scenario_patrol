import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../model/selector.dart';
import '../model/values.dart';
import 'step_definition.dart';

/// `longPress: T` → `await T.longPress()`. Patrol waits until the element
/// is visible.
class LongPressDefinition extends StepDefinition {
  const LongPressDefinition();

  @override
  String get name => 'longPress';
  @override
  String get example => 'longPress: message_bubble';

  static const params = ['settlePolicy', 'visibleTimeout', 'settleTimeout'];

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    final target = ctx.target(value!, name, params: params);
    if (target == null) return null;
    final args = ctx.patrolParams(target.$2);
    if (args == null) return null;
    return LongPressStep(target.$1, args);
  }
}

class LongPressStep extends ResolvedStep {
  LongPressStep(this.target, this.args);
  final FlutterSelector target;
  final Map<String, DartValue> args;

  @override
  Set<String> get env => target.env;

  @override
  Set<String> get envInFailures => env;

  @override
  String emit(EmitContext ctx) =>
      'await ${target.toDart(ctx)}.longPress(${namedArgs(args, ctx)});';
}
