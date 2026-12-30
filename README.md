# scenario_patrol

Write E2E test scenarios in YAML, and generate [Patrol](https://patrol.leancode.co/) tests (Dart) from them. People who are not engineers write the scenarios; engineers add identifiers and custom steps, and review the generated code.

> Status: 1.1 (`1.1.0`). The YAML format, the CLI and the Dart API follow semantic versioning from 1.0; [Upgrading](docs/migration.md) lists every breaking change since 0.1 with how to migrate.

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

Mistakes are reported before any code is generated, with the file, line and a fix:

```
e2e/scenarios/login.yaml:18:14 error
  識別子 "login_sumbit" は e2e/test_ids.yaml にありません。
  もしかして: login_submit

  17 |       - enterText: { target: login_password, text: "${env.PASSWORD}" }
  18 |       - tap: login_sumbit
     |              ^^^^^^^^^^^^
```

## Getting started

scenario_patrol generates Patrol tests, so set up Patrol first: install `patrol_cli` and add Patrol's native configuration as in [Patrol's setup guide](https://patrol.leancode.co/documentation).

```yaml
# pubspec.yaml
dev_dependencies:
  patrol: ">=4.10.0 <6.0.0"
  scenario_patrol: ^1.1.0
```

```bash
dart run scenario_patrol init       # config, sample scenario, launch function template, VS Code settings (--locale ja for Japanese)
dart run scenario_patrol validate   # check the YAML (for PR CI)
dart run scenario_patrol generate   # write patrol_test/generated/*_test.dart, lib/test_ids.g.dart and the JSON Schema
dart run scenario_patrol generate --watch   # generate again on every save (Ctrl+C to stop)
dart run scenario_patrol steps      # list the steps a scenario can use
dart run scenario_patrol ids --check   # list the identifiers; warn about those no widget in lib/ has as its key
dart run scenario_patrol test       # validate and generate, then run the generated tests with patrol test
```

`test` needs `patrol` (patrol_cli) on `PATH`. Give it scenario files or folders to run only their tests, and put arguments for `patrol test` after them; they are passed on unchanged:

```bash
dart run scenario_patrol test e2e/scenarios/login.yaml e2e/scenarios/cart --flavor dev -d emulator-5554
dart run scenario_patrol test --tags smoke --dart-define=EMAIL=user@example.com
```

Each scenario file runs as its generated test, at the same relative path under `paths.output` as the YAML under `paths.scenarios`: `e2e/scenarios/cart/add.yaml` runs `patrol_test/generated/cart/add_test.dart`. Without files, every generated test runs (hand-written tests next to them do not, unless you pass `--target` yourself). The command ends with the exit code of `patrol test`.

For CI, `validate`, `generate` (and `generate --check`), `schema`, `steps`, `ids` and `doctor` take `--format json` and then print one JSON document with each problem's file, line, message and hint, and what the command did. [JSON output](docs/design.md#json-output) describes it, with an example that turns the problems into GitHub Actions annotations.

In VS Code with the [YAML extension by Red Hat](https://marketplace.visualstudio.com/items?itemName=redhat.vscode-yaml), scenario and flow files get completion and inline errors for steps, identifiers, custom steps and flows from `.scenario_patrol/schema.json`, which `generate` (or `dart run scenario_patrol schema`) writes.

From 0.4.0-dev.1, `dart run scenario_patrol doctor` checks the setup before tests run: package versions, patrol_cli, Patrol's Android and iOS configuration, the launch function, the VS Code settings and `.gitignore`. It lists every check with ✓ or what is wrong, in which file, and how to fix it, and exits 1 only on errors, so it can run in CI before `patrol test`. An app that runs its Patrol tests on Android only can set `doctor: { platforms: [android] }` in `scenario_patrol.yaml` to skip the iOS checks ([Configuration](docs/configuration.md#doctor)).

[Writing scenarios](docs/writing-scenarios.md) explains what a scenario file holds, how to point at elements, which step to use for what, and common mistakes. See [example/](example/) for a small app with its scenarios and the generated tests.

AI coding agents can write and fix scenarios too: install the [skill](packages/scenario_patrol/skills/scenario-patrol-write-scenarios/SKILL.md) that ships with the package with `dart run skills@ get scenario_patrol --skill scenario-patrol-write-scenarios` (from 0.3.0-dev.1). [Using scenario_patrol with AI agents and patrol_mcp](docs/patrol-mcp.md) explains how to set it up and how an agent runs and debugs the generated tests through Patrol's MCP server.

### Generating on save, or with build_runner

`dart run scenario_patrol generate --watch` generates once, then again whenever a scenario, a flow, the identifier catalog, a custom step, preset or launch function, a Dart file under `lib/` (for the `type` selector), `scenario_patrol.yaml` or `pubspec.yaml` changes. Saves that come together (an editor writing several files, a `git checkout`) give one run. A run with errors prints them and leaves the files generated last time as they were; stop it with Ctrl+C.

If the project already uses [build_runner](https://pub.dev/packages/build_runner), it can generate the tests and `lib/test_ids.g.dart` with the rest of its code generation instead. Add `build_runner` to `dev_dependencies`, then enable the builder and add the folders it reads to the sources in `build.yaml` (they are outside build_runner's default sources):

```yaml
# build.yaml
targets:
  $default:
    sources:
      - $package$
      - lib/**
      - test/**                # keep the folders your other builders need
      - e2e/**                 # scenarios, flows, identifier catalog
      - patrol_test/**         # custom steps, presets, launch function
      - scenario_patrol.yaml
      - pubspec.*
    builders:
      scenario_patrol_generator:scenario_patrol:
        enabled: true
```

```bash
dart run build_runner build   # or: dart run build_runner watch
patrol test
```

The output is the same as `generate`'s. Some differences:

- The paths in `scenario_patrol.yaml` are read when build_runner starts. After changing them, add any new folder to `sources` in `build.yaml` (a file outside `sources` is still read, but changing it starts no build), then restart `build_runner watch`.
- A scenario with errors fails the build and loses its generated test until it is fixed; the other scenarios' tests are kept. Errors elsewhere (the configuration, the catalog, flows, custom steps) give no output.
- The JSON Schema for editor completion is not written: run `dart run scenario_patrol schema` for it.
- If `generate` wrote the files before, the first build may ask to replace them: run `dart run build_runner build --delete-conflicting-outputs`.

## Steps

| Kind | Steps |
| --- | --- |
| Flutter actions | `launch`, `tap`, `longPress`, `enterText`, `clear`, `scrollTo`, `swipe`, `pullToRefresh`, `goBack` |
| Assertions and waits | `see`, `notSee`, `seeCount`, `seeText`, `seeEnabled`, `seeDisabled`, `waitUntilVisible`, `waitUntilExists`, `waitUntilGone`, `pumpAndSettle`, `pump` |
| Native (OS UI) | `permission: allow \| allowOnce \| deny \| { location: fine \| coarse }`, `nativeTap`, `nativeEnterText`, `openUrl`, `pressHome`, `pressBack`, and `platform:` for any `$.platform` method of your patrol version, including `$.platform.web` and `$.platform.macos` in scenarios for those platforms |
| Recording | `screenshot`, `log` |
| Control flow | `repeat: { times, steps }`, `ifVisible: { target, then, else }` (checks now, does not wait), `onPlatform: { android, ios, web, macos }`, `optional` (continues after a failure, with a log line) |
| Reuse | `include: { flow, ...args }` runs the steps of a flow file (`e2e/flows/`), generated once per test file as a function |
| Custom | `step` for custom steps written in Dart, and `given:` (file or scenario) for presets that set up a starting state before the app is launched |

Steps that call a Patrol method with named parameters accept them under the same names (`settlePolicy`, `visibleTimeout`, `timeout`, ...): `tap`, `longPress`, `enterText`, `clear`, `scrollTo`, `see`, `notSee`, `seeText`, `seeEnabled`, `seeDisabled`, `waitUntilVisible`, `waitUntilExists`, `waitUntilGone`, `nativeTap` and `nativeEnterText`. `dart run scenario_patrol steps` lists them all with descriptions. Validation messages are in English, or in Japanese with `messages.locale: ja`.

### Going back

`goBack` goes back one screen as the OS back action does inside the app, on iOS and Android: the top screen or dialog closes, and a `PopScope` can keep it open. It does not look for a back button, so custom back buttons work too. On the first screen, where the OS would close the app, the scenario fails instead. `pressBack` presses Android's own back button and can only be used in scenarios for Android.

### Device settings

`platform:` steps such as `disableWifi`, `enableAirplaneMode` or `setMockLocation` change the device, not the app, and the change stays for every later test on that device, even after a failure. Set them back in `teardown`, which runs at the end of every scenario in the file, failed or not:

```yaml
feature: Offline mode
platforms: [android]

teardown:
  - platform: enableWifi

scenarios:
  - name: shows the offline banner
    steps:
      - launch
      - platform: disableWifi
      - see: offline_banner
```

Validation warns when a scenario turns a setting on or off (a method with an `enable` / `disable` pair in your patrol version) and `teardown` does not set it again. Settings without such a pair, such as `setMockLocation`, are not checked.

### Secret values

Pass passwords and tokens with `--dart-define` and write them as `${env.NAME}`, never in YAML. Some steps can still make them readable to anyone who can read CI logs or artifacts:

| Step | What happens to an env value |
| --- | --- |
| `seeText` | A failure message leaves out both texts when the field is obscured (a password field) or the step uses an env value |
| Other steps whose target is a text with an env value (`tap: "${env.NAME}"`, `see: ...`, also inside `within` and `containing`) | Patrol's step log describes the target as "text from a --dart-define value", and a failure message names only the error type |
| `nativeTap`, `nativeEnterText`, `platform:` with an env value | Patrol's step log names only the method, and a failure message names only the error type. A method that writes its argument out keeps it: `platform: { takeNativeScreenshot: ... }` puts it into the screenshot name, without a warning |
| `log`, `screenshot` | Written to the Patrol log or into screenshot names as is. Validation warns |
| `openUrl` | Patrol's step log names only the method, and a failure message names only the error type. The OS still opens the URL in another app or the browser |
| `enterText`, `nativeEnterText` | Typed into the app. A text field that is not obscured shows it on screen, so failure screenshots and videos can show it |

Inside a flow, a parameter that some caller in the test file passes an env value to is treated as an env value, so the steps above protect it the same way.

Failure messages hide the value by leaving out the whole message; rerun with a value that is not secret to see it. Some output stays outside these helpers: Flutter's warning when a tap lands on another widget, which lists the widget found, and the device's own logs (logcat, the Xcode console). `--dart-define` values are compiled into the test build, so treat the built app as secret too.

## Upgrading

Upgrade `scenario_patrol` only; it brings the generator of the same version. Then run `dart run scenario_patrol doctor` and `validate`, fix what they report, and run `generate`, then commit the generated files it changed that your project commits ([step 4 of Upgrading](docs/migration.md#upgrading-in-general)), or `generate --check` fails in CI. [Upgrading](docs/migration.md) lists every breaking change since 0.1 with what to change, including those of 1.0: `notSee` waits, `waitGone` is `waitUntilGone`, messages are in English unless `messages.locale: ja` is set, `ctx.locale` is a `Locale`, and Dart code imports `package:scenario_patrol/scenario_patrol.dart`.

## Patrol compatibility

scenario_patrol supports patrol `>=4.10.0 <6.0.0` with patrol_cli 4.8.0 or later. The [Patrol compatibility](.github/workflows/patrol-compat.yaml) workflow runs the generated tests of [example/](example/) on each version below, weekly and on pull requests that touch the runtime or the generator; it resolves the example like a user's app, pins patrol with `dependency_overrides`, and uses the patrol_cli released with it.

| patrol | patrol_cli | Flutter | Android | iOS | Checked |
| --- | --- | --- | --- | --- | --- |
| 5.0.0-dev.2 (prerelease) | 5.0.0-dev.2 | 3.50 | ✅ 8/8 | ✅ 8/8 | 2026-12-08, 0.4.0-dev.1 |
| 4.12.0 (latest 4.x) | 4.10.0 | 3.50 | ✅ 8/8 | ✅ 8/8 | 2026-12-08, 0.4.0-dev.1 |
| 4.10.0 (lowest) | 4.8.0 | 3.50 | ✅ 8/8 | ✅ 8/8 | 2026-12-08, 0.4.0-dev.1 |
| 4.10.0 (lowest) | 4.8.0 | 3.32 | ✅ resolves, generates, analyzes | – | 2026-12-08, 0.4.0-dev.1 |

Android runs on an API 34 emulator, iOS on an iOS 26 simulator; the iOS results above come from the first local run, before the weekly CI run. On Flutter 3.32 only resolution, generation and analysis are checked: the example's Android project uses Gradle 9, which Flutter 3.32 cannot build (an app on Flutter 3.32 has an older Gradle setup). The generated code is the same for every version. patrol 5.0 needs Flutter 3.44 or later, and patrol 5 support is announced once 5.0.0 is stable and passes these tests. For which patrol_cli works with which patrol, see [Patrol's compatibility table](https://patrol.leancode.co/documentation/compatibility-table).

## Packages

| Package | |
| --- | --- |
| [`scenario_patrol`](packages/scenario_patrol) | Annotations, runtime helpers used by generated tests, and the `scenario_patrol` command |
| [`scenario_patrol_generator`](packages/scenario_patrol_generator) | Parsing, validation and code generation (pure Dart) |

## Documentation

The [documentation site](https://masa-futa.github.io/scenario_patrol/) has the pages below, a step reference and a CLI reference generated from the generator, search, and Japanese translations of the guides ([日本語](https://masa-futa.github.io/scenario_patrol/ja/)). Their Markdown is in [docs/](docs/):

- [Getting started](docs/getting-started.md): from adding the package to a first test running on a device
- [Writing scenarios](docs/writing-scenarios.md): a guide for the people who write scenarios
- [Configuration](docs/configuration.md): every key of `scenario_patrol.yaml`
- [Upgrading](docs/migration.md): breaking changes and how to migrate, version by version
- [AI agents and patrol_mcp](docs/patrol-mcp.md): the skill for AI agents that write scenarios, and running generated tests through Patrol's MCP server
- [Design](docs/design.md): the YAML format, generated code and roadmap
- [Architecture decision records](docs/adr/)

To build the site locally (Node.js 20 or later, after `flutter pub get`): `cd docs && npm ci && npm run dev`.

## Development

```bash
flutter pub get
cd packages/scenario_patrol_generator && dart test
```

Snapshot and error-message tests compare against files committed under `test/fixtures/` and `test/errors/`. After an intended change, regenerate them with `UPDATE_GOLDENS=1 dart test` and review the diff.
