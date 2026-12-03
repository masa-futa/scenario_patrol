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
/// So is naming web when the project resolves patrol 4.10 or 4.11.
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
    if (tag.env.isNotEmpty) {
      ctx.diags.warning(
        ctx.msg.envValueWritten('screenshot', tag.env.join(', ')),
        span: spanOf(stepNode),
      );
    }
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
    if (platforms != null && platforms.contains(Platform.web)) {
      final version = ctx.patrol.api?.version;
      if (version != null && _before412(version)) {
        ctx.diags.warning(
          ctx.msg.screenshotWebNeedsPatrol412(version),
          span: spanOf(stepNode),
        );
      }
    }
    return ScreenshotStep(tag);
  }

  /// Whether [version] (`4.11.0`, `4.10.1+1`, ...) is older than 4.12.
  static bool _before412(String version) {
    final m = RegExp(r'^(\d+)\.(\d+)').firstMatch(version);
    if (m == null) return false;
    final major = int.parse(m.group(1)!);
    final minor = int.parse(m.group(2)!);
    return major < 4 || (major == 4 && minor < 12);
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
