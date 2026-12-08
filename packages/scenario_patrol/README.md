# scenario_patrol

Runtime support for [scenario_patrol](https://github.com/masa-futa/scenario_patrol), which generates [Patrol](https://patrol.leancode.co/) E2E tests from YAML scenarios.

| Package | What it is | Add it to your app |
| --- | --- | --- |
| [scenario_patrol](https://pub.dev/packages/scenario_patrol) | Runtime helpers, annotations and the `dart run scenario_patrol` command | Yes, in `dev_dependencies` |
| [scenario_patrol_generator](https://pub.dev/packages/scenario_patrol_generator) | Reads, validates and turns YAML scenarios into Patrol tests | No: `scenario_patrol` depends on the exact matching version |

This package provides:

- For the Dart code you write: the `@ScenarioStep`, `@ScenarioPreset` and `@ScenarioLaunch` annotations and the `LaunchContext` / `PresetContext` those functions receive (`package:scenario_patrol/scenario_patrol.dart`). This is the API that semantic versioning covers
- The helpers that generated tests call (`package:scenario_patrol/runtime.dart`). They change together with the generator, which is always the same version, so do not call them from your own code
- The `scenario_patrol` command: `dart run scenario_patrol <init|generate|validate|schema|steps>`

## Getting started

scenario_patrol generates Patrol tests, so set up Patrol first: install `patrol_cli` and add Patrol's native configuration as in [Patrol's setup guide](https://patrol.leancode.co/documentation).

The generated tests are checked on patrol 4.10.0 (with patrol_cli 4.8.0), 4.12.0 and 5.0.0-dev.2 on Android and iOS; see the [Patrol compatibility table](https://github.com/masa-futa/scenario_patrol#patrol-compatibility).

```yaml
# pubspec.yaml
dev_dependencies:
  patrol: ">=4.10.0 <6.0.0"
  scenario_patrol: ^1.0.0-dev.1
```

It brings in the matching `scenario_patrol_generator`. Then:

```bash
dart run scenario_patrol init       # config, sample scenario, launch function template, VS Code settings (--locale ja for Japanese)
dart run scenario_patrol generate   # write the Patrol tests and the JSON Schema for completion
dart run scenario_patrol generate --watch   # generate again on every save (Ctrl+C to stop)
dart run scenario_patrol test       # validate and generate, then run them with patrol test (needs patrol_cli)
```

`dart run scenario_patrol test e2e/scenarios/login.yaml --flavor dev` runs only that scenario file's test; arguments after the files go to `patrol test` unchanged.

Projects that use build_runner can generate with it instead: see [Generating on save, or with build_runner](https://github.com/masa-futa/scenario_patrol#generating-on-save-or-with-build_runner).

The [Example tab](https://pub.dev/packages/scenario_patrol/example) walks through one scenario from YAML to the generated test. The [repository README](https://github.com/masa-futa/scenario_patrol#readme) lists the steps a scenario can use, and [example/](https://github.com/masa-futa/scenario_patrol/tree/main/example) is a small app with its scenarios and generated tests.

## Custom steps


```dart
import 'package:patrol/patrol.dart';
import 'package:scenario_patrol/scenario_patrol.dart';

@ScenarioStep('add_to_cart', description: 'Adds a product to the cart')
Future<void> addToCart(
  PatrolIntegrationTester $, {
  required String product,
  int quantity = 1,
}) async {
  // ...
}
```

For AI coding agents, this package ships a skill for writing scenarios (`skills/scenario-patrol-write-scenarios/SKILL.md`); install it with `dart run skills@ get scenario_patrol --skill scenario-patrol-write-scenarios` (from 0.3.0-dev.1). See [Using scenario_patrol with AI agents and patrol_mcp](https://github.com/masa-futa/scenario_patrol/blob/main/docs/patrol-mcp.md).

## Upgrading

Upgrade `scenario_patrol` only; it brings the generator of the same version. Then run `dart run scenario_patrol doctor` and `validate`, and `generate`, and commit the generated files it changed that your project commits ([step 4](https://masa-futa.github.io/scenario_patrol/migration#upgrading-in-general)), or `generate --check` fails in CI. [Upgrading](https://masa-futa.github.io/scenario_patrol/migration) lists every breaking change since 0.1 with what to change.

The [documentation site](https://masa-futa.github.io/scenario_patrol/) has a getting started guide, [Writing scenarios](https://masa-futa.github.io/scenario_patrol/writing-scenarios), a guide to writing scenario files, the [step reference](https://masa-futa.github.io/scenario_patrol/reference/steps), and the [design document](https://masa-futa.github.io/scenario_patrol/design) with the full YAML format. The guides are also in [Japanese](https://masa-futa.github.io/scenario_patrol/ja/).
