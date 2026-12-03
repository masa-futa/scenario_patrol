import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../model/values.dart';
import '../resolver/values.dart';
import 'step_definition.dart';

/// `log: message` → `$.log(message)`: writes a line to the Patrol log.
class LogDefinition extends StepDefinition {
  const LogDefinition();

  @override
  String get name => 'log';
  @override
  String get example => 'log: Opened the cart';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    final text = ctx.read.text(value!, 'log');
    if (text == null) return null;
    if (text.env.isNotEmpty) {
      ctx.diags.warning(
        ctx.msg.envValueWritten('log', text.env.join(', ')),
        span: spanOf(stepNode),
      );
    }
    return LogStep(text);
  }
}

class LogStep extends ResolvedStep {
  LogStep(this.message);
  final DartText message;

  @override
  Set<String> get env => message.env;

  @override
  String emit(EmitContext ctx) => '\$.log(${message.toDart(ctx)});';
}
