import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../emitter/step_calls.dart';
import '../model/model.dart';
import '../resolver/values.dart';
import 'step_definition.dart';

/// `onPlatform: { android: [...], ios: [...], web: [...], macos: [...] }`:
/// runs the steps for the platform the test runs on, and nothing on a
/// platform without a key.
///
/// The steps under a key are checked as if `platforms` were that platform
/// alone, so native steps can be used under `android` and `ios`, and
/// Android-only steps under `android`.
class OnPlatformDefinition extends StepDefinition {
  const OnPlatformDefinition();

  @override
  String get name => 'onPlatform';
  @override
  String get example => 'onPlatform: { android: [pressBack], ios: [goBack] }';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    final map = ctx.stepMap(value!, name, example);
    if (map == null) return null;
    final names = [for (final p in Platform.values) p.name];
    // Unknown keys are reported, and the known ones still checked, so that
    // every mistake is reported at once.
    var ok = checkKeys(
      map,
      ctx.diags,
      ctx.msg,
      where: '"onPlatform"',
      allowed: names,
    );
    if (map.nodes.isEmpty) {
      ctx.diags.error(
        ctx.msg.onPlatformEmpty,
        span: spanOf(map),
        hint: ctx.msg.exampleHint(example),
      );
      return null;
    }
    final branches = <Platform, List<StepCall>>{};
    for (final MapEntry(:key, :value) in map.nodes.entries) {
      final platform = Platform.tryParse((key as YamlNode).value.toString());
      if (platform == null) continue;
      if (ctx.platforms case final only? when !only.contains(platform)) {
        ctx.diags.warning(
          ctx.msg.onPlatformExcluded(platform.name),
          span: spanOf(key),
        );
      }
      final steps = ctx.nestedSteps(
        value,
        platform.name,
        ctx: ctx.withPlatforms({platform}),
      );
      if (steps == null) {
        ok = false;
      } else {
        branches[platform] = steps;
      }
    }
    return ok ? OnPlatformStep(branches) : null;
  }
}

class OnPlatformStep extends ResolvedStep {
  OnPlatformStep(this.branches);
  final Map<Platform, List<StepCall>> branches;

  @override
  List<StepCall> get nested => [for (final steps in branches.values) ...steps];

  @override
  Set<String> get env => {for (final c in nested) ...c.env};

  @override
  String emit(EmitContext ctx) {
    final out = StringBuffer('await onPlatform(\n');
    for (final MapEntry(key: platform, value: steps) in branches.entries) {
      out
        ..writeln('${platform.name}: () async {')
        ..write(emitStepCalls(steps, ctx))
        ..writeln('},');
    }
    out.write(');');
    return out.toString();
  }
}
