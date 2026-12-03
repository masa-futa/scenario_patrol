import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../model/selector.dart';
import '../model/values.dart';
import 'step_definition.dart';

/// `scrollTo: T` → `await T.scrollTo()`: scrolls until the element is visible.
class ScrollToDefinition extends StepDefinition {
  const ScrollToDefinition();

  @override
  String get name => 'scrollTo';
  @override
  String get example => 'scrollTo: checkout';

  static const params = [
    'view',
    'scrollDirection',
    'maxScrolls',
    'step',
    'settlePolicy',
    'dragDuration',
    'settleBetweenScrollsTimeout',
  ];

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    final target = ctx.target(value!, name, params: params);
    if (target == null) return null;
    final (selector, nodes) = target;
    FlutterSelector? view;
    if (nodes['view'] case final v?) {
      view = ctx.selector(v);
      if (view == null) return null;
    }
    final args = ctx.patrolParams(nodes);
    if (args == null) return null;
    return ScrollToStep(selector, view, args);
  }
}

class ScrollToStep extends ResolvedStep {
  ScrollToStep(this.target, this.view, this.args);
  final FlutterSelector target;
  final FlutterSelector? view;
  final Map<String, DartValue> args;

  @override
  Set<String> get env => {...target.env, ...?view?.env};

  @override
  Set<String> get envInFailures => env;

  @override
  String emit(EmitContext ctx) {
    if (args.containsKey('scrollDirection')) {
      ctx.addImport('package:flutter/widgets.dart');
    }
    final all = [
      if (view != null) 'view: ${view!.toDart(ctx)}',
      if (args.isNotEmpty) namedArgs(args, ctx),
    ].join(', ');
    return 'await ${target.toDart(ctx)}.scrollTo($all);';
  }
}
