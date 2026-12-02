import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../resolver/values.dart';
import 'step_definition.dart';

/// `permission: allow | allowOnce | deny`: answers an OS permission dialog
/// if one is shown, through the `handlePermission` runtime helper.
///
/// `permission: { location: fine | coarse }` picks the location precision
/// in a location dialog, through `selectLocationPrecision`.
class PermissionDefinition extends StepDefinition {
  const PermissionDefinition();

  @override
  String get name => 'permission';
  @override
  String get example => 'permission: allow';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    final node = value!;
    String? answer;
    String? location;
    if (node is YamlMap) {
      if (!checkKeys(
        node,
        ctx.diags,
        ctx.msg,
        where: '"permission"',
        allowed: const ['location'],
        required: const ['location'],
      )) {
        return null;
      }
      location = ctx.read.choice(node.nodes['location']!, const [
        'fine',
        'coarse',
      ]);
      if (location == null) return null;
    } else {
      answer = ctx.read.choice(node, const ['allow', 'allowOnce', 'deny']);
      if (answer == null) return null;
    }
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
    return location != null
        ? LocationPrecisionStep(location)
        : PermissionStep(answer!);
  }
}

class PermissionStep extends ResolvedStep {
  PermissionStep(this.answer);
  final String answer;

  @override
  String emit(EmitContext ctx) =>
      'await handlePermission(\$, PermissionAnswer.$answer);';
}

class LocationPrecisionStep extends ResolvedStep {
  LocationPrecisionStep(this.precision);
  final String precision;

  @override
  String emit(EmitContext ctx) =>
      'await selectLocationPrecision(\$, LocationPrecision.$precision);';
}
