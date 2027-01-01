/// A parameter of a custom step.
class StepParameter {
  StepParameter(this.name, this.type, {required this.required});
  final String name;

  /// The Dart type without `?`, such as `String` or `List<int>`.
  final String type;
  final bool required;
}

/// A function annotated with `@ScenarioStep`.
class CustomStep {
  CustomStep({
    required this.name,
    required this.function,
    required this.file,
    required this.line,
    required this.description,
    required this.parameters,
  });

  /// The YAML name (snake_case).
  final String name;

  /// The Dart function name.
  final String function;

  /// The Dart file, relative to the project root.
  final String file;
  final int line;
  final String? description;
  final List<StepParameter> parameters;

  String get location => '$file:$line';
}

/// The function annotated with `@ScenarioLaunch`.
class LaunchFunction {
  LaunchFunction(this.function, this.file, this.line, {this.callsWrap = true});
  final String function;
  final String file;
  final int line;

  /// Whether its body calls `wrap` on something (`ctx.wrap(...)`), which
  /// applies the wrappers presets register. Read from the syntax tree, so a
  /// call made in another function is missed; `doctor` only warns.
  final bool callsWrap;
  String get location => '$file:$line';
}

/// A function annotated with `@ScenarioPreset`.
class PresetFunction {
  PresetFunction({
    required this.name,
    required this.function,
    required this.file,
    required this.line,
    required this.description,
    required this.wrapsApp,
  });

  /// The YAML name (snake_case).
  final String name;

  /// The Dart function name.
  final String function;

  /// The Dart file, relative to the project root.
  final String file;
  final int line;
  final String? description;

  /// Whether its body calls `wrapApp`, which `app.launch: main` cannot
  /// apply. Read from the syntax tree, so a call made in another function
  /// is missed; `LaunchContext.expectWrapped` still catches it at run time.
  final bool wrapsApp;

  String get location => '$file:$line';
}
