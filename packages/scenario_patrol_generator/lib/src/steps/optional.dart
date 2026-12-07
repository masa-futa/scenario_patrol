import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../emitter/step_calls.dart';
import '../model/model.dart';
import '../model/values.dart';
import 'step_definition.dart';

/// `optional: [...]`: runs the steps and, if one fails, writes a line to
/// the Patrol log and goes on with the scenario. The steps after the one
/// that failed are not run.
class OptionalDefinition extends StepDefinition {
  const OptionalDefinition();

  @override
  String get name => 'optional';
  @override
  String get example => 'optional: [tap: close_banner]';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    final steps = ctx.nestedSteps(value!, 'optional');
    if (steps == null) return null;
    final url = stepNode.span.sourceUrl;
    final file = url == null ? '' : p.posix.basename(url.path);
    return OptionalStep('$file:${stepNode.span.start.line + 1}', steps);
  }
}

class OptionalStep extends ResolvedStep {
  OptionalStep(this.where, this.steps);

  /// `file.yaml:12`, for the log line.
  final String where;
  final List<StepCall> steps;

  @override
  List<StepCall> get nested => steps;

  @override
  Set<String> get env => {for (final c in steps) ...c.env};

  // A nested step whose failure could print a --dart-define value runs
  // through hideSecrets, so the error the log line quotes does not show it.
  // Each nested step, at any depth, first passes its location to
  // `optionalAt`, so the log line names the step that failed. A nested
  // `optional` gets its own `optionalAt`, which shadows this one.
  @override
  String emit(EmitContext ctx) {
    const marker = optionalAtParam;
    final outer = ctx.optionalMarker;
    ctx.optionalMarker = marker;
    try {
      return 'await runOptional(\$.log, ${dartString(where)}, '
          '($marker) async {\n'
          '${emitStepCalls(steps, ctx)}'
          '});';
    } finally {
      ctx.optionalMarker = outer;
    }
  }
}
