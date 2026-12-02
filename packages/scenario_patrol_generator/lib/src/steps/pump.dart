import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../model/values.dart';
import 'step_definition.dart';

/// `pump: 500ms` → `await $.pump(const Duration(milliseconds: 500))`:
/// advances a fixed time, for animations that never settle (for engineers).
class PumpDefinition extends StepDefinition {
  const PumpDefinition();

  @override
  String get name => 'pump';
  @override
  String get example => 'pump: 500ms';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    final duration = ctx.read.duration(value!);
    return duration == null ? null : PumpStep(duration);
  }
}

class PumpStep extends ResolvedStep {
  PumpStep(this.duration);
  final DurationValue duration;

  @override
  String emit(EmitContext ctx) =>
      'await \$.pump(const ${duration.toDart(ctx)});';
}
