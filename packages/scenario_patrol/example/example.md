# Example

A login scenario, from YAML to a Patrol test. The complete Flutter app, with its scenarios and the generated tests, is in [example/](https://github.com/masa-futa/scenario_patrol/tree/main/example) in the repository.

## 1. Set up

scenario_patrol generates Patrol tests, so set up Patrol first: install `patrol_cli` and add Patrol's native configuration as in [Patrol's setup guide](https://patrol.leancode.co/documentation).

```yaml
# pubspec.yaml
dev_dependencies:
  patrol: ">=4.10.0 <6.0.0"
  scenario_patrol: ^0.3.0-dev.1
```

```bash
dart run scenario_patrol init --locale en
```

`init` writes `scenario_patrol.yaml`, a sample scenario, a launch function template and VS Code settings for completion.

## 2. Name the widgets a scenario uses

Engineers list identifiers once, with a description for completion:

```yaml
# e2e/test_ids.yaml
auth:
  login_email: Email field on the login screen
  login_password: Password field on the login screen
  login_submit: Log in button
home:
  home_greeting: Greeting on the home screen
```

`generate` writes `lib/test_ids.g.dart`, so the app can use them as keys:

```dart
TextField(key: TestIds.loginEmail)
```

## 3. Write the scenario

```yaml
# e2e/scenarios/login.yaml
feature: Login
platforms: [android, ios]

vars:
  wrong_password: Incorrect password

background:
  - launch

scenarios:
  - name: logs in with valid credentials
    steps:
      - enterText: { target: login_email, text: "${env.EMAIL}" }
      - enterText: { target: login_password, text: "${env.PASSWORD}" }
      - tap: login_submit
      - see: home_greeting
      - seeText: { target: home_greeting, text: "Welcome, ${env.EMAIL}" }

  - name: shows an error for a wrong password
    steps:
      - step: { name: log_in, email: user@example.com, password: wrong }
      - see: "${wrong_password}"
      - notSee: home_greeting

  - name: keeps the input after leaving the app
    steps:
      - enterText: { target: login_email, text: "${env.EMAIL}" }
      - pressHome
      - platform: openApp
      - seeText: { target: login_email, text: "${env.EMAIL}" }
```

- A bare lowercase name (`login_submit`) is an identifier; other strings are visible text
- `${env.NAME}` reads `--dart-define=NAME=...`, so passwords never live in YAML
- `pressHome` and `platform:` drive the OS; `platform:` accepts any `$.platform` method of your patrol version

`dart run scenario_patrol steps` lists every step with its description.

## 4. Add a custom step in Dart

```dart
// patrol_test/steps/auth_steps.dart
import 'package:patrol/patrol.dart';
import 'package:scenario_patrol/annotations.dart';
import 'package:my_app/test_ids.g.dart';

@ScenarioStep('log_in', description: 'Logs in from the login screen')
Future<void> logIn(
  PatrolIntegrationTester $, {
  required String email,
  required String password,
}) async {
  await $(TestIds.loginEmail).enterText(email);
  await $(TestIds.loginPassword).enterText(password);
  await $(TestIds.loginSubmit).tap();
}
```

Scenarios call it with `step: { name: log_in, email: ..., password: ... }`. Its arguments are checked against the Dart signature and offered in completion.

## 5. Validate and generate

```bash
dart run scenario_patrol validate   # in PR CI
dart run scenario_patrol generate
patrol test --dart-define=EMAIL=user@example.com --dart-define=PASSWORD=...
```

Mistakes are reported before anything is written, with the line and a fix:

```
e2e/scenarios/login.yaml:15:14 error
  The identifier "login_sumbit" is not in e2e/test_ids.yaml.
  Did you mean: login_submit
  Strings of only lowercase letters, digits and _ are identifiers. To use "login_sumbit" as visible text, write { text: login_sumbit }.

  14 |       - enterText: { target: login_password, text: "${env.PASSWORD}" }
  15 |       - tap: login_sumbit
     |              ^^^^^^^^^^^^
```

The generated test is plain Patrol code, with each step pointing back to its YAML line:

```dart
patrolTest('logs in with valid credentials', skip: notOnPlatform, ($) async {
  requireEnv({'EMAIL': _env_EMAIL, 'PASSWORD': _env_PASSWORD});
  await background($);
  // login.yaml:13  enterText: { target: login_email, text: "${env.EMAIL}" }
  await $(#login_email).enterText(_env_EMAIL);
  // login.yaml:14  enterText: { target: login_password, text: "${env.PASSWORD}" }
  await $(#login_password).enterText(_env_PASSWORD);
  // login.yaml:15  tap: login_submit
  await $(#login_submit).tap();
  // login.yaml:16  see: home_greeting
  await expectVisible($(#home_greeting));
  // login.yaml:17  seeText: { target: home_greeting, text: "Welcome, ${env.EMAIL}" }
  await expectText(
    $(#home_greeting),
    'Welcome, ${_env_EMAIL}',
    secret: true,
  );
});
```
