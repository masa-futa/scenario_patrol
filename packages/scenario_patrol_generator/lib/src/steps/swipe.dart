import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../model/selector.dart';
import 'step_definition.dart';

/// `swipe: { target, direction, distance }`: swipes on a Flutter element
/// through the `swipeOn` runtime helper (waits until visible, drags, then
/// settles). Our own name.
class SwipeDefinition extends StepDefinition {
  const SwipeDefinition();

  @override
  String get name => 'swipe';
  @override
  String get example => 'swipe: { target: photo_carousel, direction: left }';

  static const directions = ['up', 'down', 'left', 'right'];

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    final target = ctx.target(
      value!,
      name,
      params: const ['direction', 'distance'],
      requiredParams: const ['direction'],
      example: example,
    );
    if (target == null) return null;
    final (selector, nodes) = target;
    final direction = ctx.read.choice(nodes['direction']!, directions);
    num? distance;
    var ok = direction != null;
    if (nodes['distance'] case final d?) {
      distance = ctx.read.positiveNumber(d, 'distance');
      ok &= distance != null;
    }
    if (!ok) return null;
    return SwipeStep(selector, direction!, distance?.toDouble());
  }
}

class SwipeStep extends ResolvedStep {
  SwipeStep(this.target, this.direction, this.distance);
  final FlutterSelector target;
  final String direction;
  final double? distance;

  @override
  Set<String> get env => target.env;

  @override
  Set<String> get envInFailures => env;

  @override
  String emit(EmitContext ctx) =>
      'await swipeOn(${target.toDart(ctx)}, SwipeDirection.$direction'
      '${distance == null ? '' : ', distance: $distance'});';
}
