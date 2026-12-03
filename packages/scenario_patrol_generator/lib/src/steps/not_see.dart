import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../model/selector.dart';
import 'step_definition.dart';

/// `notSee: T` → `expect(T, findsNothing)`: the element does not exist now.
class NotSeeDefinition extends StepDefinition {
  const NotSeeDefinition();

  @override
  String get name => 'notSee';
  @override
  String get example => 'notSee: Incorrect password';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    final target = ctx.selector(value!);
    return target == null ? null : NotSeeStep(target);
  }
}

class NotSeeStep extends ResolvedStep {
  NotSeeStep(this.target);
  final FlutterSelector target;

  @override
  Set<String> get env => target.env;

  @override
  Set<String> get envInFailures => env;

  @override
  String emit(EmitContext ctx) =>
      'expect(${target.toDart(ctx)}, findsNothing);';
}
