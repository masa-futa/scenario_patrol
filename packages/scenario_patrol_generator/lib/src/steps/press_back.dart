import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import 'step_definition.dart';

/// `pressBack` → `await $.platform.android.pressBack()`. Android only, so
/// the scenario's `platforms` must be `[android]`; elsewhere the error points
/// to `goBack`.
class PressBackDefinition extends StepDefinition {
  const PressBackDefinition();

  @override
  String get name => 'pressBack';
  @override
  bool get takesValue => false;
  @override
  String get example => 'pressBack';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) =>
      ctx.checkOnly(
        stepNode,
        name,
        Platform.android,
        hint: ctx.msg.pressBackUseGoBack(),
      )
      ? PressBackStep()
      : null;
}

class PressBackStep extends ResolvedStep {
  @override
  String emit(EmitContext ctx) => 'await \$.platform.android.pressBack();';
}
