import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../emitter/step_calls.dart';
import '../model/model.dart';
import '../model/selector.dart';
import '../resolver/values.dart';
import 'step_definition.dart';

/// `ifVisible: { target, then, else }`: runs `then` if the element is
/// visible now, else `else`. It checks once and does not wait, so a screen
/// still loading counts as not visible.
class IfVisibleDefinition extends StepDefinition {
  const IfVisibleDefinition();

  @override
  String get name => 'ifVisible';
  @override
  String get example =>
      'ifVisible: { target: tutorial_skip, then: [tap: tutorial_skip] }';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    final map = ctx.stepMap(value!, name, example);
    if (map == null) return null;
    // The keys that are there are still checked after a key error, so that
    // every mistake is reported at once.
    final keysOk = checkKeys(
      map,
      ctx.diags,
      ctx.msg,
      where: '"ifVisible"',
      allowed: const ['target', 'then', 'else'],
      required: const ['target', 'then'],
    );
    final targetNode = map.nodes['target'];
    final target = targetNode == null ? null : ctx.selector(targetNode);
    final thenNode = map.nodes['then'];
    final then = thenNode == null ? null : ctx.nestedSteps(thenNode, 'then');
    final elseNode = map.nodes['else'];
    final orElse = elseNode == null
        ? const <StepCall>[]
        : ctx.nestedSteps(elseNode, 'else');
    if (!keysOk || target == null || then == null || orElse == null) {
      return null;
    }
    return IfVisibleStep(target, then, orElse);
  }
}

class IfVisibleStep extends ResolvedStep {
  IfVisibleStep(this.target, this.then, this.orElse);
  final FlutterSelector target;
  final List<StepCall> then;
  final List<StepCall> orElse;

  @override
  List<StepCall> get nested => [...then, ...orElse];

  // `visible` only looks at the current frame and never throws, so a
  // `--dart-define` value in the target cannot reach a failure message.
  @override
  Set<String> get env => {...target.env, for (final c in nested) ...c.env};

  @override
  String emit(EmitContext ctx) {
    final out = StringBuffer()
      ..writeln('if (${target.toDart(ctx)}.visible) {')
      ..write(emitStepCalls(then, ctx));
    if (orElse.isNotEmpty) {
      out
        ..writeln('} else {')
        ..write(emitStepCalls(orElse, ctx));
    }
    out.write('}');
    return out.toString();
  }
}
