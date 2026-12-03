import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../model/selector.dart';
import 'step_definition.dart';

/// `seeCount: { target, count }` → `expect(T, findsNWidgets(count))`:
/// exactly this many elements exist now (does not wait).
class SeeCountDefinition extends StepDefinition {
  const SeeCountDefinition();

  @override
  String get name => 'seeCount';
  @override
  String get example => 'seeCount: { target: cart_item, count: 2 }';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    final target = ctx.target(
      value!,
      name,
      params: const ['count'],
      requiredParams: const ['count'],
      example: example,
    );
    if (target == null) return null;
    final count = ctx.read.nonNegativeInt(target.$2['count']!, 'count');
    if (count == null) return null;
    return SeeCountStep(target.$1, count);
  }
}

class SeeCountStep extends ResolvedStep {
  SeeCountStep(this.target, this.count);
  final FlutterSelector target;
  final int count;

  @override
  Set<String> get env => target.env;

  @override
  Set<String> get envInFailures => env;

  @override
  String emit(EmitContext ctx) {
    var finder = target.toDart(ctx);
    // An element holding several matches must count once, as with index.
    if (target.containing != null && target.index == null) {
      finder = 'distinctMatches($finder)';
    }
    return 'expect($finder, findsNWidgets($count));';
  }
}
