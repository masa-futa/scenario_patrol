import 'package:yaml/yaml.dart';

import '../config/config.dart';
import '../emitter/emit_context.dart';
import '../emitter/launch_context.dart';
import '../model/model.dart';
import 'step_definition.dart';

/// `launch`: starts the app. Our own name; Patrol has no equivalent.
class LaunchDefinition extends StepDefinition {
  const LaunchDefinition();

  @override
  String get name => 'launch';
  @override
  bool get takesValue => false;
  @override
  String get example => 'launch';

  @override
  ResolvedStep? resolve(YamlNode? value, YamlNode stepNode, StepContext ctx) =>
      LaunchStep(ctx.config);
}

class LaunchStep extends ResolvedStep {
  LaunchStep(this.config);
  final ScenarioPatrolConfig config;

  @override
  String emit(EmitContext ctx) {
    switch (config.launch) {
      case LaunchMode.function:
        final launch = ctx.launch!;
        final prefix = ctx.importProjectFile(launch.file);
        // In a file that uses presets or app.args, the LaunchContext comes from the
        // test's `launchContext()` (see emitTestFile).
        final fn = ctx.launchContextVar;
        if (fn == null) {
          return 'await $prefix.${launch.function}(\$, ${newLaunchContext(ctx)});';
        }
        // The presets' wrappers are applied only if the launch function
        // calls ctx.wrap; say so instead of running without them.
        return '{\n'
            'final context = $fn();\n'
            'await $prefix.${launch.function}(\$, context);\n'
            'context.expectWrapped();\n'
            '}';
      case LaunchMode.widget:
        ctx.addImport(config.appImport!);
        final fn = ctx.launchContextVar;
        final widget = fn == null
            ? config.appWidget
            : '$fn().wrap(${config.appWidget})';
        return 'await \$.pumpWidgetAndSettle($widget);';
      case LaunchMode.main:
        ctx.addImport(config.appImport!, prefix: 'app');
        final fn = ctx.launchContextVar;
        // Waits for an async main() to finish. Wrapped in Future.sync so a
        // `void main()` compiles too (`await app.main()` would not).
        const start =
            'await Future<void>.sync(() => app.main());\n'
            'await \$.pumpAndSettle();';
        // main() cannot apply wrappers. Validation rejects presets that call
        // wrapApp directly; this catches a call made from elsewhere.
        return fn == null ? start : '$start\n$fn().expectWrapped();';
    }
  }
}
