import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../model/selector.dart';
import '../model/values.dart';
import '../resolver/values.dart';
import 'step_definition.dart';

/// `see: T`: waits until the element is visible, then asserts that it is.
/// Our own name, because Patrol has no assertions.
class SeeDefinition extends StepDefinition {
  const SeeDefinition();

  @override
  String get name => 'see';
  @override
  String get example => 'see: Welcome';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    // A writer may guess that the state is an option of `see`. Name the
    // steps for it, and let the target check report the other keys.
    const stateKeys = ['enabled', 'disabled'];
    var stateKey = false;
    if (value case final YamlMap map) {
      for (final key in map.nodes.keys) {
        final name = (key as YamlNode).value;
        if (stateKeys.contains(name)) {
          ctx.diags.error(ctx.msg.seeEnabledOption('$name'), span: spanOf(key));
          stateKey = true;
        }
      }
    }
    final target = ctx.target(
      value!,
      name,
      params: ['timeout', if (stateKey) ...stateKeys],
    );
    if (target == null || stateKey) return null;
    final args = ctx.patrolParams(target.$2);
    if (args == null) return null;
    return SeeStep(target.$1, args);
  }
}

class SeeStep extends ResolvedStep {
  SeeStep(this.target, this.args);
  final FlutterSelector target;
  final Map<String, DartValue> args;

  @override
  Set<String> get env => target.env;

  @override
  Set<String> get envInFailures => env;

  @override
  String emit(EmitContext ctx) {
    final named = namedArgs(args, ctx);
    return 'await expectVisible(${target.toDart(ctx)}'
        '${named.isEmpty ? '' : ', $named'});';
  }
}
