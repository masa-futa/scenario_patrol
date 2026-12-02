import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import 'step_definition.dart';

/// `pumpAndSettle` → `await $.pumpAndSettle()` (for engineers).
class PumpAndSettleDefinition extends StepDefinition {
  const PumpAndSettleDefinition();

  @override
  String get name => 'pumpAndSettle';
  @override
  bool get takesValue => false;
  @override
  String get example => 'pumpAndSettle';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) =>
      PumpAndSettleStep();
}

class PumpAndSettleStep extends ResolvedStep {
  @override
  String emit(EmitContext ctx) => 'await \$.pumpAndSettle();';
}
