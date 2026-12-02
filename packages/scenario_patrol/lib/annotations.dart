/// Annotations that scenario_patrol_generator discovers in your Dart code.
library;

/// Marks a function as a custom step that scenarios call with `step:`.
///
/// The function's first parameter must be `PatrolIntegrationTester $`, every
/// other parameter must be named, and it must return `Future<void>`.
/// Parameter types are limited to `String`, `int`, `double`, `bool`,
/// `Duration` and `List`s of them.
///
/// ```dart
/// @ScenarioStep('add_to_cart', description: 'Adds a product to the cart')
/// Future<void> addToCart(PatrolIntegrationTester $, {required String product}) async {
///   // ...
/// }
/// ```
class ScenarioStep {
  /// Creates a custom step called [name] (snake_case) from YAML.
  const ScenarioStep(this.name, {this.description});

  /// The name used in YAML: `- step: <name>`.
  final String name;

  /// Shown in editor completion and the `steps` command.
  final String? description;
}

/// Marks the function that starts the app before each scenario.
///
/// A project has exactly one. Its signature is
/// `Future<void> Function(PatrolIntegrationTester $, LaunchContext ctx)`.
class ScenarioLaunch {
  /// Marks the launch function.
  const ScenarioLaunch();
}
