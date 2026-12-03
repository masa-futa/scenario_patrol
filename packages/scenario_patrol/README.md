# scenario_patrol

Runtime support for [scenario_patrol](https://github.com/masa-futa/scenario_patrol), which generates [Patrol](https://patrol.leancode.co/) E2E tests from YAML scenarios.

This package provides:

- `@ScenarioStep` and `@ScenarioLaunch` annotations (`package:scenario_patrol/annotations.dart`)
- `LaunchContext` and the helpers that generated tests call (`package:scenario_patrol/runtime.dart`)
- The `scenario_patrol` command: `dart run scenario_patrol <init|generate|validate|schema|steps>`

## Getting started

```yaml
# pubspec.yaml
dev_dependencies:
  patrol: ">=4.10.0 <6.0.0"
  scenario_patrol: ^0.2.0-dev.1
```

It brings in `scenario_patrol_generator`. Then:

```bash
dart run scenario_patrol init       # config, sample scenario, launch function template, VS Code settings (--locale en for English)
dart run scenario_patrol generate   # write the Patrol tests and the JSON Schema for completion
patrol test
```

The [repository README](https://github.com/masa-futa/scenario_patrol#readme) lists the steps a scenario can use, and [example/](https://github.com/masa-futa/scenario_patrol/tree/main/example) is a small app with its scenarios and generated tests.

## Custom steps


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
