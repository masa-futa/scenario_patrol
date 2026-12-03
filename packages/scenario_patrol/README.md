# scenario_patrol

Runtime support for [scenario_patrol](https://github.com/masa-futa/scenario_patrol), which generates [Patrol](https://patrol.leancode.co/) E2E tests from YAML scenarios.

This package provides:

- `@ScenarioStep` and `@ScenarioLaunch` annotations (`package:scenario_patrol/annotations.dart`)
- `LaunchContext` and the helpers that generated tests call (`package:scenario_patrol/runtime.dart`)
- The `scenario_patrol` command: `dart run scenario_patrol <init|generate|validate|schema|steps>`

Add it to `dev_dependencies`; it brings in `scenario_patrol_generator`.

```dart
@ScenarioStep('add_to_cart', description: 'Adds a product to the cart')
Future<void> addToCart(
  PatrolIntegrationTester $, {
  required String product,
  int quantity = 1,
}) async {
  // ...
}
```

See the [design document](https://github.com/masa-futa/scenario_patrol/blob/main/docs/design.md) for the YAML format.
