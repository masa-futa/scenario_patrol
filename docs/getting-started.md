# Getting started

This page takes a Flutter app from no scenarios to a first generated Patrol test running on a device. An engineer usually does the setup once; after that, people who write scenarios only need [Writing scenarios](writing-scenarios.md).

- [What you need](#what-you-need)
- [Add the package](#add-the-package)
- [Create the starting files](#create-the-starting-files)
- [Write the launch function](#write-the-launch-function)
- [Write a scenario](#write-a-scenario)
- [Check, generate and run](#check-generate-and-run)
- [Set up the editor](#set-up-the-editor)
- [Check the setup](#check-the-setup)
- [In CI](#in-ci)
- [Next steps](#next-steps)

## What you need

scenario_patrol generates [Patrol](https://patrol.leancode.co/) tests, so Patrol must work in the app first:

- Flutter 3.32 / Dart 3.8 or later
- `patrol_cli` 4.8.0 or later, installed with `dart pub global activate patrol_cli`
- Patrol's native configuration for Android and iOS, as in [Patrol's setup guide](https://patrol.leancode.co/documentation)

scenario_patrol supports patrol `>=4.10.0 <6.0.0`; the versions tested on devices are in the [Patrol compatibility](../README.md#patrol-compatibility) table.

## Add the package

Add `patrol` and `scenario_patrol` to `dev_dependencies`:

```yaml
# pubspec.yaml
dev_dependencies:
  patrol: ">=4.10.0 <6.0.0"
  scenario_patrol: ^0.4.0-dev.1
```

Then run `flutter pub get`. `scenario_patrol` brings in the generator (`scenario_patrol_generator`) at the exact matching version; do not add it yourself.

## Create the starting files

In the root of the Flutter project, run `init` once. The templates and messages are in Japanese by default; for English, add `--locale en`:

```bash
dart run scenario_patrol init --locale en   # English (leave out --locale en for Japanese)
```

`init` creates these files, and leaves any that already exist alone:

| File | What it is |
| --- | --- |
| `scenario_patrol.yaml` | The configuration (see [Configuration](configuration.md)) |
| `e2e/scenarios/sample.yaml` | A sample scenario |
| `e2e/test_ids.yaml` | The identifier catalog: names for elements of the app, with a description each |
| `patrol_test/launch.dart` | The launch function template |
| `patrol_test/steps/` | Where custom steps written in Dart go |
| `.vscode/settings.json`, `.vscode/extensions.json` | Completion for scenario files in VS Code |
| `.gitignore` | Entries for the generated tests and the schema |

## Write the launch function

Generated tests start the app by calling the launch function in `patrol_test/launch.dart`. Run the same initialization as `main()` (Firebase, dependency injection, ...), then show the app. Pass the app the language from `app.locale` (`ctx.locale`; the app decides how, here through a `locale` parameter that goes to `MaterialApp.locale`), and wrap it with `ctx.wrap` so that presets can inject fakes. Splitting `main()` into initialization and `runApp` lets both call the same code. Replace the template's `throw UnimplementedError(...)`:

```dart
// patrol_test/launch.dart
import 'package:flutter/widgets.dart';               // Locale
import 'package:patrol/patrol.dart';
import 'package:scenario_patrol/annotations.dart';
import 'package:scenario_patrol/runtime.dart';
import 'package:my_app/main.dart';                   // bootstrap and MyApp; use your app's package name

@ScenarioLaunch()
Future<void> launchApp(PatrolIntegrationTester $, LaunchContext ctx) async {
  await bootstrap();                                    // initialization shared with main()
  final locale = appLocale(ctx.locale);                 // app.locale, such as ja, en_US or zh-Hant-TW
  await $.pumpWidgetAndSettle(ctx.wrap(MyApp(locale: locale)));   // ctx.wrap applies the presets
}

/// `app.locale` (`ja`, `en_US`, `zh-Hant-TW`, ...) as a [Locale], or null when it is not set.
Locale? appLocale(String? tag) {
  if (tag == null) return null;
  final parts = tag.split(RegExp('[-_]'));
  final subtags = parts.skip(1);
  return Locale.fromSubtags(
    languageCode: parts.first,
    scriptCode: subtags.where((s) => s.length == 4).firstOrNull,  // Hant
    countryCode: subtags.where((s) => s.length != 4).firstOrNull, // TW, US, 419
  );
}

// lib/main.dart
Future<void> main() async {
  await bootstrap();
  runApp(const MyApp());
}
```

Apps without initialization can skip the function and let the generator show a widget or call `main()` instead: see `app.launch` in [Configuration](configuration.md#app).

## Write a scenario

Give the elements scenarios need an identifier in `e2e/test_ids.yaml`:

```yaml
# e2e/test_ids.yaml
auth:
  login_email: Email field on the login screen
  login_password: Password field on the login screen
  login_submit: Log in button
```

`generate` turns the catalog into constants in `lib/test_ids.g.dart`. Use them as the widgets' keys:

```dart
import 'package:my_app/test_ids.g.dart';

TextField(key: TestIds.loginEmail, ...)
```

Then write the scenario:

```yaml
# e2e/scenarios/login.yaml
feature: Login
platforms: [android, ios]
tags: [smoke]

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

`login_submit` is an identifier from the catalog; `Welcome` is text on the screen. `${env.EMAIL}` and `${env.PASSWORD}` are values given when the tests run, and `tags` lets CI run only some scenarios. [Writing scenarios](writing-scenarios.md) explains every part, and the [step reference](https://masa-futa.github.io/scenario_patrol/reference/steps) lists every step.

## Check, generate and run

```bash
dart run scenario_patrol validate   # check the YAML; nothing is written
dart run scenario_patrol generate   # write the Patrol tests, lib/test_ids.g.dart and the JSON Schema
dart run scenario_patrol test --dart-define=EMAIL=user@example.com --dart-define=PASSWORD=secret
```

Mistakes are reported before any code is generated, with the file, the line and a fix. With `tap: login_sumbit` in the scenario above:

```text
e2e/scenarios/login.yaml:14:14 error
  The identifier "login_sumbit" is not in e2e/test_ids.yaml.
  Did you mean: login_submit
  Strings of only lowercase letters, digits and _ are identifiers. To use "login_sumbit" as visible text, write { text: login_sumbit }.

  13 |       - enterText: { target: login_password, text: "${env.PASSWORD}" }
  14 |       - tap: login_sumbit
     |              ^^^^^^^^^^^^
```

`test` validates and generates, then runs `patrol test` on the generated tests. Give it scenario files or folders to run only those; arguments for `patrol test` (`--flavor`, `--dart-define`, `--tags`, `-d`, ...) go after them and are passed on unchanged. This runs only `login.yaml`, on the device `emulator-5554` (`flutter devices` lists yours):

```bash
dart run scenario_patrol test e2e/scenarios/login.yaml -d emulator-5554 \
  --dart-define=EMAIL=user@example.com --dart-define=PASSWORD=secret
```

While you edit, `dart run scenario_patrol generate --watch` generates again on every save. Projects that already use build_runner can generate with it instead: see [Generating on save, or with build_runner](../README.md#generating-on-save-or-with-build_runner).

## Set up the editor

In VS Code, install the [YAML extension by Red Hat](https://marketplace.visualstudio.com/items?itemName=redhat.vscode-yaml) (`init` recommends it). Scenario and flow files then get completion, descriptions and inline errors for steps, identifiers, custom steps and flows, from `.scenario_patrol/schema.json`. `generate` writes the schema; `dart run scenario_patrol schema` writes it alone.

## Check the setup

```bash
dart run scenario_patrol doctor
```

`doctor` checks what `validate` does not: package versions, `patrol_cli`, Patrol's Android and iOS configuration, the launch function, the VS Code settings and `.gitignore`. Each check prints ✓ or what is wrong, in which file, and how to fix it. It exits 1 only on errors, so it can run in CI before `patrol test`.

## In CI

```bash
dart run scenario_patrol validate                # every pull request; no device, a few seconds
dart run scenario_patrol generate --check        # lib/test_ids.g.dart matches e2e/test_ids.yaml
dart run scenario_patrol test --tags smoke \
  --dart-define=EMAIL="$E2E_EMAIL" --dart-define=PASSWORD="$E2E_PASSWORD"   # generate, then patrol test on a device
```

`--tags smoke` runs the scenarios tagged `smoke`, such as `login.yaml` above. `E2E_EMAIL` and `E2E_PASSWORD` stand for the CI's secrets.

`validate`, `generate`, `schema`, `steps` and `doctor` take `--format json` and then print one JSON document with each problem's file, line, message and hint; [JSON output](design.md#json-output) has an example that turns the problems into GitHub Actions annotations. Whether generated tests are committed is a setting: see `commit` in [Configuration](configuration.md#commit).

## Next steps

- [Writing scenarios](writing-scenarios.md): the guide for people who write scenarios
- [Step reference](https://masa-futa.github.io/scenario_patrol/reference/steps) and [CLI commands](https://masa-futa.github.io/scenario_patrol/reference/cli)
- [AI agents and patrol_mcp](patrol-mcp.md): let a coding agent write scenarios and run the tests
- [example/](../example/): a small app with its scenarios and the generated tests
