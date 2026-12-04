import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import 'step_definition.dart';

/// `goBack` → `await goBack($)`: goes back one screen as the OS back action
/// does inside the app, on every platform. `pressBack` is Android's native
/// back button instead.
class GoBackDefinition extends StepDefinition {
  const GoBackDefinition();

  @override
  String get name => 'goBack';
  @override
  bool get takesValue => false;
  @override
  String get example => 'goBack';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) =>
      GoBackStep();
}

class GoBackStep extends ResolvedStep {
  @override
  String emit(EmitContext ctx) => 'await goBack(\$);';
}
