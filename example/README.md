# scenario_patrol example

A small login app whose Patrol tests are generated from YAML.

| File | What it is |
| --- | --- |
| [e2e/scenarios/login.yaml](e2e/scenarios/login.yaml) | Scenarios |
| [e2e/scenarios/control_flow.yaml](e2e/scenarios/control_flow.yaml) | Scenarios with control-flow steps (`optional`, `ifVisible`, `repeat`, `onPlatform`) |
| [e2e/scenarios/widget_types.yaml](e2e/scenarios/widget_types.yaml) | Elements found by widget class (`type`, for engineers) |
| [e2e/test_ids.yaml](e2e/test_ids.yaml) | Identifier catalog |
| [lib/test_ids.g.dart](lib/test_ids.g.dart) | Generated keys, used in [lib/main.dart](lib/main.dart) |
| [patrol_test/launch.dart](patrol_test/launch.dart) | Launch function (`@ScenarioLaunch`) |
| [patrol_test/steps/auth_steps.dart](patrol_test/steps/auth_steps.dart) | Custom step (`@ScenarioStep`) |
| [patrol_test/generated/login_test.dart](patrol_test/generated/login_test.dart) | Generated test (committed here so it can be read; apps usually do not commit it) |
| [.vscode/settings.json](.vscode/settings.json) | Associates the JSON Schema with the scenarios, for completion in VS Code (with the YAML extension by Red Hat). `dart run scenario_patrol generate` writes the schema to `.scenario_patrol/schema.json` |

```bash
dart run scenario_patrol test --dart-define=EMAIL=user@example.com --dart-define=PASSWORD=secret
```

`test` generates the tests, then runs them with `patrol test`; the arguments go to `patrol test` as they are.

Patrol's native setup is included: Android runs through `PatrolJUnitRunner` and [`MainActivityTest`](android/app/src/androidTest/java/dev/scenariopatrol/scenario_patrol_example/MainActivityTest.java), and iOS through the `RunnerUITests` target. The commands above need `patrol_cli` 4.8.0 or later and a running emulator or simulator. CI runs them on an Android emulator (the `e2e-android` job) and on an iOS simulator (the `e2e-ios` job). Every scenario here lists both platforms, so both jobs run all of them; only the `onPlatform` branch differs. A scenario limited with `platforms:`, such as `platforms: [android]` (which Android-only steps like `pressBack` need), is skipped on the other platform and reported as skipped, not failed. Steps under one key of `onPlatform` are left out on the other platforms, and the rest of the scenario still runs.
