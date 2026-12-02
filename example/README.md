# scenario_patrol example

A small login app whose Patrol tests are generated from YAML.

| File | What it is |
| --- | --- |
| [e2e/scenarios/login.yaml](e2e/scenarios/login.yaml) | Scenarios |
| [e2e/test_ids.yaml](e2e/test_ids.yaml) | Identifier catalog |
| [lib/test_ids.g.dart](lib/test_ids.g.dart) | Generated keys, used in [lib/main.dart](lib/main.dart) |
| [patrol_test/launch.dart](patrol_test/launch.dart) | Launch function (`@ScenarioLaunch`) |
| [patrol_test/steps/auth_steps.dart](patrol_test/steps/auth_steps.dart) | Custom step (`@ScenarioStep`) |
| [patrol_test/generated/login_test.dart](patrol_test/generated/login_test.dart) | Generated test (committed here so it can be read; apps usually do not commit it) |

```bash
dart run scenario_patrol generate
patrol test --dart-define=EMAIL=user@example.com --dart-define=PASSWORD=secret
```

Running on devices needs Patrol's native setup for Android and iOS, which this example does not include yet.
