import '../model/model.dart';
import '../model/values.dart';
import 'emit_context.dart';

/// [text] on one line, so that it cannot end a `//` comment early.
String oneLine(String text) => text.replaceAll(RegExp(r'[\r\n]+'), ' ');

/// Dart statements for [steps], each under a comment with its YAML.
///
/// A step whose failure could print a `--dart-define` value runs through
/// the `hideSecrets` runtime helper. Inside an `optional` step, each step
/// first tells it where it is, so that a failure names that step. Control-flow steps call this for the
/// steps nested in them, so those keep their comments and wrapping too.
String emitStepCalls(List<StepCall> steps, EmitContext ctx) {
  final body = StringBuffer();
  for (final call in steps) {
    body.writeln('// ${oneLine(call.source)}');
    if (ctx.optionalMarker case final marker?) {
      body.writeln('$marker(${dartString(call.location)});');
    }
    final code = call.step.emit(ctx);
    if (call.step.envInFailures.isEmpty) {
      body.writeln(code);
    } else {
      body
        ..writeln('await hideSecrets(() async {')
        ..writeln(code)
        ..writeln('});');
    }
  }
  return body.toString();
}
