import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../model/selector.dart';
import '../model/values.dart';
import 'step_definition.dart';

/// `seeEnabled: T` / `seeDisabled: T`: waits until the element is visible
/// and in that state, through the `expectEnabled` / `expectDisabled` runtime
/// helpers. Our own names, because Patrol has no assertions.
class SeeEnabledDefinition extends StepDefinition {
  const SeeEnabledDefinition({required this.enabled});

  /// The state the step checks for.
  final bool enabled;

  @override
  String get name => enabled ? 'seeEnabled' : 'seeDisabled';
  @override
  String get example =>
      enabled ? 'seeEnabled: login_submit' : 'seeDisabled: reset_button';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    final target = ctx.target(value!, name, params: const ['timeout']);
    if (target == null) return null;
    final args = ctx.patrolParams(target.$2);
    if (args == null) return null;
    return SeeEnabledStep(target.$1, args, enabled: enabled);
  }
}

class SeeEnabledStep extends ResolvedStep {
  SeeEnabledStep(this.target, this.args, {required this.enabled});
  final FlutterSelector target;
  final Map<String, DartValue> args;
  final bool enabled;

  @override
  Set<String> get env => target.env;

  // The failure messages describe the finder, which lists the widgets it
  // found.
  @override
  Set<String> get envInFailures => env;

  @override
  String emit(EmitContext ctx) {
    final named = namedArgs(args, ctx);
    return 'await ${enabled ? 'expectEnabled' : 'expectDisabled'}'
        '(${target.toDart(ctx)}${named.isEmpty ? '' : ', $named'});';
  }
}
