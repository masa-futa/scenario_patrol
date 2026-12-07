import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../emitter/step_calls.dart';
import '../model/model.dart';
import '../resolver/values.dart';
import 'step_definition.dart';

/// `repeat: { times, steps }`: runs the steps [times] times in a `for`
/// loop.
class RepeatDefinition extends StepDefinition {
  const RepeatDefinition();

  @override
  String get name => 'repeat';
  @override
  String get example => 'repeat: { times: 3, steps: [tap: next] }';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    final map = ctx.stepMap(value!, name, example);
    if (map == null) return null;
    if (!checkKeys(
      map,
      ctx.diags,
      ctx.msg,
      where: '"repeat"',
      allowed: const ['times', 'steps'],
      required: const ['times', 'steps'],
    )) {
      return null;
    }
    final timesNode = map.nodes['times']!;
    var times = ctx.read.nonNegativeInt(timesNode, 'times');
    if (times == 0) {
      ctx.diags.error(
        ctx.msg.expectedPositiveInt('times'),
        span: spanOf(timesNode),
      );
      times = null;
    }
    final steps = ctx.nestedSteps(map.nodes['steps']!, 'steps');
    if (times == null || steps == null) return null;
    return RepeatStep(times, steps);
  }
}

class RepeatStep extends ResolvedStep {
  RepeatStep(this.times, this.steps);
  final int times;
  final List<StepCall> steps;

  @override
  List<StepCall> get nested => steps;

  @override
  Set<String> get env => {for (final c in steps) ...c.env};

  // The loop variable is camelCase, so it never shadows an import prefix,
  // which is always lower case. A nested `repeat` shadows the outer one's,
  // which nothing reads.
  @override
  String emit(EmitContext ctx) =>
      'for (var repeatIndex = 0; repeatIndex < $times; repeatIndex++) {\n'
      '${emitStepCalls(steps, ctx)}'
      '}';
}
