import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../model/selector.dart';
import '../model/values.dart';
import 'step_definition.dart';

/// `waitUntilExists: T` → `await T.waitUntilExists()`: waits until the
/// element is in the tree, even off screen (for engineers).
class WaitUntilExistsDefinition extends StepDefinition {
  const WaitUntilExistsDefinition();

  @override
  String get name => 'waitUntilExists';
  @override
  String get example => 'waitUntilExists: order_list';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    final target = ctx.target(value!, name, params: const ['timeout']);
    if (target == null) return null;
    final args = ctx.patrolParams(target.$2);
    if (args == null) return null;
    return WaitUntilExistsStep(target.$1, args);
  }
}

class WaitUntilExistsStep extends ResolvedStep {
  WaitUntilExistsStep(this.target, this.args);
  final FlutterSelector target;
  final Map<String, DartValue> args;

  @override
  Set<String> get env => target.env;

  @override
  Set<String> get envInFailures => env;

  @override
  String emit(EmitContext ctx) =>
      'await ${target.toDart(ctx)}.waitUntilExists(${namedArgs(args, ctx)});';
}
