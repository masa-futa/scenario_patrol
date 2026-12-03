import 'package:yaml/yaml.dart';

import '../emitter/emit_context.dart';
import '../model/model.dart';
import '../model/values.dart';
import '../resolver/dart_discovery.dart';
import '../resolver/values.dart';
import '../validator/diagnostic.dart';
import 'step_definition.dart';

/// `step: name` / `step: { name, ...args }`: calls an engineer's Dart
/// function annotated with `@ScenarioStep`.
class CustomStepDefinition extends StepDefinition {
  const CustomStepDefinition();

  @override
  String get name => 'step';
  @override
  String get example => 'step: { name: add_to_cart, product: Limited set }';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) {
    final node = value!;
    final YamlNode nameNode;
    final Map<String, YamlNode> argNodes;
    final Map<String, YamlNode> keyNodes;
    if (node is YamlMap) {
      final n = node.nodes['name'];
      if (n == null) {
        ctx.diags.error(
          ctx.msg.missingKey('name', '"step"'),
          span: spanOf(node),
        );
        return null;
      }
      nameNode = n;
      argNodes = {};
      keyNodes = {};
      for (final MapEntry(:key, :value) in node.nodes.entries) {
        final k = (key as YamlNode).value.toString();
        if (k == 'name') continue;
        argNodes[k] = value;
        keyNodes[k] = key;
      }
    } else {
      nameNode = node;
      argNodes = const {};
      keyNodes = const {};
    }
    final stepName = ctx.read.string(nameNode, 'step');
    if (stepName == null) return null;
    final step = ctx.dart.steps[stepName];
    // Already reported where the step is defined.
    if (step == null && ctx.dart.rejectedSteps.contains(stepName)) return null;
    if (step == null) {
      ctx.diags.error(
        ctx.msg.unknownCustomStep(
          stepName,
          ctx.config.dartSearchDirs.join(', '),
        ),
        span: spanOf(nameNode),
        suggestions: suggest(stepName, ctx.dart.steps.keys),
      );
      return null;
    }

    var ok = true;
    final params = {for (final p in step.parameters) p.name: p};
    for (final arg in argNodes.keys) {
      if (!params.containsKey(arg)) {
        ok = false;
        ctx.diags.error(
          ctx.msg.unknownStepArgument(stepName, arg),
          span: spanOf(keyNodes[arg]!),
          suggestions: suggest(arg, params.keys),
        );
      }
    }
    final args = <String, DartValue>{};
    final env = <String>{};
    for (final param in step.parameters) {
      final argNode = argNodes[param.name];
      if (argNode == null) {
        if (param.required) {
          ok = false;
          ctx.diags.error(
            ctx.msg.missingStepArgument(stepName, param.name),
            span: spanOf(nameNode),
          );
        }
        continue;
      }
      final v = _value(argNode, param.name, param.type, ctx, env);
      if (v == null) {
        ok = false;
      } else {
        args[param.name] = v;
      }
    }
    return ok ? CustomStepCall(step, args, env) : null;
  }

  DartValue? _value(
    YamlNode node,
    String arg,
    String type,
    StepContext ctx,
    Set<String> env,
  ) {
    void wrong() => ctx.diags.error(
      ctx.msg.wrongArgumentType(arg, type),
      span: spanOf(node),
    );
    final list = RegExp(r'^List<(.+)>$').firstMatch(type);
    if (list != null) {
      if (node is! YamlList) {
        wrong();
        return null;
      }
      final items = <DartValue>[];
      for (final item in node.nodes) {
        final v = _value(item, arg, list.group(1)!, ctx, env);
        if (v == null) return null;
        items.add(v);
      }
      return DartList(items);
    }
    final scalar = node is YamlScalar ? node.value : null;
    switch (type) {
      case 'String':
        if (node is! YamlScalar || scalar == null) break;
        final text = ctx.read.text(node, arg);
        if (text != null) env.addAll(text.env);
        return text;
      case 'int':
        if (scalar is int) return DartLiteral('$scalar');
      case 'double':
        if (scalar is num) {
          final n = ctx.read.number(node, arg);
          return n == null ? null : DartLiteral('${n.toDouble()}');
        }
      case 'bool':
        if (scalar is bool) return DartLiteral('$scalar');
      case 'Duration':
        if (node is YamlScalar) return ctx.read.duration(node);
    }
    wrong();
    return null;
  }
}

class CustomStepCall extends ResolvedStep {
  CustomStepCall(this.step, this.args, this.env);
  final CustomStep step;
  final Map<String, DartValue> args;

  @override
  final Set<String> env;

  @override
  String emit(EmitContext ctx) {
    final prefix = ctx.importProjectFile(step.file);
    final named = namedArgs(args, ctx);
    return 'await $prefix.${step.function}(\$${named.isEmpty ? '' : ', $named'});';
  }
}
