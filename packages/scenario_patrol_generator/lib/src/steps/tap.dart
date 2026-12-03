import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../model/selector.dart';
import '../model/values.dart';
import 'step_definition.dart';

/// `tap: T` → `await T.tap()`. Patrol waits until the element is visible.
class TapDefinition extends StepDefinition {
  const TapDefinition();

  @override
  String get name => 'tap';
  @override
  String get example => 'tap: login_submit';

  static const params = ['settlePolicy', 'visibleTimeout', 'settleTimeout'];

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    final target = ctx.target(value!, name, params: params);
    if (target == null) return null;
    final args = ctx.patrolParams(target.$2);
    if (args == null) return null;
    return TapStep(target.$1, args);
  }
}

class TapStep extends ResolvedStep {
  TapStep(this.target, this.args);
  final FlutterSelector target;
  final Map<String, DartValue> args;

  @override
  Set<String> get env => target.env;

  @override
  Set<String> get envInFailures => env;

  @override
  String emit(EmitContext ctx) =>
      'await ${target.toDart(ctx)}.tap(${namedArgs(args, ctx)});';
}
