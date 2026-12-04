import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../model/selector.dart';
import '../model/values.dart';
import 'step_definition.dart';

/// `clear: T` → `await T.enterText('')`: empties a text field.
/// Our own name; Patrol clears a field by typing an empty string.
class ClearDefinition extends StepDefinition {
  const ClearDefinition();

  @override
  String get name => 'clear';
  @override
  String get example => 'clear: login_email';

  static const params = [
    'hideKeyboard',
    'settlePolicy',
    'visibleTimeout',
    'settleTimeout',
  ];

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    final target = ctx.target(value!, name, params: params);
    if (target == null) return null;
    final field = ctx.checkFieldTarget(value, target.$1, name);
    final args = ctx.patrolParams(target.$2);
    if (!field || args == null) return null;
    return ClearStep(target.$1, args);
  }
}

class ClearStep extends ResolvedStep {
  ClearStep(this.target, this.args);
  final FlutterSelector target;
  final Map<String, DartValue> args;

  @override
  Set<String> get env => target.env;

  @override
  Set<String> get envInFailures => env;

  @override
  String emit(EmitContext ctx) {
    final named = namedArgs(args, ctx);
    return "await ${target.toDart(ctx)}.enterText(''"
        "${named.isEmpty ? '' : ', $named'});";
  }
}
