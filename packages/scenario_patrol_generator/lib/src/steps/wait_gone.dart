import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../model/selector.dart';
import '../model/values.dart';
import 'step_definition.dart';

/// `waitGone: T`: waits until the element is gone, through the
/// `waitUntilGone` runtime helper. Our own name.
class WaitGoneDefinition extends StepDefinition {
  const WaitGoneDefinition();

  @override
  String get name => 'waitGone';
  @override
  String get example => 'waitGone: Loading';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    final target = ctx.target(value!, name, params: const ['timeout']);
    if (target == null) return null;
    final args = ctx.patrolParams(target.$2);
    if (args == null) return null;
    return WaitGoneStep(target.$1, args);
  }
}

class WaitGoneStep extends ResolvedStep {
  WaitGoneStep(this.target, this.args);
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
