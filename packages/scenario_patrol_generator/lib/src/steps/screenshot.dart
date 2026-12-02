import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../model/values.dart';
import '../resolver/values.dart';
import 'step_definition.dart';

/// `screenshot: name` → `await $.takeNativeScreenshot('name')`.
///
/// Patrol takes it on Android (4.10+) and web (4.12+) and does nothing on
/// iOS and macOS before patrol 5.0, so naming those platforms is a warning.
class ScreenshotDefinition extends StepDefinition {
  const ScreenshotDefinition();

  @override
  String get name => 'screenshot';
  @override
  String get example => 'screenshot: cart_filled';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    final tag = ctx.read.text(value!, 'screenshot');
    if (tag == null) return null;
    final platforms = ctx.platforms;
    if (platforms != null) {
      final noop = [
        for (final p in platforms)
          if (p == Platform.ios || p == Platform.macos) p.name,
      ];
      if (noop.isNotEmpty) {
        ctx.diags.warning(
          ctx.msg.screenshotNotOnPlatform(noop.join(' / ')),
          span: spanOf(stepNode),
        );
      }
    }
    return ScreenshotStep(tag);
  }
}

class ScreenshotStep extends ResolvedStep {
  ScreenshotStep(this.tag);
  final DartText tag;

  @override
  Set<String> get env => tag.env;

  @override
  String emit(EmitContext ctx) =>
      'await \$.takeNativeScreenshot(${tag.toDart(ctx)});';
}
