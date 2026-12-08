import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../model/selector.dart';
import '../model/values.dart';
import 'step_definition.dart';

/// `notSee: T` → `await expectGone(T)`: waits until the element is gone,
/// failing after `timeout` (`existsTimeout` by default). The counterpart of
/// `see`, as `waitUntilGone` is of `waitUntilVisible`. Before 1.0 it checked
/// once, without waiting.
class NotSeeDefinition extends StepDefinition {
  const NotSeeDefinition();

  @override
  String get name => 'notSee';
  @override
  String get example => 'notSee: Incorrect password';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    final target = ctx.target(value!, name, params: const ['timeout']);
    if (target == null) return null;
    final args = ctx.patrolParams(target.$2);
    if (args == null) return null;
    return NotSeeStep(target.$1, args);
  }
}

class NotSeeStep extends ResolvedStep {
  NotSeeStep(this.target, this.args);
  final FlutterSelector target;
  final Map<String, DartValue> args;

  @override
  Set<String> get env => target.env;

  @override
  Set<String> get envInFailures => env;

  @override
  String emit(EmitContext ctx) {
    final named = namedArgs(args, ctx);
    return 'await expectGone(${target.toDart(ctx)}'
        "${named.isEmpty ? '' : ', $named'});";
  }
}
