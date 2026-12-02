import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import 'step_definition.dart';

/// `pressHome` → `await $.platform.mobile.pressHome()`.
class PressHomeDefinition extends StepDefinition {
  const PressHomeDefinition();

  @override
  String get name => 'pressHome';
  @override
  bool get takesValue => false;
  @override
  String get example => 'pressHome';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) =>
      ctx.checkMobile(stepNode, name) ? PressHomeStep() : null;
}

class PressHomeStep extends ResolvedStep {
  @override
  String emit(EmitContext ctx) => 'await \$.platform.mobile.pressHome();';
}
