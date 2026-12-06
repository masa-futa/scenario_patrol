import 'package:yaml/yaml.dart';

import '../config/config.dart';
import '../emitter/emit_context.dart';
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
      LaunchStep();
}

class LaunchStep extends ResolvedStep {
  @override
  String emit(EmitContext ctx) {
    final config = ctx.config;
    switch (config.launch) {
      case LaunchMode.function:
        final launch = ctx.launch!;
        final prefix = ctx.importProjectFile(launch.file);
        final shared = ctx.launchContextVar;
        if (shared == null) {
          return 'await $prefix.${launch.function}(\$, ${ctx.newLaunchContext()});';
        }
        // The presets' wrappers are applied only if the launch function
        // calls ctx.wrap; say so instead of running without them.
        return 'await $prefix.${launch.function}(\$, $shared);\n'
            '$shared.expectWrapped();';
      case LaunchMode.widget:
        ctx.addImport(config.appImport!);
        final shared = ctx.launchContextVar;
        final widget = shared == null
            ? config.appWidget
            : '$shared.wrap(${config.appWidget})';
        return 'await \$.pumpWidgetAndSettle($widget);';
      case LaunchMode.main:
        ctx.addImport(config.appImport!, prefix: 'app');
        // Waits for an async main() to finish. Wrapped in Future.sync so a
        // `void main()` compiles too (`await app.main()` would not).
        return 'await Future<void>.sync(() => app.main());\n'
            'await \$.pumpAndSettle();';
    }
  }
}
