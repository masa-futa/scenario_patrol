import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../model/selector.dart';
import '../model/values.dart';
import 'step_definition.dart';

/// `waitUntilVisible: T` → `await T.waitUntilVisible()` (for engineers).
class WaitUntilVisibleDefinition extends StepDefinition {
  const WaitUntilVisibleDefinition();

  @override
  String get name => 'waitUntilVisible';
  @override
  String get example => 'waitUntilVisible: home_title';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    final target = ctx.target(value!, name, params: const ['timeout']);
    if (target == null) return null;
    final args = ctx.patrolParams(target.$2);
    if (args == null) return null;
    return WaitUntilVisibleStep(target.$1, args);
  }
}

class WaitUntilVisibleStep extends ResolvedStep {
  WaitUntilVisibleStep(this.target, this.args);
  final FlutterSelector target;
  final Map<String, DartValue> args;

  @override
  Set<String> get env => target.env;

  @override
  Set<String> get envInFailures => env;

  @override
  String emit(EmitContext ctx) =>
      'await ${target.toDart(ctx)}.waitUntilVisible(${namedArgs(args, ctx)});';
}
