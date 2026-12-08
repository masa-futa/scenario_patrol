---
layout: home

hero:
  name: scenario_patrol
  text: E2E test scenarios in YAML, Patrol tests in Dart
  tagline: People who are not engineers write the scenarios. Mistakes are reported with the file, line and a fix before any code is generated.
  actions:
    - theme: brand
      text: Get started
      link: /getting-started
    - theme: alt
      text: Writing scenarios
      link: /writing-scenarios
    - theme: alt
      text: Step reference
      link: /reference/steps

features:
  - title: Scenarios anyone can read
    details: A scenario is a list of steps such as tap, enterText and see. Elements are named by identifiers from a catalog, or by the text on the screen.
  - title: Mistakes before code
    details: Every mistake is reported at once, with its file, line and a suggested fix, before a test is generated. Generated code never fails to compile because of the YAML.
  - title: Plain Patrol tests
    details: The output is ordinary Patrol code, the same for the same YAML, that runs with patrol test on Android and iOS.
  - title: Completion in the editor
    details: A JSON Schema built from your project gives completion and inline errors for steps, identifiers and custom steps in VS Code.
---

```yaml
# e2e/scenarios/login.yaml
feature: Login
platforms: [android, ios]

background:
  - launch

scenarios:
  - name: logs in with valid credentials
    steps:
      - enterText: { target: login_email, text: "${env.EMAIL}" }
      - enterText: { target: login_password, text: "${env.PASSWORD}" }
      - tap: login_submit
      - see: Welcome
```

scenario_patrol is on pub.dev as [scenario_patrol](https://pub.dev/packages/scenario_patrol). The source, issues and changelog are on [GitHub](https://github.com/masa-futa/scenario_patrol). These pages are in English; [Getting started](ja/getting-started.md) and [Writing scenarios](ja/writing-scenarios.md) are also in [Japanese](ja/index.md).
