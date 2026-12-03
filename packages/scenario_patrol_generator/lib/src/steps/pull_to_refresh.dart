import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../model/selector.dart';
import 'step_definition.dart';

/// `pullToRefresh: T`: pulls a scrollable down to refresh it, through the
/// `pullToRefreshOn` runtime helper. Our own name.
class PullToRefreshDefinition extends StepDefinition {
  const PullToRefreshDefinition();

  @override
  String get name => 'pullToRefresh';
  @override
  String get example => 'pullToRefresh: order_list';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    final target = ctx.selector(value!);
    return target == null ? null : PullToRefreshStep(target);
  }
}

class PullToRefreshStep extends ResolvedStep {
  PullToRefreshStep(this.target);
  final FlutterSelector target;

  @override
  Set<String> get env => target.env;

  @override
  Set<String> get envInFailures => env;

  @override
  String emit(EmitContext ctx) =>
      'await pullToRefreshOn(${target.toDart(ctx)});';
}
