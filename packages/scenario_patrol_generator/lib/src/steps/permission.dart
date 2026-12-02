import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../resolver/values.dart';
import 'step_definition.dart';

/// `permission: allow | deny`: answers an OS permission dialog if one is
/// shown, through the `handlePermission` runtime helper.
class PermissionDefinition extends StepDefinition {
  const PermissionDefinition();

  @override
  String get name => 'permission';
  @override
  String get example => 'permission: allow';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    final node = value!;
    if (node is YamlMap || (node is YamlScalar && node.value == 'allowOnce')) {
      ctx.diags.error(
        ctx.msg.notYetSupported(
          node is YamlMap ? 'permission: { ... }' : 'permission: allowOnce',
          'v0.2',
        ),
        span: spanOf(node),
      );
      return null;
    }
    final answer = ctx.read.choice(node, const ['allow', 'deny']);
    if (answer == null) return null;
    final platforms = ctx.platforms;
    if (platforms != null) {
      final desktop = [
        for (final p in platforms)
          if (p == Platform.web || p == Platform.macos) p.name,
      ];
      // The runtime helper does nothing there (no OS permission dialog), so
      // this is only a hint that the step has no effect on those platforms.
      if (desktop.isNotEmpty) {
        ctx.diags.warning(
          ctx.msg.permissionNotOnPlatform(desktop.join(' / ')),
          span: spanOf(stepNode),
        );
      }
    }
    return PermissionStep(answer);
  }
}

class PermissionStep extends ResolvedStep {
  PermissionStep(this.answer);
  final String answer;

  @override
  String emit(EmitContext ctx) =>
      'await handlePermission(\$, PermissionAnswer.$answer);';
}
