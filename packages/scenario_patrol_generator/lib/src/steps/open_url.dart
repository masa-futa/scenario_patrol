import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../model/values.dart';
import 'step_definition.dart';

/// `openUrl: URL` → `await $.platform.mobile.openUrl(url)`: opens a deep
/// link.
class OpenUrlDefinition extends StepDefinition {
  const OpenUrlDefinition();

  @override
  String get name => 'openUrl';
  @override
  String get example => 'openUrl: "myapp://cart"';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    if (!ctx.checkMobile(stepNode, name)) return null;
    final url = ctx.read.text(value!, 'openUrl');
    return url == null ? null : OpenUrlStep(url);
  }
}

class OpenUrlStep extends ResolvedStep {
  OpenUrlStep(this.url);
  final DartText url;

  @override
  Set<String> get env => url.env;

  @override
  Set<String> get envInFailures => env;

  @override
  String emit(EmitContext ctx) =>
      'await \$.platform.mobile.openUrl(${url.toDart(ctx)});';
}
