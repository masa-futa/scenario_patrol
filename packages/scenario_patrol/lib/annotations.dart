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

/// Marks a function as a preset that scenarios name with `given:`.
///
/// A preset sets up the state a scenario starts from, before the app is
/// launched: it seeds storage, signs in a test account, or registers a
/// wrapper with `PresetContext.wrapApp` that injects fakes. Its signature is
/// `Future<void> Function(PresetContext ctx)`.
///
/// ```dart
/// @ScenarioPreset('logged_in_user', description: 'Logged in with a test account')
/// Future<void> loggedInUser(PresetContext ctx) async {
///   await TestAuthStore.saveToken('test-token');
///   ctx.wrapApp((app) => ProviderScope(overrides: [...], child: app));
/// }
/// ```
///
/// `PresetContext` is in `package:scenario_patrol/runtime.dart`.
class ScenarioPreset {
  /// Creates a preset called [name] (snake_case) in YAML.
  const ScenarioPreset(this.name, {this.description});

  /// The name used in YAML: `given: [<name>]`.
  final String name;

  /// Shown in editor completion and the `steps` command.
  final String? description;
}
