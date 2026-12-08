import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../model/selector.dart';
import '../model/values.dart';
import 'step_definition.dart';

/// `waitUntilGone: T`: waits until the element is gone, through the
/// `waitUntilGone` runtime helper. Our own name, after Patrol's
/// `waitUntilVisible` and `waitUntilExists` (`waitGone` before 1.0).
class WaitUntilGoneDefinition extends StepDefinition {
  const WaitUntilGoneDefinition();

  @override
  String get name => 'waitUntilGone';
  @override
  String get example => 'waitUntilGone: Loading';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    final target = ctx.target(value!, name, params: const ['timeout']);
    if (target == null) return null;
    final args = ctx.patrolParams(target.$2);
    if (args == null) return null;
    return WaitUntilGoneStep(target.$1, args);
  }
}

class WaitUntilGoneStep extends ResolvedStep {
  WaitUntilGoneStep(this.target, this.args);
  final FlutterSelector target;
  final Map<String, DartValue> args;

  @override
  Set<String> get env => target.env;

  @override
  Set<String> get envInFailures => env;

  @override
  String emit(EmitContext ctx) {
    final named = namedArgs(args, ctx);
    return 'await waitUntilGone(${target.toDart(ctx)}'
        "${named.isEmpty ? '' : ', $named'});";
  }
}
