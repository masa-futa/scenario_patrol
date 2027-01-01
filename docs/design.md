# scenario_patrol design

Last updated: 2026-12-07. Update this document in the same PR whenever the behavior it describes changes. The main design decisions, with their rationale and the alternatives we rejected, are recorded in [docs/adr/](adr/).

## Overview

`scenario_patrol` is a Dart package that generates [Patrol](https://patrol.leancode.co/) E2E tests (Dart) from test scenarios written in YAML. People who are not engineers write the scenarios; engineers only provide identifiers and custom steps, and review the generated code.

### Who does what

| Role | Responsibility |
| --- | --- |
| QA, directors, designers | Write and read scenarios in YAML |
| App engineers | Add identifiers (Keys), implement custom steps, review generated code |
| CI | Generate the tests and run them |

### Goals

- Cover everything Patrol can do (Flutter actions, assertions and waits, native actions) from YAML
- Report mistakes in YAML before generation, with file, line and a clear message
- Let non-engineers write scenarios without guessing, through editor completion and validation (JSON Schema)
- Generate plain, readable Dart that an engineer can follow when a test fails
- Cover what YAML cannot express with custom steps written in Dart

### Non-goals

- Owning a test runner (tests run with `patrol test`)
- Generating unit tests or widget tests (out of initial scope)
- Compatibility with other tools' YAML formats
- Recording scenarios from user interaction (a possible future topic)

## Relation to existing tools

As far as we could find, there is no established package that generates Patrol tests from YAML. Patrol itself now ships tooling for AI agents; this package complements it rather than competing with it.

### Patrol's official AI tooling

- **Agent Skills**: SKILL.md instructions that teach coding agents to write Patrol tests following best practices ([Patrol docs](https://patrol.leancode.co/documentation/other/agent-skills))
- **patrol_mcp**: an MCP server that lets AI agents run Patrol tests, keep a `patrol develop` session alive and take screenshots ([pub.dev](https://pub.dev/packages/patrol_mcp))
- Patrol has no declarative (YAML) test format (checked 2026-12-02)

### When to use which

|  | This package (YAML → Dart) | Agent Skills + patrol_mcp |
| --- | --- | --- |
| Output | Same YAML always yields the same code | May differ between runs |
| Regeneration in CI | Mechanical | Not a good fit |
| Best for | Combinations of standard actions | Complex, screen-specific interactions |
| Maintenance | Generator changes when new steps are added (mitigated by [ADR 0002](adr/0002-import-native-steps-from-patrol.md)) | No tool to maintain, but output needs review |

### Using them together

- Generate routine scenarios from YAML; let an AI agent with the official skills write custom steps (Dart) that YAML cannot express
- Ship a SKILL.md with this package so AI agents can write and fix scenario YAML and resolve validation errors
- Document how to run generated tests and investigate failures through patrol_mcp

Both are in [Using scenario_patrol with AI agents and patrol_mcp](patrol-mcp.md); the skill is `packages/scenario_patrol/skills/scenario-patrol-write-scenarios/SKILL.md`, installed with the Dart `skills` command.

## Alignment with Patrol

We align with Patrol layer by layer: fully on semantics such as waiting, on names up to Flutter actions, and on native actions by importing them from Patrol's source. Patrol has no DSL, so only the YAML structure (`feature`, `scenarios`) is our own.

| Layer | Policy | Example |
| --- | --- | --- |
| Waiting and settling | Delegate entirely to Patrol; add no waiting of our own | `tap` keeps Patrol's defaults (waits until visible, `trySettle`). Timeouts use `PatrolTesterConfig`'s `existsTimeout` / `visibleTimeout` / `settleTimeout` under the same names in `config` |
| Test structure | Follow `patrolTest` and package:test concepts | `feature` → `group`, scenario → `patrolTest`, `tags` / `skip` map to the same arguments, `teardown` → `try` / `finally` in the test body |
| Flutter action names | Use Patrol's method names | `tap`, `longPress`, `enterText`, `scrollTo`, `waitUntilVisible`, `waitUntilExists` |
| Assertion names | Patrol has none, so we name them | `see`, `notSee`, `seeEnabled` |
| Native actions | Imported from the resolved patrol package (below) | `- platform: enableWifi` |
| Selectors | Use Patrol's types and field names as they are | Under `android:`, `AndroidSelector` fields; under `ios:`, `IOSSelector` fields |

With Patrol's names, engineers can read YAML and generated code one to one, and each step behaves exactly like the Patrol method it is named after ([ADR 0001](adr/0001-align-step-names-with-patrol.md)).

### Importing native actions from Patrol

As of 4.12.0, `$.platform.mobile` has about 40 methods (notifications, device settings, permissions, camera, ...), and new ones arrive with releases (macOS in 4.11, for example). A hand-maintained mapping would never keep up, so ([ADR 0002](adr/0002-import-native-steps-from-patrol.md)):

- At generation time, read the source of the patrol package resolved by the user's project with `package:analyzer`. The package is found through `.dart_tool/package_config.json` in the project or the nearest directory above it (a pub workspace keeps it at the workspace root); if it is missing, `platform:` steps and per-platform selectors are validation errors asking for `flutter pub get`
- Public methods of `$.platform.mobile` (the concrete `MobileAutomator`) and of the `AndroidAutomator` / `IOSAutomator` interfaces that return `Future<void>` become available steps. A parameter YAML cannot write (`Offset`, enums, ...) is not offered when it is optional, and makes the method unavailable when it is required. Deprecated and `@experimental` methods, and plumbing such as `configure`, `initialize`, `markPatrolAppServiceReady` and `openPlatformApp` (which takes an app id of type `Object`), are left out. YAML-passable types are `String`, `int`, `double`, `bool`, `Duration` and selectors
- Step and argument names are the Dart method and parameter names. Descriptions come from the first paragraph of Dart doc comments; Japanese descriptions are bundled for commonly used steps
- Unknown methods (which include methods missing from the resolved patrol version) are validation errors that name the version and suggest close names. Platform-only methods are checked against `platforms` as described in "Other native actions"
- A few frequently used steps (`permission`, `pressHome`, ...) get short aliases owned by the generator, as listed in the step catalog; everything else comes from the imported list
- Device settings outlive a test: a method changes the device, not the app, and later tests on a reused device inherit it, even after a failure. When a method has an `enable` / `disable` pair in the resolved patrol (`enableWifi` / `disableWifi`, ...), validation warns once per method if a scenario or `background` calls it and the file's `teardown` calls neither of the pair. It cannot know the device's original state, so it only asks `teardown` to set the setting again ([#14](https://github.com/masa-futa/scenario_patrol/issues/14))

```yaml
- platform: enableWifi                        # no arguments
- platform: { tapOnNotificationByIndex: 0 }   # one argument
- platform:
    openUrl: "myapp://cart"
```

## Architecture

The generator processes four kinds of input in four stages and writes three outputs: test code, identifier constants and a JSON Schema. Running the tests is left to `patrol test`.

```mermaid
flowchart TB
  subgraph inputs[Inputs]
    direction LR
    scenario["Scenario YAML<br/>written by QA and others"]
    ids["Identifier catalog<br/>test_ids.yaml"]
    dart["Custom steps, presets, launch function<br/>Dart, by engineers"]
    config["Config file<br/>scenario_patrol.yaml"]
  end
  subgraph generator[scenario_patrol_generator]
    direction LR
    parse["1 Parse<br/>YAML to syntax tree, keeping line numbers"] --> resolve["2 Resolve<br/>variables, identifiers, steps"] --> validate["3 Validate<br/>report every error with its location"] --> emit["4 Emit<br/>Dart per step, formatted with dart_style"]
  end
  subgraph outputs[Outputs]
    direction LR
    tests["Test code<br/>generated/*_test.dart"]
    idsdart["Identifier constants<br/>lib/test_ids.g.dart, used as Keys in the app"]
    schema["JSON Schema<br/>schema.json, for editor completion"]
  end
  inputs --> generator --> outputs
  tests --> run["patrol test<br/>devices, emulators, CI"]
```

If validation finds any error, nothing is written and all errors are reported. The identifier catalog and custom steps are used by both the resolve and validate stages.

## YAML schema

A file holds one or more scenarios, and each scenario becomes one `patrolTest`. A step is a single-key map, `action: value`; an action without a value is written as its name alone.

Actions that take arguments always put the element in `target` (`enterText: { target: login_email, text: ... }`). If selector keys such as `id` or `text` sat directly in the action's map, the selector's `text` (find by visible text) and the text to type would share one key.

### File structure

```yaml
# yaml-language-server: $schema=../.scenario_patrol/schema.json
feature: Login                  # file-level name (becomes the group name)
tags: [smoke, auth]             # tags added to every scenario in the file
platforms: [android, ios]       # target platforms (all if omitted)

vars:                           # variables used in this file
  greeting: Welcome

background:                     # steps run at the start of every scenario
  - launch

scenarios:
  - name: logs in with valid credentials
    tags: [critical]
    steps:
      - enterText: { target: login_email, text: "${env.EMAIL}" }
      - enterText: { target: login_password, text: "${env.PASSWORD}" }
      - tap: login_submit
      - see: "${greeting}"

  - name: shows an error for a wrong password
    steps:
      - enterText: { target: login_email, text: user@example.com }
      - enterText: { target: login_password, text: wrong }
      - tap: login_submit
      - see: Incorrect password
```

### Top-level keys

| Key | Required | Description |
| --- | --- | --- |
| `feature` | yes | Name of the file; becomes the generated `group` name |
| `scenarios` | yes | List of scenarios |
| `tags` |  | Tags for every scenario (filter with `patrol test --tags`) |
| `platforms` |  | `android` / `ios` / `web` / `macos`. Generates a skip on other platforms |
| `vars` |  | Variables for this file |
| `background` |  | Steps run at the start of every scenario |
| `teardown` |  | Steps always run at the end of every scenario |
| `given` |  | Presets applied before every scenario in the file, before the scenario's own (see "Presets (given)") |
| `app` |  | Arguments passed to the launch function for every scenario in the file (see "Launch arguments (app)") |
| `config` |  | `PatrolTesterConfig` overrides for this file (`existsTimeout`, `visibleTimeout`, `settleTimeout`, `settlePolicy`). Overrides `config` in `scenario_patrol.yaml`; without either, Patrol's defaults apply (10 s and `trySettle`) |

### Scenario keys

| Key | Required | Description |
| --- | --- | --- |
| `name` | yes | Test name |
| `steps` | yes | List of steps |
| `tags` / `platforms` |  | Added to or override the file-level values |
| `skip` |  | `true` or a reason string; temporarily disables the scenario |
| `examples` |  | Data table for data-driven tests (below) |
| `given` |  | Presets applied before launch (below) |
| `app` |  | Arguments passed to the launch function (`ctx.args`), merged over the file's (see "Launch arguments (app)") |

### Variables

- `${name}`: expands `vars` and sub-flow parameters
- `vars` values are plain text or numbers, expanded at generation time; they cannot contain `${...}` themselves
- `${env.NAME}`: reads `--dart-define=NAME=value` at run time (generated as `String.fromEnvironment`). The generator collects every env value a scenario uses; if one is empty at run time, the scenario fails first with a message naming the missing values
- `${example.column}`: a value from the current `examples` row
- When a sub-flow parameter has the same name as a file variable, the parameter wins and validation warns
- Never write secrets such as passwords in YAML; always pass them through `env`. Steps that would print an env value avoid it or warn: `seeText` (`expectText(..., secret: true)`) leaves both texts out of its failure message when the expected text uses `env` or the field is obscured, and `log` / `screenshot` warn when they use `env`, because they write their value as is. A target whose text uses `env` is generated as `$(secretText(...))`, a finder that describes itself without the text, so Patrol's step log does not print it. Finders built on it (`within`, `containing`, Patrol's `hitTestable`) still list the widgets they found, and a widget's description shows its text, so a step whose failure could quote an env value (such a target, a native selector or argument, `openUrl`) also runs inside `hideSecrets`, which replaces the failure with one naming only the error type. The README lists what each step does with an env value ([#12](https://github.com/masa-futa/scenario_patrol/issues/12))

### Data-driven tests (examples)

```yaml
- name: "shows an error for ${example.case}"
  examples:
    - { case: an empty email, email: "", message: Enter your email }
    - { case: an invalid email, email: abc, message: Enter a valid email }
  steps:
    - enterText: { target: login_email, text: "${example.email}" }
    - tap: login_submit
    - see: "${example.message}"
```

Each row becomes its own `patrolTest`. Duplicate test names after expansion are a validation error, because they could not be told apart in `--name` filters or reports.

- A row is a map of column → value. Values are plain text or numbers, like `vars`: they are expanded at generation time and cannot contain `${...}` themselves. Write an empty value as `""`
- `${example.column}` works in the scenario's `name`, and anywhere in its `steps` and `app.args` that `${name}` works. In the name, other `${...}` are kept as written
- Column names are free-form (`${example.ケース}` works)
- Validation: `examples` must be a non-empty list of maps; a value that is not text or a number or that contains `${`, a column a row does not have (reported per row, at the `${example...}` that uses it, with close matches) and `${example...}` outside a scenario with `examples` (including `background` and `teardown`) are errors
- Rows that cannot be read are left out of the check, so the remaining rows are still checked for missing columns. The steps are checked once per row; a problem that does not depend on the row is reported once
- The Android test-name length check (#32) applies to each expanded name, and points at the row
- The generated test carries a `// example: file:line  { ... }` comment naming its row

### Sub-flows (include)

```yaml
# e2e/flows/login.yaml (reusable steps)
flow: login
params: [email, password]
steps:
  - enterText: { target: login_email, text: "${email}" }
  - enterText: { target: login_password, text: "${password}" }
  - tap: login_submit
```

```yaml
# in a scenario
- include: { flow: login, email: "${env.EMAIL}", password: "${env.PASSWORD}" }
```

A sub-flow is generated once as a Dart function and called from each caller. Circular includes are a validation error.

- Flow files live under `paths.flows` (`e2e/flows` by default) and have `flow` (a lowercase snake_case name, unique in the project), `steps`, and optionally `params` (a list of names; `flow` cannot be one) and `description` (shown in completion and by `steps`). They are never read as scenarios: when `paths.flows` is inside `paths.scenarios`, its files are left out of the scenarios; when `paths.scenarios` is inside `paths.flows`, the scenarios are left out of the flows; the two cannot be the same directory. A flow file found among the scenarios is an error that says where it belongs
- `include: name` runs a flow without parameters; `include: { flow: name, ...args }` gives a value, as text, for every parameter. Unknown flows and unknown arguments are errors with close names suggested, and missing arguments are errors that list them
- Inside a flow, `${param}` is a run-time value: each test file that includes the flow gets one top-level function, `_flow_<name>(PatrolIntegrationTester $, [LaunchContext Function() launchContext,] String _p_<param>, ...)`, called with the arguments in the order of `params`. Flows are emitted in name order, so the same YAML gives the same code. In a file that uses presets, flows take `launchContext` like `background` and `teardown`
- A flow can also read the `vars` of the file that includes it. A parameter with the same name wins, with a warning on the variable
- `include` can be nested in control-flow steps, and flows can use them. An `include` under an `onPlatform` key is checked for that platform alone, as the branch's other steps are. Whether an argument carries a `--dart-define` value is read from `${...}` exactly as values are, trimmed with `String.trim`
- `${example.column}` works in `include` arguments of a scenario with `examples`, so each row calls the flow with its own values; inside a flow it is an error, since one function serves every row
- A flow's steps are resolved for each test file that includes it, directly or through other flows: against every platform a scenario that includes it runs on (the generated function is shared), and against each such scenario's own platforms, so that a scenario without `platforms` does not hide a native step in a `platforms: [web]` one. A parameter that some caller in that file passes a `--dart-define` value to (directly or through other flows) is treated like `${env.NAME}`: its targets use `secretText` and `hideSecrets`, and `log` / `screenshot` warn. A scenario's `requireEnv` lists the `--dart-define` names its flows read. Problems found in a flow are reported once, at the flow file, however many files include it
- Each cycle of includes is reported once, at the `include` that closes it. A flow no scenario includes is not resolved, and validation warns that its steps are unchecked ([#41](https://github.com/masa-futa/scenario_patrol/issues/41))

### Presets (given)

Building preconditions such as "logged in" or "items in the cart" through the UI in every scenario makes scenarios long, slow and flaky. Engineers instead write presets in Dart that run before the app starts, and scenarios refer to them by name.

```yaml
feature: Checkout
scenarios:
  - name: buys from the cart
    given: [logged_in_user, cart_has_items]   # applied in order before launch
    steps:
      - launch
      - tap: checkout
```

```dart
@ScenarioPreset('logged_in_user', description: 'Logged in with a test account')
Future<void> loggedInUser(PresetContext ctx) async {
  await TestAuthStore.saveToken('test-token');   // e.g. seed storage
  ctx.wrapApp((app) => ProviderScope(            // wrap the app to inject fakes
    overrides: [apiProvider.overrideWithValue(FakeApi())],
    child: app,
  ));
}
```

- `given` can be set per file (all scenarios) and per scenario, as a name or a list of names. Unknown names are validation errors with close matches suggested
- A preset is `Future<void> name(PresetContext ctx)`, annotated with `@ScenarioPreset('snake_case_name', description: ...)`. `PresetContext` offers `wrapApp`, `locale` and `args`. Presets are discovered and validated the same way as custom steps (annotations collected with `package:analyzer`), and listed by the `steps` command and in the JSON Schema
- Order of execution: `given` (file, then scenario) → `background` → `steps`, so a preset always runs before `launch`. Files that use `given` can still put `launch` in `background`
- In a file that uses presets, each test defines a `launchContext()` function, which `launch` (in `background`, `steps` or `teardown`) calls for its `LaunchContext`. A scenario with presets returns the one its presets registered wrappers on; a scenario without returns a new one each time, as `launch` does elsewhere. Files without presets generate the same code as before
- Wrappers registered with `ctx.wrapApp` are applied by `ctx.wrap(...)` in the launch function. Right after each launch, generated code calls `expectWrapped()`, which fails the scenario if a preset registered a wrapper but `ctx.wrap(...)` was not called during that launch, instead of running without the preset's fakes. It checks that `wrap` was called, not that the widget it returned is the one started; wrappers the launch function registers itself are not checked
- The `main` launch method has nowhere to apply wrappers, so combining it with a preset that calls `wrapApp` is a validation error. Whether a preset uses it (a call, `.call(...)` or a tear-off) is read from its syntax tree, so a call made in another function is caught only by `expectWrapped()`, which generated code calls after `main()` too ([#43](https://github.com/masa-futa/scenario_patrol/issues/43))

### Launch arguments (app)

A scenario sometimes needs the app started differently: against another backend, with a feature flag on, offline. The launch function (see "Launching the app") already decides how the app starts, so a scenario passes it values instead of choosing another launch method:

```yaml
feature: Offline
app:
  args: { flavor: staging }        # every scenario in the file

scenarios:
  - name: shows an error when offline
    app:
      args: { offline: true, retries: 0 }
    steps:
      - launch
      - see: You are offline
```

```dart
@ScenarioLaunch()
Future<void> launchApp(PatrolIntegrationTester $, LaunchContext ctx) async {
  await bootstrap(
    flavor: ctx.args['flavor'] as String? ?? 'production',
    offline: ctx.args['offline'] == true,
  );
  await $.pumpWidgetAndSettle(ctx.wrap(const MyApp()));
}
```

- `app` can be set per file and per scenario, and its only key is `args`. A scenario's `args` are merged over the file's key by key, and the result is passed as `LaunchContext.args` (presets see it as `PresetContext.args`)
- Values are text, numbers and booleans, which reach Dart as `String`, `int` / `double` and `bool`. Text expands `${name}` and `${env.NAME}` like other text; a scenario that uses an env value in `args` requires it (`requireEnv`) like a step does. Lists, maps and empty values are validation errors, so the generated map literal always compiles. Argument names are any non-empty text; which names mean something is up to the launch function, so the generator does not check them
- `args` needs `app.launch: function`: `widget` and `main` call no launch function, so setting `args` with them is a validation error
- The launch method (`app.launch`, with `import` and `widget`) and `app.locale` stay project-wide, in `scenario_patrol.yaml`. They are not accepted under a file's or scenario's `app` (the error says where they belong): a per-scenario launch method would need its own import and widget configuration, and `args` covers the cases we know of through the launch function. A per-scenario `locale` can be added later without breaking anything
- A file that uses `args` (or presets) generates the per-test `launchContext()` function described in "Presets (given)", so `launch` in `background`, `steps` and `teardown` passes the scenario's own arguments. Files that use neither generate the same code as before ([#45](https://github.com/masa-futa/scenario_patrol/issues/45))

## Selectors

Elements are specified in a short form or a detailed form. Non-engineers should only need the short form; the detailed form is for cases that need precision.

### Short form (a single string)

```yaml
- tap: login_submit      # lowercase snake_case → identifier (error if not in the catalog)
- tap: Log in            # anything else → visible text
- tap: ログイン           # non-ASCII text → visible text
- tap: { text: ok }      # text that looks like snake_case must be explicit
```

The shape of the string alone decides ([ADR 0003](adr/0003-selector-short-form-by-shape.md)). A string that starts with a lowercase letter and contains only lowercase letters, digits and underscores (`^[a-z][a-z0-9_]*$`) is an identifier, and it is a validation error if it is not in the catalog. Anything else (uppercase letters, spaces, non-ASCII text, ...) is visible text.

Because the catalog's contents are not consulted, a typo in an identifier always fails validation, and adding identifiers to the catalog never changes the meaning of existing scenarios. Visible text that looks like snake_case, such as `ok` or `next`, must be written as `{ text: ok }`; otherwise validation explains how to write it.

### Detailed form (Flutter elements)

| Key | Meaning | Generated Patrol code |
| --- | --- | --- |
| `id` | Identifier (Key) | `$(#login_submit)` |
| `text` | Exact visible text | `$(shownText('Log in'))` (runtime helper: Patrol's `$('Log in')` without the text fields the user can edit; see below) |
| `textContains` | Partial visible text | `$(shownText('Log', contains: true))` (like Patrol's `$(RegExp(RegExp.escape('Log')))`, which it treats as `find.textContaining`, without editable fields) |
| `type` | Widget class (for engineers; see "Finding by widget type" below) | `$(ElevatedButton)`, or `$(product_card.ProductCard)` for a class of the app |
| `within` | Search inside another element | `$(#cart_list).$(shownText('Limited set'))` |
| `containing` | Element that contains another element | `$(ListTile).containing('Alice')` |
| `index` | Which match, when several match (0-based) | `.at(1)`; after `containing`, `distinctMatches(...).at(1)` so that an element holding several matches counts once |

```yaml
- tap: { text: Delete, within: { id: item_card }, index: 1 }
```

Visible text means text the screen shows, not what was typed into a text field. Flutter's text finders, and so Patrol's `$('...')`, also match an `EditableText` whose contents equal the text: after typing `Padding` into a search field, `tap: Padding` tapped the field instead of the search result ([#25](https://github.com/masa-futa/scenario_patrol/issues/25)). The text selectors therefore leave out text fields the user can edit; read-only ones (`SelectableText`, a `readOnly` field) are still found. A field's contents are checked with `seeText` on its identifier. `enterText` and `clear` need a field, and a text widget has no field inside, so a text target there is a validation error that asks for an identifier.

`key` is accepted as an alias of `id` for engineers used to Flutter's terms. Keys as the primary way to find elements also match the convention of Patrol's official test-writing skill.

#### Finding by widget type

`type` is for engineers; scenarios written by others use identifiers and visible text, which describe what the user sees and survive refactoring. `$(ElevatedButton)` is Patrol's `find.byType`, which matches a widget whose class is exactly the one named, not a subclass of it: if `B` extends `A`, `type: A` does not find a `B` ([#46](https://github.com/masa-futa/scenario_patrol/issues/46)).

Generated code has to import the library that declares the class, and no setting is needed to say which:

- **Flutter's widgets** are looked up in `package:flutter/widgets.dart` first, then Material, then Cupertino, and imported from the first library that exports the name, without a prefix, as Flutter code is written. Material and Cupertino are moving out of Flutter into the `material_ui` and `cupertino_ui` packages, which hold their own copies of the widgets, so a `material_ui` `ElevatedButton` is a different class from Flutter's. The package library is used when a file in the app's `lib/` imports it, otherwise Flutter's own; Flutter deprecates its own since 3.47, so generated code puts `// ignore: deprecated_member_use` above that import, as apps that support older Flutter versions do. Both export the widgets library, so it is not imported next to them.
- **Classes of the app** are the public classes declared in its `lib/`. Generated code imports the declaring file (for a `part`, the library it belongs to) by its `package:` URI, built from the `name` in `pubspec.yaml`, never by a relative path: a file imported both ways is two libraries, and its class would not be the one the app builds. The import has a prefix made from the file name (`$(product_card.ProductCard)`), so the file's other names cannot clash with the generated code's.

The names are read from the syntax tree of the source (no type resolution, so a class written in a comment or a string is not taken for one), through `.dart_tool/package_config.json` as the patrol API is (see "Alignment with Patrol"), and only when a scenario uses `type`. Validation reports, before anything is generated:

- a name found nowhere, with close names suggested; the hint says which classes `type` can name and to use `id` otherwise
- a name declared in more than one place (by Flutter and the app, or in two files of the app), which the import could not choose between
- an abstract or sealed class, which is never the exact class of a widget
- a generic class: `find.byType` matches type arguments too (`DropdownButton<String>` is not `DropdownButton<dynamic>`), and `type` takes a class name only, without type arguments
- an app class when `pubspec.yaml` has no package name, and a project where the Flutter package cannot be found (run `flutter pub get`)

What it cannot know without resolving types is whether a class is a widget at all: a class that is not compiles and simply finds nothing. Widgets of other packages cannot be named yet, which keeps the generator from guessing which library to import; validation says to use `id` for them. A widget of another package that has the same name as a class of Flutter or the app cannot be told apart from it: validation takes the name for that class, and the step looks for that class instead, so such a widget also needs `id`. If they are needed, a list of libraries in `scenario_patrol.yaml` can be added later without changing how the rest is found.

### Native elements (OS UI)

OS UI other than permission dialogs (inside WebViews, other apps, system settings, ...) is targeted with native steps, which generate selectors passed to `$.platform.mobile.tap(...)` and similar methods. Native elements have no identifier catalog, so the short form is always visible text ([ADR 0003](adr/0003-selector-short-form-by-shape.md)).

This is the opposite of Flutter steps, where `tap: agree_button` is an identifier. To keep the two from being confused, validation warns when a native step's short form looks like snake_case (`nativeTap: agree_button`) and asks for `{ text: ... }`, or `{ id: ... }` for a native resource ID. Completion descriptions of native steps also say "short form = visible text".

```yaml
- nativeTap: { text: Agree and continue }   # a button inside a WebView
- nativeTap:
    android: { resourceName: com.example.app:id/agree_button }
    ios: { label: Agree and continue }
```

| Key | Description |
| --- | --- |
| `text` / `textContains` | Visible text |
| `id` | `resourceName` on Android, `identifier` on iOS |
| `index` | Which match (Patrol's `instance`) |
| `android` / `ios` | A separate selector per platform, written with the field names of Patrol's `AndroidSelector` / `IOSSelector` (`resourceName`, `label`, `className`, ...). String, integer and boolean fields can be written |

The keys in the first rows work on both platforms; `android` / `ios` are used instead when the platforms differ, and the two forms cannot be mixed in one selector. With `android` / `ios`, every platform the step can run on needs its own selector (a scenario with `platforms: [android]` needs only `android`). A native class name is platform-specific, so it is written as `android: { className: ... }`.

As of patrol 4.12.0 the selector types are `Selector`, `AndroidSelector`, `IOSSelector`, `MobileSelector` (ios / android), `PlatformSelector` (ios / android / web) and `WebSelector`. Generated code uses `MobileSelector` for `$.platform.mobile` (`MobileSelector(android: AndroidSelector(text: 'OK'), ios: IOSSelector(text: 'OK'))`), and `AndroidSelector` / `IOSSelector` for methods of `$.platform.android` / `$.platform.ios`. Field names are imported from the resolved patrol version (see "Alignment with Patrol").

Native steps drive Android and iOS UI, so they are validation errors in a scenario whose `platforms` name web or macOS. A scenario without `platforms` runs on every platform, but native steps are still allowed there: most apps only target mobile, and requiring `platforms: [android, ios]` on every scenario that taps a permission dialog would add noise for the common case. Naming web or macOS explicitly is what makes them an error ([#11](https://github.com/masa-futa/scenario_patrol/issues/11)).

### Identifier catalog

`e2e/test_ids.yaml` is the single source of identifiers; the Dart constants used by the app are generated from it.

```yaml
# e2e/test_ids.yaml
auth:
  login_email: Email field on the login screen
  login_password: Password field on the login screen
  login_submit: Login button
cart:
  add_to_cart: "Add to cart" button on the product page
```

```dart
// lib/test_ids.g.dart (generated)
abstract final class TestIds {
  /// Login button
  static const loginSubmit = Key('login_submit');
  // ...
}

// in the app
ElevatedButton(key: TestIds.loginSubmit, onPressed: _login, child: const Text('Log in'));
```

- Descriptions appear in editor completion and listings, so non-engineers can tell which identifier is which
- Categories are for display only; identifier names are unique across the whole catalog, and so are their constant names (`switch` and `switch_id` would both become `TestIds.switchId`, which is a validation error)
- `ids --check` warns about identifiers in the catalog that the app never gives a widget as its key (see "Checking identifiers")

## Step catalog

There are three kinds of steps. Flutter actions use Patrol's method names; assertions have our own names (`see`, ...) because Patrol has no such concept; native actions call `$.platform` methods directly through `platform:`, with short aliases for the most common ones. Every step also accepts the named parameters of the Patrol method it maps to (`settlePolicy`, `visibleTimeout`, ...) under the same names. "Stage" refers to the roadmap. `T` in the generated-code column is the Finder built from the selector (for example `$(#login_submit)`).

### Launch and Flutter actions

| YAML | Description | Generated code | Stage |
| --- | --- | --- | --- |
| `launch` | Start the app (our own name; Patrol has no equivalent) | `await launch.launchApp($, ctx)` (launch function, imported with its file name as prefix; `$.pumpWidgetAndSettle(<widget>)` with the `widget` method) | MVP |
| `tap: T` | Tap (waits until visible) | `await T.tap()` | MVP |
| `longPress: T` | Long press (waits until visible) | `await T.longPress()` | v0.2 |
| `enterText: { target, text, hideKeyboard }` | Type text; `hideKeyboard: true` closes the keyboard afterwards | `await T.enterText(text)` | MVP |
| `clear: T` | Clear a text field (our own name) | `await T.enterText('')` | v0.2 |
| `scrollTo: T` | Scroll until visible | `await T.scrollTo()` | MVP |
| `swipe: { target, direction, distance }` | Swipe on a Flutter element (our own name). `direction` is the way the finger moves (`up` / `down` / `left` / `right`); `distance` is in logical pixels (default 300) | `await swipeOn(T, SwipeDirection.left)` (runtime helper: waits until visible, `tester.drag`, then `pumpAndTrySettle`) | v0.2 |
| `pullToRefresh: T` | Pull to refresh (our own name) | `await pullToRefreshOn(T)` (runtime helper: waits until visible, `tester.fling(T, const Offset(0, 300), 1000)`, then `pumpAndTrySettle`) | v0.2 |
| `goBack` | Go back one screen as the OS back action does inside the app, on every platform (our own name: Patrol has no Flutter-level back, and `WidgetTester.pageBack` only finds the standard back buttons). Fails where the OS would close the app | `await goBack($)` (runtime helper: sends Flutter's `popRoute`, as Android's back button does, so `PopScope`, dialogs, nested navigators and `Router` behave as on the device; then `pumpAndTrySettle`) | v0.2 |

### Assertions and waits

| YAML | Description | Generated code | Stage |
| --- | --- | --- | --- |
| `see: T` | Is visible (waits until visible, then asserts) | `await expectVisible(T)` (runtime helper) | MVP |
| `notSee: T` | Does not exist (waits until gone, then asserts; fails after `timeout`, `existsTimeout` by default). Before 1.0 it checked once without waiting, which failed on elements that go away after loading or saving | `await expectGone(T)` (runtime helper: `waitUntilGone`, then `expect(T, findsNothing)`; passes at once, without pumping, when nothing is found) | MVP (waits from 1.0) |
| `seeCount: { target, count }` | Exactly this many now (does not wait) | `expect(T, findsNWidgets(count))`; with `containing`, `distinctMatches(T)` so that an element holding several matches counts once | v0.2 |
| `seeText: { target, text }` | Element's text matches (waits until visible). The text is read from the first match: a `Text`, `RichText` or text field, or else the first of those inside it, such as a button's label | `await expectText(T, text)` (runtime helper) | v0.2 |
| `seeEnabled: T` / `seeDisabled: T` | Element is enabled / disabled, read from its semantics (waits until visible and in that state) | `await expectEnabled(T)` / `await expectDisabled(T)` (runtime helpers) | v0.3 |
| `waitUntilVisible: T` | Wait until visible (for engineers) | `await T.waitUntilVisible(timeout: ...)` | MVP |
| `waitUntilExists: T` | Wait until present, even off screen (for engineers) | `await T.waitUntilExists(timeout: ...)` | v0.2 |
| `waitUntilGone: T` | Wait until gone (for engineers; our own name, after `waitUntilVisible` and `waitUntilExists`). Fails after `timeout`, `existsTimeout` by default. Called `waitGone` before 1.0; validation answers `waitGone` with the new name | `await waitUntilGone(T)` (runtime helper that pumps until `findsNothing`) | v0.2 (renamed in 1.0) |
| `pumpAndSettle` | Wait until the screen settles (for engineers) | `await $.pumpAndSettle()` | MVP |
| `pump: 500ms` | Advance a fixed time, for never-ending animations (for engineers) | `await $.pump(const Duration(milliseconds: 500))` | v0.2 |

There is no fixed-time sleep step, because sleeps make tests flaky; the docs point to `see` and `waitUntilVisible` instead.

#### Enabled and disabled ([#47](https://github.com/masa-futa/scenario_patrol/issues/47))

A scenario writer could not check that a "Reset to default" button is greyed out before an action and enabled after it (#10). The decisions:

- **Two steps, `seeEnabled` and `seeDisabled`**, not an option on `see` (`see: { target, enabled: false }`). Each reads as a sentence and takes the short form (`seeDisabled: reset_button`), like `see` / `notSee`; an option would force the map form and mix two checks (visible, and in a state) in one step. A single step with a value (`seeState: { target, state: disabled }`) was rejected for the same reason. Validation answers `see` with `enabled` or `disabled` by naming the two steps. The names follow the assertion policy above: Patrol has no assertions, and `see...` is the family of checks (`seeText`, `seeCount`).
- **The state is read from the semantics tree**, the flags `hasEnabledState` / `isEnabled` that accessibility services read ("dimmed" in TalkBack, VoiceOver). Material buttons (`ButtonStyleButton`, `IconButton`), switches, checkboxes, `ListTile`, text fields and `CupertinoSwitch` set them, and so does `Semantics(enabled: ...)` in a custom widget, so one rule covers them all without a list of widget types. Reading `onPressed` / `enabled` from the widget was rejected as the main rule: it needs a case per widget type, misses custom widgets, and the field means something different in each (a `Switch` has `onChanged`). The one exception is `CupertinoButton`, which tells semantics nothing about its state and keeps its tap action when disabled, so its own `enabled` is read. The node is the element's own, else the first inside it (an identifier on a wrapper around a button), else the nearest around it (a button found by its label text). An element with no state anywhere fails with a message that says to point at the control or add `Semantics(enabled: ...)`, rather than guessing. The helper turns semantics on (`ensureSemantics`) only while it reads, since it may be off on the device.
- **It waits, like `see`**: until the element is visible and in the expected state, failing after `timeout` (`visibleTimeout` by default). A check that passes only once the state holds is never wrong, and a button that becomes enabled after a request finishes is common; checking only once would need a wait in front of it, which `seeText` shows writers get wrong.
- A target whose text uses `env` runs inside `hideSecrets`, as `see` does, because the failure message describes the finder.

### Aliases for common native actions

Aliases exist only for actions that are long to write with `platform:` or that bundle several calls in a runtime helper. Aliases that call a single Patrol method keep that method's name.

| YAML | Description | Generated code (under `$.platform.mobile.`) | Stage |
| --- | --- | --- | --- |
| `permission: allow` | Allow while in use; does nothing if no dialog is shown, and on web and macOS, which have no such OS dialog (validation warns when `platforms` names them) | `isPermissionDialogVisible()`, then `grantPermissionWhenInUse()` | MVP |
| `permission: allowOnce` | Allow this time only | Same check → `grantPermissionOnlyThisTime()` | v0.2 |
| `permission: deny` | Deny | Same check → `denyPermission()` | MVP |
| `permission: { location: fine }` | Choose location precision (`fine` / `coarse`); does nothing if no dialog is shown | `selectLocationPrecision($, LocationPrecision.fine)` (runtime helper: the same check, then `selectFineLocation()` / `selectCoarseLocation()`) | v0.2 |
| `nativeTap: N` | Tap OS UI (`{ target: N, timeout: 5s }` to pass Patrol's `timeout`) | `tap(<MobileSelector>)` | v0.2 |
| `nativeEnterText: { target, text }` | Type into an OS text field | `enterText(<MobileSelector>, text: ...)` | v0.2 |
| `openUrl: URL` | Open a deep link | `openUrl(url)` | v0.2 |
| `pressHome` | Go to the home screen | `pressHome()` | v0.2 |
| `pressBack` | Android's back button (Android only: the scenario's `platforms` must be `[android]`; the error points to `goBack`) | `$.platform.android.pressBack()` | v0.2 |

### Other native actions (platform:)

Native actions without an alias are called by writing the `$.platform` method name under `platform:`. Available methods and arguments are read from the patrol package used by the project at generation time (see "Alignment with Patrol"), so this document does not fix the list; use the `steps` command and editor completion.

- Arguments use the Dart parameter names, and positional parameters are written by name too. A method with a single positional parameter takes the value directly, unless the value is a map of the method's parameter names (`{ tap: { text: Done } }` passes a selector; `{ tap: { selector: { text: Done }, timeout: 5s } }` passes both arguments)
- Enable/disable pairs stay separate steps, as in Patrol (`enableWifi`, `disableWifi`)
- A method of `$.platform.mobile` works on Android and iOS and is called there. A method that only `$.platform.android` or `$.platform.ios` has (`pressDoubleRecentApps`, `closeHeadsUpNotification`, ...) needs the scenario's `platforms` to be that platform alone, so that it never runs where it does not exist. A method both have with different arguments but `$.platform.mobile` lacks is called on the one platform named in `platforms`
- Web and macOS use `$.platform.web` and `$.platform.macos` the same way ([#59](https://github.com/masa-futa/scenario_patrol/issues/59)): a scenario whose `platforms` is `[web]` or `[macos]` alone calls that automator, also for a name `$.platform.mobile` has too (`enableDarkMode`, `tap`, ...); a method only one of them has needs `platforms` to be that platform alone, and a `$.platform.mobile` method in a scenario for web or macOS is an error, as for the other native steps. Under an `onPlatform` key the key's platform decides. A `WebSelector` argument is written like a native selector: the short form is visible text, and the map form uses `WebSelector`'s fields (`role`, `label`, `placeholder`, `text`, `altText`, `title`, `testId`, `cssOrXpath`); `$.platform.macos` takes an `IOSSelector`, written as for iOS. `List<String>` arguments are YAML lists. `closePage` and `switchToPage` are not offered: their page ID only comes from methods that return it (`openNewPage`, `waitForPopup`), and YAML cannot keep a returned value. Methods Patrol marks `@experimental`, such as the foldable `setFoldPosture` and `setHingeAngle`, are not offered either (see "Open questions")

```yaml
- platform: enableDarkMode
- platform: openNotifications
- platform: { tapOnNotificationByIndex: 0 }
- platform:
    setMockLocation: { latitude: 35.68, longitude: 139.76 }
```

```yaml
feature: Sign in
platforms: [web]
scenarios:
  - name: sign in from the browser
    steps:
      - launch
      - platform: { grantPermissions: { permissions: [clipboard-read] } }
      - platform:
          enterText: { selector: { label: Email }, text: user@example.com }
      - platform: { tap: { role: button, text: Log in } }
      - platform: { pressKeyCombo: { keys: [Control, a] } }
```

| Category | Main methods in 4.12.0 |
| --- | --- |
| Notifications | `openNotifications`, `closeNotifications`, `tapOnNotificationByIndex`, `tapOnNotificationBySelector` |
| Device settings | `enableDarkMode`, `enableWifi`, `enableCellular`, `enableBluetooth`, `enableAirplaneMode` (each with a `disable` counterpart), `openQuickSettings` |
| Device actions | `openApp`, `pressRecentApps`, `swipeBack`, `pressVolumeUp`, `pressVolumeDown`, `tapAt`, `swipe` |
| Camera and images | `takeCameraPhoto`, `pickImageFromGallery`, `pickMultipleImagesFromGallery` |
| Location | `setMockLocation`, `stopMockLocation` |
| Android only | `pressDoubleRecentApps`, `enableLocation`, `disableLocation` |
| Web only | `enterText` / `tap` / `scrollTo` with a `WebSelector`, `grantPermissions`, `clearPermissions`, `addCookie`, `clearCookies`, `pressKey`, `pressKeyCombo`, `goBack`, `goForward`, `setClipboard`, `switchToInitialPage`, `acceptNextDialog`, `dismissNextDialog` (`enableDarkMode` / `disableDarkMode` too) |
| macOS only (4.11+) | `tap`, `waitUntilVisible`, `tapAlertButton`, `tapMenu` |

### Recording and control flow

| YAML | Description | Generated code | Stage |
| --- | --- | --- | --- |
| `screenshot: name` | Screenshot. patrol 4.x takes it on Android (4.10+) and web (4.12+) and does nothing on iOS and macOS, so validation warns when `platforms` names them, or names web while the project resolves patrol 4.10 or 4.11 | `await $.takeNativeScreenshot('name')` | v0.2 |
| `log: message` | Write a line to the Patrol log | `$.log('message')` | v0.2 |
| `include: { flow, ...args }` | Call a sub-flow | Call to the generated function | v0.3 |
| `step: name` / `step: { name, ...args }` | Call a custom step | Call to the engineer's Dart function | MVP |
| `repeat: { times, steps }` | Repeat | `for` loop | v0.3 |
| `ifVisible: { target, then, else }` | Run if visible now (does not wait); `else` is optional | `if (T.visible) { ... } else { ... }` | v0.3 |
| `onPlatform: { android: [...], ios: [...], web: [...], macos: [...] }` | Branch per platform; does nothing on a platform without a key | `await onPlatform(android: () async { ... }, ...)` (runtime helper built on Patrol's `patrolTargetPlatform`, like `platforms:`; `defaultTargetPlatform` reports the host OS on web, and `dart:io`'s `Platform` is unavailable there) | v0.3 |
| `optional: [...]` | Continue on failure: the remaining nested steps are skipped and a line naming the `optional` step's `file:line`, the nested step that failed (its `file:line`) and the error goes to the Patrol log | `await runOptional($.log, 'file.yaml:12', (optionalAt) async { optionalAt('file.yaml:13'); ... })` (runtime helper; `try` / `catch` plus the log; each nested step, at any depth, passes its location before it runs) | v0.3 |

The steps nested in these four are validated like any other steps, at any depth, and the generated code keeps the YAML comment above each. Under an `onPlatform` key they are validated as if `platforms` were that platform alone (native steps under `android` / `ios`, Android-only steps under `android`, ...); a key for a platform the scenario's `platforms` excludes is a warning, as its steps never run. A nested step that could print a `--dart-define` value on failure runs through `hideSecrets` as at the top level, so the error `optional` logs does not show the value. `ifVisible` reads `visible` once, which looks at the current frame and never throws, so its target needs no `hideSecrets`.

`$.platform.web` and `$.platform.macos` are called through `platform:` (see "Other native actions"). The aliased native steps (`nativeTap`, `permission`, `openUrl`, ...) stay Android and iOS only. Foldable actions are not offered while Patrol marks them experimental (see "Open questions").

## Extension: custom steps

Processing that built-in steps cannot express well is written by engineers as Dart functions and called from YAML with `step`. This is the escape hatch that keeps the YAML spec from growing without bound.

### Writing a step (engineers)

```dart
// patrol_test/steps/cart_steps.dart
import 'package:patrol/patrol.dart';
import 'package:scenario_patrol/scenario_patrol.dart';

@ScenarioStep('add_to_cart', description: 'Adds the given product to the cart from the product list')
Future<void> addToCart(
  PatrolIntegrationTester $, {
  required String product,
  int quantity = 1,
}) async {
  await $('Products').tap();
  await $(product).scrollTo().tap();
  for (var i = 0; i < quantity; i++) {
    await $(#add_to_cart).tap();
  }
  await $('Added to cart').waitUntilVisible();
}
```

### Calling a step (YAML)

```yaml
- step: { name: add_to_cart, product: Limited set, quantity: 2 }
- step: clear_cart        # name only when there are no arguments
```

### Rules

- The first parameter is always `PatrolIntegrationTester $`; all others are named
- Parameter types are limited to `String` / `int` / `double` / `bool` / `Duration` and `List`s of them (types YAML can pass)
- `@ScenarioStep` names are snake_case and must not clash with built-in step names
- The return type is `Future<void>`
- The function is public (no leading `_`), because generated tests call it from another library
- Generated tests import each step file with its file name as prefix and call `cart_steps.addToCart($, ...)`, so step functions never clash with generated names (`background`, `teardown`) or with each other

### Discovery

- At generation time, Dart files under `paths.steps` and the directory that holds `paths.output` (`patrol_test/`, skipping files that start with the generated header, hidden directories such as `.dart_tool/`, and `build/`) are parsed with `package:analyzer` to list functions annotated with `@ScenarioStep`
- Only the syntax tree is used, without type resolution, so discovery is fast, needs no Flutter SDK and works across analyzer versions. Annotations are matched by name
- The list drives YAML validation (unknown names, missing required arguments, type mismatches) and JSON Schema completion
- `description` and parameter docs (Dart doc comments) are shown in editor completion and the `steps` command

### Adding built-in steps (plugins, after 1.0)

To reuse steps across projects (for example, dialogs of a company design system), the mapping from step names to generated code can be shipped as a Dart package.

```dart
class MyDesignSystemPlugin extends ScenarioPlugin {
  @override
  Map<String, StepEmitter> get steps => {
    'closeAppDialog': (ctx) => 'await \$(#app_dialog_close).tap();',
  };
}
```

Splitting extensions into custom steps (per project) and plugins (across projects) keeps project-specific needs out of the package's own spec.

## CLI, configuration and build_runner

Generation is driven by a CLI (`dart run scenario_patrol <command>`), and a build_runner Builder can produce the same files (see "build_runner integration (v0.4)"). A CLI is easier to debug and makes it easier to format error messages well, so the CLI stays the main way and the generator does not need build_runner.

### Configuration file

```yaml
# scenario_patrol.yaml (project root)
paths:
  scenarios: e2e/scenarios
  flows: e2e/flows
  ids: e2e/test_ids.yaml
  steps: patrol_test/steps          # where custom steps are discovered
  output: patrol_test/generated
  ids_dart: lib/test_ids.g.dart

commit:                             # whether generated files are committed
  tests: false                      # test code (default false: generated right before running)
  ids: true                         # identifier constants (default true: the app build needs them)

app:
  launch: function                  # function (default): @ScenarioLaunch function / widget / main
  locale: ja                        # app locale during tests, a language tag (passed as ctx.locale, a Locale)
  # only for the widget method
  # import: package:my_app/main.dart
  # widget: const MyApp()

config:                             # PatrolTesterConfig for every file (same keys as a file's config)
  visibleTimeout: 10s               # existsTimeout / visibleTimeout / settleTimeout / settlePolicy
  settlePolicy: trySettle

messages:
  locale: en                        # language of validation messages and schema descriptions (en, the default / ja)

doctor:
  platforms: [android]              # which platforms doctor checks (android / ios); see "Checking the setup (doctor)"
```

There is no timeout setting of our own: timeouts are always `PatrolTesterConfig` values under Patrol's names. A file's `config` overrides the project's `config` key by key, and a step's named parameters (`visibleTimeout`, ...) override both. `app.locale` (the app's language during tests) and `messages.locale` (the language of validation messages) are separate settings.

Paths under `paths` must stay inside the project (no absolute paths or `..`), because `generate` writes and deletes files there. `generate` only replaces or deletes files that start with its own `// GENERATED by scenario_patrol` header; if a planned output is a hand-written file, it writes nothing and reports the file. A missing scenario directory is an error, and when no scenario file is found, no generated test is deleted (a warning says how many remain; with `commit.tests: true`, `generate --check` fails on them). The identifier constants are never treated as a stale test, even if `ids_dart` is named like one. `paths.ids` and `paths.ids_dart` cannot be the schema file, and `generate` / `schema` only replace a schema whose `title` is scenario_patrol's. Before changing anything, `generate`, `schema` and `init` check that every planned file is inside the project once symbolic links are resolved and that no two writes land on the same file, and stale tests are looked for without following links. The output directory itself must resolve inside the project before generated tests are looked for in it, and a file there that cannot be read is treated as hand-written; `generate --check` reports it instead, since it cannot tell whether the file is up to date. All output is built before the first write; if a write fails, the changes so far are undone: a written file gets its old content back only if it still holds what the run wrote, at the same resolved path (otherwise it is reported, not overwritten), a stale test is moved aside until the run succeeds and moved back, and directories the run created are removed if empty. A stale test moved aside that cannot be deleted after a successful run is reported, and so is a copy a stopped run left behind (`.<name>.scenario_patrol-undo`), which `validate` and `generate` warn about with the file it was, without deleting it: after a stopped run it may be the only way back to that file, though a successful run whose cleanup failed leaves the same copy. Stale tests and unreadable paths come from one look at the output directory per run. Custom steps are looked for without entering an output directory that leads outside the project. There is no lock, so a change made between that check and the undo can still be lost ([#13](https://github.com/masa-futa/scenario_patrol/issues/13), [#21](https://github.com/masa-futa/scenario_patrol/issues/21), [#29](https://github.com/masa-futa/scenario_patrol/issues/29)).

### Launching the app

By default the generator calls a launch function written by engineers (`@ScenarioLaunch`) ([ADR 0004](adr/0004-default-launch-function.md)). Real apps initialize Firebase, DI and more in `main()`, so the launch function calls the same initialization and tests start close to production. `init` generates a template.

| `app.launch` | What it does | Preset `wrapApp` | Best for |
| --- | --- | --- | --- |
| `function` (default) | Calls the launch function | Applied by `ctx.wrap(...)` in the launch function | Almost every app |
| `widget` | `$.pumpWidgetAndSettle(<configured widget>)` | Applied by generated code | Small apps without initialization, examples |
| `main` | Awaits `app.main()` (`await Future<void>.sync(() => app.main())`, which works for both `void` and async `main`), then `$.pumpAndSettle()` | Not available (validation error) | Apps whose `main()` cannot be split |

```dart
// patrol_test/launch.dart (template generated by init)
@ScenarioLaunch()
Future<void> launchApp(PatrolIntegrationTester $, LaunchContext ctx) async {
  await bootstrap();                                    // initialization shared with main()
  await $.pumpWidgetAndSettle(ctx.wrap(const MyApp())); // applies preset fakes and the locale
}

// lib/main.dart (the app only splits initialization from runApp)
Future<void> main() async {
  await bootstrap();
  runApp(const MyApp());
}
```

- `LaunchContext` carries the wrappers registered by presets (`wrap`), the locale (`locale`, a Flutter `Locale` read from the language tag in `app.locale`, such as `ja`, `en-US` or `zh-Hant-TW`; validation rejects anything else) and scenario arguments (`args`, from the file's and scenario's `app.args`; see "Launch arguments (app)")
- A project has exactly one launch function, discovered like custom steps (`package:analyzer`, in the same directories). None, or more than one, is a validation error
- Flavors and backends are switched inside the launch function by reading `--dart-define` values (for the whole run) or `ctx.args` (per file or scenario)

### Committing generated files and CI

Whether generated files are committed is the project's choice, and the package supports both ([ADR 0005](adr/0005-generated-files-commit-policy.md)). By default test code is not committed and identifier constants are. If test code were committed, non-engineers would have to run the generator locally after every YAML change. The setting lives under `commit` in `scenario_patrol.yaml`, not in `build.yaml`, so the CLI and the builder read the same value.

| Setting | What `init` does | In CI |
| --- | --- | --- |
| `commit.tests: false` (default) | Adds the output directory to `.gitignore` | The `test` command generates, then runs `patrol test` |
| `commit.tests: true` | Leaves `.gitignore` alone | `generate --check` verifies committed test code matches the YAML |
| `commit.ids: true` (default) | Leaves `.gitignore` alone | `generate --check` verifies `test_ids.g.dart` matches `test_ids.yaml` |
| `commit.ids: false` | Adds `ids_dart` to `.gitignore` | Run `generate` before building the app |

```bash
# CI with the default settings
dart run scenario_patrol validate                # every PR; no device, a few seconds
dart run scenario_patrol generate --check        # detect a stale test_ids.g.dart
dart run scenario_patrol test --tags smoke       # generate, then patrol test
```

With build_runner, run `dart run build_runner build` before `patrol test`; configuration is read the same way. `generate --check` still checks what build_runner wrote, as the output is the same.

### Commands

| Command | Description |
| --- | --- |
| `init` | Create the config file, directories, a sample scenario, the identifier catalog, the launch function template and VS Code settings for completion (`--locale ja` for Japanese templates and messages) |
| `generate` | Validate the YAML and generate test code, identifier constants and the JSON Schema (`--watch` regenerates on save; `--check` writes nothing and exits 1 if committed generated files differ) |
| `validate` | Validate only, without generating (for PR CI; exits 1 on errors) |
| `steps` | List available steps (built-in and custom) with descriptions |
| `ids` | List the identifier catalog, marking identifiers no scenario uses (`--format json` gives the scenarios that use each one; `--check` also warns about identifiers no widget in the directories read has as its key; see "Checking identifiers") |
| `schema` | Write the JSON Schema for editor completion to `.scenario_patrol/schema.json`, without reading scenarios |
| `doctor` | Check the project setup before tests run: package versions, patrol_cli, `patrol:` in pubspec.yaml, Android and iOS configuration, the launch function, VS Code settings and `.gitignore` (see "Checking the setup (doctor)"; exits 1 on errors) |
| `test` | Run `generate`, then `patrol test` on the generated tests (of the scenario files or folders given first; remaining arguments go to `patrol test` unchanged) |

```bash
dart run scenario_patrol generate
dart run scenario_patrol test --tags smoke --dart-define=EMAIL=test@example.com
dart run scenario_patrol test e2e/scenarios/login.yaml e2e/scenarios/cart -- --flavor dev
```

`test` ([#51](https://github.com/masa-futa/scenario_patrol/issues/51)) validates and generates like `generate`, and stops with the diagnostics if there is an error. Arguments before the first one that starts with `-` (or before `--`, which is dropped) are scenario files or folders, relative to the current directory; everything from there goes to `patrol test` unchanged (`--flavor`, `--dart-define`, `--tags`, `--device`, ...). Each scenario file is passed as `--target` with its generated test, found with the same mapping that writes it: the path under `paths.scenarios`, under `paths.output`, with `_test.dart` for `.yaml` / `.yml` (`e2e/scenarios/cart/add.yaml` → `patrol_test/generated/cart/add_test.dart`). A folder stands for every scenario under it. A path that does not exist, is outside `paths.scenarios`, is not a scenario (a flow file, say) or is a folder without scenarios is a usage error (exit 64), reported before anything is written. With no paths, every generated test is passed, so hand-written tests next to them do not run, unless the arguments for patrol already contain `--target` / `-t`, which then decide alone. A test whose path has a comma is an error before anything is written (exit 1), since patrol splits `--target` values at commas. Before running, the command prints the `patrol test` command line with the values of `--dart-define` replaced by `***`, since they often carry secrets; patrol gets them unchanged. patrol's output is passed through and its exit code is the command's. If `patrol` is not found (patrol_cli not installed, or not on `PATH`), the command says how to install it and exits 1; it does not install anything. Any other failure to start it is shown with its reason, also with exit 1. Scenarios are named by path only, not by scenario name, which is not unique across files.

### Watching (`generate --watch`, v0.4)

`generate --watch` runs `generate`, then runs it again after changes, until Ctrl+C (or SIGTERM). Each run takes the same path as `generate`: every output is built before the first write, and a failed write is undone (`OutputPlan`), so a run never leaves a half-written output. A run with errors prints them as `generate` does, says the previous files were kept, and watching goes on; so does a run that fails to read a file (one a `git checkout` removed while it was read). The exit code is 0 when it is stopped. It prints text only: `--format json` gives one document when a command ends, which a command that keeps running does not, so the two cannot be combined (nor `--watch` and `--check`).

- **What is watched**: the scenario and flow directories (`.yaml` / `.yml`), the directories searched for custom steps, presets and the launch function (`.dart`, see `dartSearchDirs`), the app's `lib/` (`.dart`, read for the `type` selector's widget classes), the identifier catalog, `scenario_patrol.yaml`, `pubspec.yaml` (the package name for the `type` selector's imports, and patrol's `test_directory` and `package_name` for test names) and `pubspec.lock` (which decides the patrol version and so the available steps). What `generate` writes (generated tests under the output directory, told apart by their header as custom step discovery does, or, once deleted, by the scenario they come from; `ids_dart`; the schema) and hidden files (editor swap files, copies a run moved aside) are ignored, so a run never starts another; other files under the output directory still count, as it may hold inputs (`output: .`). The watched set is worked out again after each run, as `scenario_patrol.yaml` may have moved the paths. A directory that does not exist yet is seen from its closest existing parent, and creating any directory on the way to it counts as a change, so the next run watches one level further. When new watchers are set up (the first run, or moved paths), the files are compared with how they were before the run (modification time and size), so a save made while the run read them, before the watchers were ready, still gives another run. A watcher that fails is reported, and a run follows that sets up every watcher again and catches what was missed the same way.
- **Debounce**: a run starts 300 ms after the last change, so a burst of saves (an editor writing several files, a `git checkout`) gives one run. A change during a run gives one more run after it. Ctrl+C is handled by the command, and a run is synchronous, so a stop never interrupts a write.
- **How**: directories are watched recursively with `package:watcher` (`Directory.watch` cannot watch recursively on Linux); files outside them, like `scenario_patrol.yaml` at the root, with a non-recursive `Directory.watch` of their directory, which also sees editors that save by writing a new file and renaming it.

### Checking the setup (doctor)

`doctor` ([#50](https://github.com/masa-futa/scenario_patrol/issues/50)) checks what `validate` does not: whether the project can run the generated tests at all. Each check prints ✓ or a finding with a level, the file and a fix. Only errors make it exit 1, so it fits CI before `patrol test`; `--format json` prints the checks as one document (see "JSON output"). Missing folders, a project without `android/` or `ios/`, and files that cannot be read are reported, never a crash; a file that cannot be read is an error, except `.vscode/settings.json`, `ios/Podfile` and `.gitignore`, whose problems are warnings anyway. Messages follow `messages.locale`. `--verbose` also reports which `patrol` and `git` come first on the `PATH` (as info; on POSIX only files that may be executed count).

Which platforms are checked ([#76](https://github.com/masa-futa/scenario_patrol/issues/76)): `doctor.platforms` in `scenario_patrol.yaml` (`android`, `ios`) decides when it is set; a platform it leaves out is skipped with a note, and one it lists without its folder is a warning. Without it, a platform is checked when its folder exists and some scenario can run on it: when there are scenarios and every one of them (with its own `platforms`, or its file's) leaves the platform out, its checks, and its id under `patrol:`, are skipped with a note. A scenario file that cannot be read or has an unexpected shape counts as running everywhere, and so does a project with no scenario yet, so checks are skipped only when that is certain. When a platform checked this way has errors, a note shows the `doctor.platforms` that skips it. Only scenario files are looked at: a project that also passes hand-written tests to `patrol test` should list its platforms in `doctor.platforms`.

| Area | Checks | Level when wrong |
| --- | --- | --- |
| Configuration | `scenario_patrol.yaml` loads (the same problems `validate` reports for it) | error |
| Packages | `pub get` has run; `scenario_patrol` and `scenario_patrol_generator` resolve to the same version (and the running generator is that one); patrol is within the supported range. Versions come from `pubspec.lock` (the workspace's, in a pub workspace), or from a workspace package's own pubspec.yaml when the lock file does not list it; a lock file that cannot be read is said so. A package config found in a folder above that does not list the project (compared with symbolic links resolved) means the project never ran `pub get` | error (running generator, unreadable lock file, a package config of another project: warning) |
| patrol_cli | `patrol --version` exits 0 and prints 4.8.0 or later (it is killed after 60 seconds, on Windows with the processes it started when `taskkill /T` can do so within 10 seconds, and output still open then is not waited for); with patrol 5.x, a pointer to Patrol's compatibility table | error (a run that exits 0 but prints no version, or no answer in time: warning, since a first run can be slow) |
| `patrol:` in pubspec.yaml | The section exists; `android.package_name` and `ios.bundle_id` for the platforms checked (see above); `app_name`; `paths.output` is inside `test_directory` (default `patrol_test`), where `patrol test` looks for tests, and `test_file_suffix` (if set) ends every test `generate` would write (with no scenario yet, an unusual suffix is only info; a scenario folder that cannot be listed is a warning, not "no scenario"); with `emit_test_manifest: true`, the generated tests are not under `integration_test/`, where build-time discovery cannot run | error (`app_name`, ids that differ from `applicationId` / `PRODUCT_BUNDLE_IDENTIFIER`: warning) |
| Android | `testInstrumentationRunner` is `pl.leancode.patrol.PatrolJUnitRunner`: the one of the flavor `patrol:` selects (`android.flavor`, else `flavor`) when that flavor sets its own, else the one in `defaultConfig`, else one set outside `productFlavors` (a wrong runner in the selected flavor, or the Patrol runner set only in a flavor that is not selected, is a warning while the Patrol runner is set somewhere a `--flavor` option may still pick, and an error otherwise); `MainActivityTest` under `android/app/src/androidTest` hands the Dart tests to `PatrolJUnitRunner` (`listDartTests` and `runDartTest`); `clearPackageData`, `ANDROIDX_TEST_ORCHESTRATOR` and the `androidx.test:orchestrator` dependency | error (isolation settings: warning) |
| iOS | The Xcode project has a `RunnerUITests` target, `RunnerUITests.m` calls `PATROL_INTEGRATION_TEST_IOS_RUNNER(RunnerUITests)`, or `PATROL_INTEGRATION_TEST_IOS_RUNNER_STATIC_BASE(RunnerUITests)` followed by `#include "PatrolGeneratedTests.inc"` (an `#include` before the macro is a warning) when `patrol: emit_test_manifest: true` turns on build-time test discovery (the static runner without that setting is a warning, since a `--emit-test-manifest` flag on every run, which `doctor` cannot see, makes it right), and a Podfile (if any) has the `RunnerUITests` target | error (Podfile: warning) |
| Launch function | Discovery as in `validate` (none, more than one, wrong signature); with presets, the launch function calls `ctx.wrap(...)` | error (`ctx.wrap`: warning, since a call in another function is not seen) |
| Editor | `.vscode/settings.json`, read as JSON with comments and trailing commas, maps the scenario directory and (if it exists) the flow directory to `.scenario_patrol/schema.json` in `yaml.schemas`; the schema has been written | warning (a schema not written yet: info) |
| `.gitignore` | Every test file `generate` would write (the output directory when there is no scenario yet) and `ids_dart` are ignored or not as `commit` says, so that `*.dart` or a rule for one file counts; `.scenario_patrol/` is ignored. Uses `git check-ignore`, or reads the root `.gitignore` without git (also for the rest of the run once git fails or takes over 20 seconds) | warning (schema: info) |

The Android and iOS settings are the ones in [Patrol's setup guide](https://patrol.leancode.co/documentation) (source: [index.mdx](https://github.com/leancodepl/patrol/blob/master/docs/documentation/index.mdx)); the patrol_cli floor comes from the opt-in features in its [compatibility table](https://github.com/leancodepl/patrol/blob/master/docs/documentation/compatibility-table.mdx), where build-time test discovery needs patrol 4.10.0 and patrol_cli 4.8.0 (checked 2026-12-07). Gradle, Java, Kotlin and Objective-C files are read as text, both the Kotlin and the Groovy Gradle syntax, with `//` and `/* */` comments ignored (also at the end of a line, but not inside strings) and Gradle settings written inside a string literal not counted (except `clearPackageData`, which is itself quoted), and fixes are shown in the syntax of the Gradle file found; `doctor` does not run the launch function, so a template that still throws is only found when the tests run; flavors that change the application ID are reported as warnings, not errors.

### Checking identifiers (`ids --check`)

`ids` ([#58](https://github.com/masa-futa/scenario_patrol/issues/58)) lists the catalog by category with each identifier's description, and marks the ones no scenario or flow uses (normal for identifiers added ahead of their scenarios, so it is only a note). The text lists no scenario paths; `--format json` gives them for each identifier (`scenarios`). With `--check`, it also reads the app's Dart code and sorts every identifier into one of three groups, marked ✓, ✗ and ?:

| Group | When |
| --- | --- |
| used | A widget gets it as a key: the generated constant (`TestIds.loginSubmit`, also with an import prefix, anywhere in the code), or `Key('login_submit')` / `ValueKey('login_submit')` with a value the code spells out |
| unused | No key in the directories read is or could be it. Each one is a warning at its line in the catalog, saying which scenarios use it: unless a widget outside those directories (another package not given with `--dir`) has the key, their tests will not find the element. The result only covers the directories read |
| could not check | Not found, but a key whose value is built at run time might be it. Listed with those keys, not reported as a problem |

- **How**: like custom step discovery, the code is read with `package:analyzer`'s parser only, without resolving types, so it needs neither `pub get` nor the Flutter SDK, and works with every supported analyzer version. Files scenario_patrol wrote (the identifier constants, which name every identifier, and generated tests) are not searched for keys (they are told by their header), only read for the names they declare. By default `lib/` is read; `--dir` replaces it, and can be repeated (`--dir lib --dir packages/ui/lib`; a comma is part of the path) for an app whose widgets live in other packages. A directory that does not exist is an error, since finding nothing there would make every identifier look unused.
- **Values**: a key's value is followed through what the syntax shows: string literals, adjacent strings, `? :` and `??` (each side is a possible value), `+` when its left side is a string (written as one, or a constant known in full; otherwise the class may define `+` to give anything), and `const` / `final` variables and static fields with a string value. A `var` keeps its first value while nothing assigns it again: a local one anywhere in its block (also in a closure, with `+=`, `++`, a pattern or `for (id in ...)`), a private top-level or static one anywhere in its library, when every file of the library was read without syntax errors. Names are looked up as Dart does, from the use outwards: local variables; pattern variables, in the `case` or `if case` that declares them (and in a `switch` body that several cases share, only when they all declare it); catch variables; parameters; the members the class declares (fields, getters and methods; inherited ones never hide a top-level name); then the library's top-level variables, `Class.name` static fields and enum values (the file and its parts); then those of the app files it imports and of the files they export (`export 'ids.dart'`; a library's own declaration hides an exported one of the same name), without a prefix or with the one written (`package:<app>/` and relative imports), with `show` and `hide` applied to imports and exports. A conditional import or export (`import 'a.dart' if (dart.library.io) 'b.dart'`) may be any of its files, since each is the one used on some platform, and one that was not read may hold any value. A prefix hidden by a parameter or variable of the same name (`Key(data.id)` with `Model data`) is a field of that value (see below). A public `var` (other packages and tests may assign it), a getter or function (top-level or static ones also hide an imported name), `_` (a wildcard in newer Dart, a variable in older Dart), a private name of another library, and a name declared in no file read (another package, `dart:`) are any text. So is a part it cannot follow: `Key('item_$id')` might be `item_apple`, and a parameter or a value from data might be any identifier. One key's value is followed through at most 2000 expressions; past that it is any text.
- **Fields and wrapper widgets**: an instance field is any text: `this.id`, `item.id`, `widget.id` in a `State<MyButton>`, and the field of a wrapper widget that builds `Key(testId)` from what its callers pass (`MyButton(testId: 'login_submit')`). Following a field to its value means knowing every object of its class and the constructor call that made it, which needs resolved types (the analyzer's element model); the parser alone cannot rule out a call it does not see (another package, a directory not read, a form of call it does not recognize), so [#82](https://github.com/masa-futa/scenario_patrol/issues/82) leaves it for later. A field whose declared type is not a string (`final int count`) is still not a key.
- **Not strings**: keys are equal only with the same type, so a `ValueKey` with a type argument other than `String` (`ValueKey<int>(...)`, `ValueKey<Object>('x')`, `ValueKey<String?>('x')`) never matches. Without a type argument, `ValueKey` takes it from the declared type of the variable it initializes or of the function that returns it (not `async`): `final ValueKey<Object> k = ValueKey('x')` is a `ValueKey<Object>`, and a declared `ValueKey` without one a `ValueKey<dynamic>`; `Key('x')` is always a `ValueKey<String>`. Neither do `ValueKey(index)` with `itemBuilder`'s or `List.generate`'s index, literals that are not strings, objects (`ValueKey(Item(...))`, a class name with a capital letter), enum values of the app (`ValueKey(Screen.home)`), variables, pattern variables and catch variables of a declared type other than `String` / `Object` / `dynamic` (`case final int id:`, `on Exception catch (e)`, and the stack trace), a type alias of such a type (`typedef Count = int`; a type parameter's name may be any type, also when a class has the same name), and keys of other classes (`GlobalKey`, `ObjectKey`, `UniqueKey`), since `$(#name)` finds a `ValueKey<String>` only. A `ValueKey` whose value the syntax cannot tell, such as `ValueKey(item.id)`, is taken as possibly a string.
- **When unsure, "could not check"**: one rule covers what the syntax cannot settle: it is never taken as "not a string" or as a known value. A name is settled (a known value, a type that is not a string, an enum value) only if nothing that was not read can give it instead in the library's scope: not a part of the library that was not read (or a file of it with syntax errors), not the library's own declaration of the name in another form (a top-level getter `Screen` hides an imported enum `Screen`), not a conditional import or export that may take a file that was not read, or a file of one that may give the name through something not read (its files are not checked against each other, so what one gives does not settle another), and, when no file read gives the name, not an import or export of a library that was not read that shows it (no `show`, or a `show` that lists it). A name a file read gives stays settled with such an import (`import 'package:provider/provider.dart';` without `show` changes nothing for `Ids.submit` from the app's `ids.dart`). This rests on a rule of the language: in a program that compiles, a name a library uses cannot come from two different imported declarations, unless one of them is in a `dart:` library, which then loses to the other ([Dart language specification](https://dart.dev/resources/language/spec), section "Imports"). The files read are never `dart:` libraries, so a declaration found in one wins. The types listed as not strings are declared by Dart and Flutter, some in `dart:` libraries (`Locale` in `dart:ui`, which Flutter exports), so they are taken as such only when no library that was not read, other than Dart's and Flutter's own (`dart:`, `package:flutter/`), may give the name. Types are looked up from the library that writes them, as Dart does: a class, mixin, enum or type alias counts only where that library declares or imports it, so `typedef String = int;` in another file changes nothing elsewhere. A type the library does not see (a class of another package) may be `String`, and so may one written with the prefix of a library that was not read (`alias.Object` is not Dart's own `Object`; only `alias.X?` is surely another type than `String`); a value in a file with syntax errors that the parser had to make up is any text; `String`'s own constructors (`String.fromEnvironment`) and a type alias's give any text; a name declared inside the same top-level declaration in a way the lookup does not follow hides the library's constant of that name, so its value is any text; a pattern variable without a type, or of type `String` (`case final String id:`), and the exception of a `catch` without `on` (anything can be thrown) are any text; `+` after a value of which one branch may not be a string is any text; `Key.new(...)` is `Key(...)`, and a dot shorthand (read from the tokens, since older analyzer versions cannot parse it) given as `key:`, or any `.new(...)` with one argument wherever it is (`final Key k = .new('x')`, `key: f ? .new('x') : null`; the type it makes is not known), is that string, or any text when its argument is not a string written in full; a directory that is gone or cannot be listed while the check runs is a warning that leaves the identifiers not found elsewhere unchecked. Some cases still give a "used" the types would rule out (for example a `.new('x')` shorthand that makes something other than a key); they only hide a warning. [#82](https://github.com/masa-futa/scenario_patrol/issues/82) followed more of the cases the first version left unchecked; what is still any text (fields, and the arguments callers give a wrapper widget) would need type resolution, which the parser alone does not give.
- **No false "unused"**: anything the check cannot see counts against "unused": a key built at run time moves every identifier it might be to "could not check", and so does a file or folder that cannot be read (a warning). A wrapper widget that builds `Key(testId)` from a field or parameter (see above) makes every identifier not found elsewhere "could not check"; giving such widgets `key: TestIds.x` from the caller lets the check see them.
- **Exit code**: 0, also with unused identifiers, which are warnings; `--fatal-unused` makes them fail (exit 1) for CI. Identifiers that could not be checked never fail. Errors in the catalog or the configuration are reported (only those: scenario problems are `validate`'s; if the scenario folders cannot be listed, that is a warning, and which scenarios use each identifier is left out: `scenarios` is `null`); `ids` alone still lists what it could read and exits 0, like `steps`, while `--check` exits 1, as does a missing `--dir`. `--fatal-unused` and `--dir` without `--check` are usage errors (exit 64).

```bash
dart run scenario_patrol ids --check --fatal-unused
```

### build_runner integration (v0.4)

The Builder lives in `scenario_patrol_generator` (`package:scenario_patrol_generator/builder.dart`, builder `scenario_patrol_generator:scenario_patrol`), with `build` as a dependency over a wide range (`>=2.4.2 <6.0.0`) so that projects on older build_runner versions still resolve. A separate package was not worth it: `build` is small, and apps already get the generator through `scenario_patrol`. It is not applied automatically (`auto_apply: none`): a project enables it in `build.yaml`, which it has to edit anyway to add the sources, and projects that already use build_runner for something else see no change. build_runner reads builder definitions from every package in the graph, so enabling it works although apps depend on the generator only through `scenario_patrol`.

build_runner wants each output known from one input before the build. One scenario gives one test, which fits; the identifier constants and the schema come from the whole project, which does not. What the Builder declares:

| Input | Output | Notes |
| --- | --- | --- |
| `^<scenarios>/{{}}.yaml` and `.yml` | `<output>/{{}}_test.dart` | One step per scenario file |
| `$package$` (the package as a whole) | `ids_dart` | |
| — | `.scenario_patrol/schema.json` | Not built: it is for editors; `generate` or `schema` writes it |

- **Same output as the CLI**: every step runs the same pipeline (`runPipeline`) on the project's files, so the files are byte for byte what `generate` writes. The pipeline reads the project through `dart:io` like the CLI (custom steps through `package:analyzer`, patrol's API from the pub cache), not through build_runner's asset reader, so the Builder is not hermetic.
- **Rebuilding**: a test depends on the whole project (the catalog, flows, custom steps, the app's `lib/` for the `type` selector, and the other scenarios, whose errors stop the run), so each step also reads, through build_runner, every file the pipeline reads that is in the target's `sources`, except the Builder's own outputs (only those: with `output: .` the output directory holds inputs too). build_runner then runs the steps again when one of them changes. A file outside `sources` is still read, but a change to it does not start a build, so the README lists the folders to add. The pipeline runs once per set of contents (keyed by the digests of those files) and its result is shared by the steps.
- **Paths**: build_runner fixes the outputs when it starts, so the Builder reads `scenario_patrol.yaml` then; `build_runner watch` needs a restart after the paths change (the build.yaml in the generator declares the default paths for build_runner's planning).
- **Errors**: build_runner deletes an output a step did not write this time. Losing every test (and `lib/test_ids.g.dart`, which the app needs) to one typo would be worse than with the CLI, so the Builder asks the pipeline for a partial result (`runPipeline(partial: true)`): when every error is in a scenario (found while resolving scenarios, not while loading the configuration, catalog, flows or custom steps, even if one of those files sits among the scenarios), the scenarios without errors and the identifier constants are still written, and only the scenarios with errors lose their test. Errors anywhere else (the configuration, the catalog, flows, custom steps) can affect every file, so they still give no output. Every problem is logged once, errors as severe, which fails the build, by the first step that runs on a given set of contents, whichever it is: `generate_for` may leave out any step, `$package$` included, and errors must still be reported. A step that runs again on the same contents (build_runner retrying a failed one) logs them again. The CLI keeps its all-or-nothing rule.
- **Stale tests and hand-written files**: build_runner deletes the outputs of a deleted scenario itself, and refuses to replace a file it did not write unless run with `--delete-conflicting-outputs`, so the CLI's own safeguards are not needed there.

## Usability for non-engineers

With completion and validation, non-engineers can write scenarios, but YAML syntax and similar-looking steps still trip people up. We reduce that as follows.

- Examples and templates write steps with two or more arguments in block style (newlines and indentation). Inline `{ }` maps invite comma and quoting mistakes
- Docs for non-engineers cover only launch, tap, type, scroll, visibility checks, permission answers and custom steps. `pumpAndSettle`, `pump`, `waitUntilExists` and similar are for engineers and are ranked last in completion
- `see` waits and then asserts, so its difference from `waitUntilVisible` (wait only) is hard to grasp. Non-engineers are only taught `see`
- Non-engineers are not expected to run tests locally. Opening a PR runs the tests in CI, which posts screenshots and videos per scenario back to the PR; this is the standard workflow

```yaml
- enterText:
    target: login_email
    text: "${env.EMAIL}"
```

## Validation and errors

Because non-engineers write the scenarios, mistakes are caught at two points: while writing and before generating. Users should never learn about a mistake from a compile error in generated code.

### While writing: completion with JSON Schema

- `generate` (after a successful run) and the `schema` command write a JSON Schema (draft-07) to `.scenario_patrol/schema.json`. It includes built-in steps, the identifier catalog, custom steps with their arguments, and the `$.platform` methods and selector fields of the resolved patrol package. It is derived from those files and the local patrol version, so `init` adds `.scenario_patrol/` to `.gitignore`. `schema` does not read scenarios, and still writes the schema when the catalog or custom steps have errors, because completion helps fix them
- With the YAML extension for VS Code (by Red Hat), the `# yaml-language-server: $schema=...` line at the top of a file enables completion and inline errors
- Descriptions of built-in steps (in the language of `messages.locale`), identifiers (with their category), custom steps and native methods (from Dart doc comments) go into the schema's `description`, so completion shows them. Steps for engineers say so in their description
- An identifier is a `const` in the schema, so a typo is flagged while typing. A snake_case string that is not in the catalog is rejected, and any other string is accepted as visible text, matching ADR 0003
- The schema is a writing aid, not the validator: `validate` still checks everything, including what a schema cannot express (undefined variables, platform rules, ...). Tests check that every fixture scenario passes the schema and that common mistakes fail it
- `init` associates the schema with the scenario directory in `.vscode/settings.json` and recommends the YAML extension in `.vscode/extensions.json`, so files do not need the first line. Existing files are left alone (they may hold comments), and `init` prints the settings to add instead
- The `steps` command lists built-in steps, custom steps with their arguments, and `platform:` methods with descriptions

### Before generating: validation

| Check | Examples |
| --- | --- |
| YAML syntax | Wrong indentation, unclosed quotes, full-width spaces or colons (`：`) where structure is expected, unquoted `${...}` inside `{ }`. Quoted and block strings are left alone, using the YAML parser's own view of the file (a line-based reading is used only when the file does not parse) |
| Structure | Missing required keys, unknown keys, wrong types |
| Step names | Unknown steps (with close matches suggested) |
| Identifiers | Identifiers (snake_case strings) not in the catalog, with close matches suggested |
| Custom steps | Unknown names, missing required arguments, wrong argument types |
| Variables | Undefined `${...}`, columns missing from `examples` |
| Sub-flows | Unknown flows and arguments (with close matches suggested), missing arguments, circular includes, and a warning when a parameter hides a file variable. A flow's steps are checked against the platforms of the scenarios that include it |
| Platforms | Android-only steps in a `platforms: [ios]` scenario. `background` and `teardown` are checked against every platform a scenario runs on, after scenario-level overrides |
| Test names | A warning when a scenario that can run on Android has a test name too long for the Android test orchestrator: it writes each test's output to a file named `<package>.MainActivityTest#runDartTest[<group> <feature> <name>].txt`, at most 255 bytes, and crashes otherwise, skipping the rest of the run. The group is the test file's path relative to Patrol's `test_directory`, as patrol_cli names it; the package and `test_directory` come from `patrol:` in pubspec.yaml ([#32](https://github.com/masa-futa/scenario_patrol/issues/32)) |
| Versions | Steps not available in the resolved patrol version (for example macOS before 4.11). `screenshot` on iOS before patrol 5.0 (and on web before 4.12) is a warning rather than an error, because Patrol skips it there without failing |

### Error message format

```
e2e/scenarios/login.yaml:18:14 error
  Identifier "login_sumbit" is not in test_ids.yaml.
  Did you mean: login_submit

  17 |       - enterText: { target: login_password, text: "${env.PASSWORD}" }
  18 |       - tap: login_sumbit
     |              ^^^^^^^^^^^^
```

- Always give the file, line and column, what is wrong, and how to fix it
- Suggest similar names by edit distance
- Do not stop at the first error; report every error in the file at once
- Messages exist in English and Japanese, selected by `messages.locale` (`en` by default; `ja` until 1.0). Problems in `scenario_patrol.yaml` itself are reported in that language too, when the file can be read far enough to find it. `init` writes English templates and `messages.locale: en`, and `init --locale ja` Japanese ones and `messages.locale: ja`
- `--format json` produces machine-readable output for CI, such as PR comments (see [JSON output](#json-output))

### JSON output

`validate`, `generate` (with or without `--check`), `schema`, `steps`, `ids` and `doctor` take `--format json` (the default is `text`). The command then prints one JSON document to stdout and nothing else there, so it can be piped to `jq` or saved. Exit codes are the same as with text: 0 when there is no error (warnings do not change it), 1 on errors or a failed check. `schema`, `steps` and `ids` without `--check` are the exception: they help fix the catalog and custom steps, so errors there are reported but the command still writes the schema or lists the steps or identifiers and exits 0, with `ok: true` and `summary.errors` above 0 (`ids --check` exits 1 on errors, and with `--fatal-unused` on unused identifiers). They exit 1 only when the config file cannot be used, or when `schema` cannot write the schema. To fail CI on any error, check `summary.errors` rather than the exit code, or run `validate`. A usage error (an unknown option, exit 64) prints the usage to stderr and no document. Notes that are not diagnostics, such as "patrol was not found" from `schema`, still go to stderr. `init` (interactive setup) and `test` (whose output is that of `patrol test`) have no JSON output; in CI, run `validate --format json` before `test`.

```json
{
  "version": 1,
  "command": "validate",
  "ok": false,
  "summary": { "errors": 1, "warnings": 0, "files": 3 },
  "diagnostics": [
    {
      "severity": "error",
      "message": "Identifier \"login_sumbit\" is not in test_ids.yaml.",
      "hint": null,
      "suggestions": ["login_submit"],
      "file": "e2e/scenarios/login.yaml",
      "line": 18,
      "column": 14,
      "endLine": 18,
      "endColumn": 26,
      "source": "      - tap: login_sumbit"
    }
  ],
  "result": null
}
```

| Key | Value |
| --- | --- |
| `version` | Version of this format, now `1`. It is raised only for a change that could break a reader (a key removed or renamed, or a value of another type); keys may be added without raising it |
| `command` | `validate`, `generate`, `schema`, `steps`, `ids` or `doctor` |
| `ok` | `true` when the exit code is 0 (for `schema` and `steps`, also when there are errors; see above) |
| `summary` | Number of `errors` and `warnings`, and of scenario `files` read, not counting one that could not be read (`null` for `schema` and `steps`, which read none, and for `ids`, which reports no scenario problems) |
| `diagnostics` | Every problem, in the order text output prints them: sorted by file and position within each stage of the run. Each has every key, `null` when it does not apply |
| `result` | What the command did, below; `null` when it stopped on errors before doing it |

A diagnostic's `severity` is `error` or `warning`. `message`, `hint` and `suggestions` (close matches, the "Did you mean" of text output) are in the language of `messages.locale`, like text output; a message or hint may span lines. `file` is relative to the project root with `/` separators. `line` and `column` count from 1; `endLine` and `endColumn` are the position just after the last character. `source` is the text of the line where the problem starts. A problem with no position in a file, such as a missing file, has `file` and `null` for the position and `source`.

| Command | `result` |
| --- | --- |
| `validate` | Always `null`: the summary says it all |
| `generate` | `written` (created or changed), `unchanged` (already up to date) and `deleted` (stale tests) files |
| `generate --check` | `outdated`, `missing`, `stale` (a generated test with no YAML) and `unreadable` files; all empty when the check passes |
| `schema` | `written` and `unchanged`, like `generate`, with `.scenario_patrol/schema.json` in one of them; `deleted` is always empty |
| `steps` | `builtIn`, `custom` (with `parameters`: `name`, `type`, `required`), `presets` and `flows` (with `parameters`: names), each item with `name` and `description`, and `platform`: `patrolVersion` and `methods` (`platforms` is `null` for a method of Patrol's shared mobile API, else the platforms that declare it: `["android"]`, `["ios"]`, or `["android", "ios"]` when each declares its own), or `null` when patrol was not found |
| `ids` | `catalog` (its path), `dirs` (the directories `--check` was asked to read, also when it could not read them; `null` without `--check`) and `identifiers` in catalog order, each with `name`, `category`, `description`, `constant` (the `TestIds` constant's name), `line` in the catalog, `scenarios` (the scenario and flow files whose steps use it; `null` when the scenario folders could not be listed), `app` (`used`, `unused` or `unknown`) and `keys` (`file`, `line` and `source` of the uses for `used`, of the keys that might be it or of the files and folders that could not be read for `unknown`; empty for `unused`). `app` and `keys` are `null` without `--check`, and when `--check` read nothing because a directory given does not exist (an error) |
| `doctor` | `sections`, each with `title` and `checks`: every check in the order text output prints them, passing ones included, with `level` (`ok`, `info`, `warning` or `error`), `message`, `hint`, `file` and `line` (the line only for the launch function; `null` when it does not apply). Errors and warnings are also in `diagnostics`, without a column or `source`; `summary.files` is `null` |

File lists are sorted. The same inputs give the same document.

In GitHub Actions, the diagnostics can be shown as annotations on the pull request with `jq`. GitHub needs `%`, carriage returns and newlines escaped in the text, and also `:` and `,` in the file name. If the Flutter app is not at the root of the repository, prefix `file=` with its directory.

```yaml
- name: Validate scenarios
  run: |
    status=0
    dart run scenario_patrol validate --format json > scenario_patrol.json || status=$?
    jq -r '.diagnostics[]
      | (.message
          + (if (.suggestions | length) > 0 then "\nDid you mean: " + (.suggestions | join(", ")) else "" end)
          + (if .hint then "\n" + .hint else "" end)) as $text
      | "::\(.severity) file=\(.file // "" | gsub("%"; "%25") | gsub("\r"; "%0D") | gsub("\n"; "%0A") | gsub(":"; "%3A") | gsub(","; "%2C"))\(if .line then ",line=\(.line),col=\(.column)" else "" end)::\($text | gsub("%"; "%25") | gsub("\r"; "%0D") | gsub("\n"; "%0A"))"' scenario_patrol.json
    exit $status
```

## Generated code

Generated code puts one thing first: an engineer can read it and follow a failing test.

### Rules

- One Dart file per YAML file (`login.yaml` → `login_test.dart`). Two files that would share an output (`login.yaml` and `login.yml`) are a validation error
- A header with the source path, the generator version, a hash of the source YAML and a "do not edit" notice
- `feature` becomes a `group`; each scenario becomes a `patrolTest`
- Before each step, a comment with the source YAML line number and content, so a failure leads back to the YAML
- Long sequences (permission dialog checks, `notSee`, ...) call runtime helpers shipped with the package, keeping generated code short
- Format with `package:dart_style` before writing
- No lint warnings under the project's `analysis_options.yaml` (an `ignore_for_file` header where needed)
- The same YAML always produces the same code (no ordering or timestamp differences), so `generate --check` works for projects that commit generated files

### Example output

From `e2e/scenarios/login.yaml` in "YAML schema", the generator produces:

```dart
// GENERATED by scenario_patrol 0.1.0 from e2e/scenarios/login.yaml
// source-hash: 3f9a1c... — DO NOT EDIT. Edit the YAML and run `scenario_patrol generate`.
// ignore_for_file: type=lint

import 'package:patrol/patrol.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scenario_patrol/runtime.dart';
import '../launch.dart' as launch;

const _env_EMAIL = String.fromEnvironment('EMAIL');
const _env_PASSWORD = String.fromEnvironment('PASSWORD');

void main() {
  // platforms: [android, ios]
  final notOnPlatform = !isOnPlatform({ScenarioPlatform.android, ScenarioPlatform.ios});

  group('Login', () {
    setUp(ignoreSemanticsEnabledChanges);

    Future<void> background(PatrolIntegrationTester $) async {
      // login.yaml:10  launch
      await launch.launchApp($, LaunchContext(locale: 'ja'));
    }

    patrolTest('logs in with valid credentials', tags: ['smoke', 'auth', 'critical'], skip: notOnPlatform, ($) async {
      requireEnv({'EMAIL': _env_EMAIL, 'PASSWORD': _env_PASSWORD});
      await background($);
      // login.yaml:16  enterText: { target: login_email, text: "${env.EMAIL}" }
      await $(#login_email).enterText(_env_EMAIL);
      // login.yaml:17  enterText: { target: login_password, text: "${env.PASSWORD}" }
      await $(#login_password).enterText(_env_PASSWORD);
      // login.yaml:18  tap: login_submit
      await $(#login_submit).tap();
      // login.yaml:19  see: "${greeting}"
      await expectVisible($(shownText('Welcome')));
    });

    patrolTest('shows an error for a wrong password', tags: ['smoke', 'auth'], skip: notOnPlatform, ($) async {
      await background($);
      // login.yaml:23  enterText: { target: login_email, text: user@example.com }
      await $(#login_email).enterText('user@example.com');
      // login.yaml:24  enterText: { target: login_password, text: wrong }
      await $(#login_password).enterText('wrong');
      // login.yaml:25  tap: login_submit
      await $(#login_submit).tap();
      // login.yaml:26  see: Incorrect password
      await expectVisible($(shownText('Incorrect password')));
    });
  });
}
```

### Runtime helpers

```dart
// package:scenario_patrol/runtime.dart (excerpt)
Future<void> expectVisible(PatrolFinder finder, {Duration? timeout}) async {
  await finder.waitUntilVisible(timeout: timeout);
  expect(finder.visible, isTrue);
}

Future<void> handlePermission(PatrolIntegrationTester $, PermissionAnswer answer) async {
  if (!await $.platform.mobile.isPermissionDialogVisible()) return;
  switch (answer) {
    case PermissionAnswer.allow:
      await $.platform.mobile.grantPermissionWhenInUse();
    case PermissionAnswer.allowOnce:
      await $.platform.mobile.grantPermissionOnlyThisTime();
    case PermissionAnswer.deny:
      await $.platform.mobile.denyPermission();
  }
}

/// Fails at the start of a scenario, naming any --dart-define values that were not passed.
void requireEnv(Map<String, String> values) {
  final missing = [for (final e in values.entries) if (e.value.isEmpty) e.key];
  if (missing.isNotEmpty) {
    fail('Pass these values with --dart-define: ${missing.join(', ')}');
  }
}

enum ScenarioPlatform { android, ios, web, macos }

/// The platform the test run targets, from Patrol's patrolTargetPlatform
/// (added in patrol 4.10.0), matched by name (iOS → ios).
ScenarioPlatform currentScenarioPlatform() {
  final name = patrolTargetPlatform.name.toLowerCase();
  for (final platform in ScenarioPlatform.values) {
    if (platform.name == name) return platform;
  }
  throw UnsupportedError('scenario_patrol does not support $name');
}

bool isOnPlatform(Set<ScenarioPlatform> platforms) =>
    platforms.contains(currentScenarioPlatform());
```

`patrolTest` accepts `tags` (a list of strings) and `skip` (a bool), so tags are passed through and, when `platforms` is set, each scenario gets `skip: !isOnPlatform({...})` (the example shares one value because every scenario in the file has the same platforms). The platform comes from Patrol's `patrolTargetPlatform`, not `defaultTargetPlatform`: build-time test discovery registers the tests once on the host to build the manifest, where `defaultTargetPlatform` is always android, and a `skip` that differs between the host and the device keeps the test from ever running. Scenarios without `platforms` get no `skip`. Each group runs `setUp(ignoreSemanticsEnabledChanges)`: on Android the OS turns on accessibility when Patrol's native side connects, and Flutter then creates a `SemanticsHandle` that fails the end-of-test check. Patrol ignores that notification only once the test body starts ([leancodepl/patrol#1474](https://github.com/leancodepl/patrol/issues/1474)), so a notification just before the body still failed the first test; `setUp` runs before `testWidgets` counts the handles and closes that window. `teardown` becomes a `finally` block in each test, so it runs even when a step fails. `patrolTearDown` is not used because its callback receives no `PatrolIntegrationTester`, which teardown steps need.

## Packages, quality and publishing

The runtime part (depends on Flutter and Patrol) and the generator (pure Dart) are separate packages, like `freezed` and `freezed_annotation`. This keeps Flutter out of the generator so the CLI runs quickly with `dart run`. Apps add only `scenario_patrol`: it depends on the generator and forwards `dart run scenario_patrol <command>` to it.

### Packages

| Package | Contents | Main dependencies | Added to |
| --- | --- | --- | --- |
| `scenario_patrol` | `@ScenarioStep` / `@ScenarioPreset` / `@ScenarioLaunch` annotations and `LaunchContext` / `PresetContext` (`scenario_patrol.dart`, also `annotations.dart` for the annotations alone), runtime helpers for generated code (`runtime.dart`), and the `scenario_patrol` executable that forwards to the generator | `patrol`, `flutter_test`, `scenario_patrol_generator` | `dev_dependencies` |
| `scenario_patrol_generator` | Parsing, validation, code generation, JSON Schema, CLI, Builder | `yaml`, `analyzer`, `dart_style`, `args`, `build`, `watcher` | Pulled in by `scenario_patrol` |

### Repository layout

```
scenario_patrol/                       # a Dart pub workspace
├── packages/
│   ├── scenario_patrol/
│   │   ├── bin/scenario_patrol.dart   # `dart run scenario_patrol`, forwards to the generator
│   │   └── lib/ (scenario_patrol.dart, annotations.dart, runtime.dart)
│   └── scenario_patrol_generator/
│       ├── bin/scenario_patrol.dart   # CLI entry point
│       ├── test/fixtures/             # snapshot projects: YAML and the expected Dart side by side
│       ├── test/errors/               # projects with mistakes and their expected error output
│       └── lib/src/
│           ├── cli/                   # commands (init, generate and --watch, validate)
│           ├── generator.dart         # the pipeline: parse, resolve, validate, emit
│           ├── scenario_resolver.dart # scenario files → the scenario model, for the generator
│           ├── config/                # config file loading
│           ├── parser/                # YAML → syntax tree with source spans, typed values
│           ├── model/                 # scenario, step and selector models, and what they need to emit code
│           ├── resolver/              # identifiers, custom steps, sub-flows, Patrol's API
│           ├── validator/             # validation and error formatting (en / ja)
│           ├── steps/                 # code output per built-in step (one file each)
│           ├── emitter/               # assembling and formatting Dart files
│           ├── schema/                # JSON Schema output
│           └── builder/               # the build_runner Builder (lib/builder.dart exports it)
├── example/                           # sample app and YAML scenarios
└── docs/                              # design docs and ADRs
```

### Import direction

In `packages/scenario_patrol_generator`, each directory and top-level file of `lib/src` belongs to one layer, and the public libraries in `lib` form the last one. A file may import, export or include only files in its own directory and in layers with a smaller number, never from a neighbour in the same row. This keeps the directories free of import cycles, so the parser can be changed without reading the CLI.

| Layer | Directories and files | Role |
| --- | --- | --- |
| 1 | `generated_files.dart`, `model/`, `project_paths.dart`, `validator/`, `version.dart` | Models, error reporting and shared constants and helpers |
| 2 | `parser/` | Reading YAML |
| 3 | `config/` | The config file |
| 4 | `resolver/` | What steps look up: project Dart code, flows, identifiers, Patrol's API |
| 5 | `steps/` | The built-in steps |
| 6 | `emitter/`, `schema/` | Output: test files and the JSON Schema |
| 7 | `scenario_resolver.dart` | One scenario file, resolved and validated |
| 8 | `generator.dart` | The pipeline |
| 9 | `builder/`, `cli/` | Entry points |
| 10 | `lib/*.dart` | Public libraries |

`test/import_direction_test.dart` checks this, and that the table matches the layers in the test; it runs with the generator tests in CI. When it fails, first look for a layer with a smaller number where the shared code belongs. To add a directory or change the order, edit the table and the test together.

### Supported Patrol versions

We support patrol >=4.10.0 <6.0.0 with patrol_cli >=4.8.0 ([ADR 0006](adr/0006-supported-patrol-versions.md)). 4.10.0 added failure screenshots on Android and the current build-time test discovery format, so using it as the floor gives one consistent baseline. In the week of 2026-11-29, versions 4.10–4.12 accounted for about 56% of patrol downloads.

| Item | Policy |
| --- | --- |
| Lower bound | patrol 4.10.0 + patrol_cli 4.8.0 (Flutter 3.32 / Dart 3.8 or later) |
| Upper bound | Below patrol 6.0.0. 5.0 support is announced after its stable release passes compatibility tests |
| Version detection | Not configured; read the resolved version from `pubspec.lock`. The list of available steps comes from that version's source |
| Unavailable steps | Validation errors (macOS before 4.11, iOS screenshots before 5.0, ...) |
| Compatibility tests | Device tests on the lowest 4.10.x, the latest 4.x and 5.x |
| Generator | Pure Dart, Dart 3.8 or later; no dependency on Flutter or patrol |

5.0 removes the `$.native` APIs deprecated in 4.0. Generated code only uses `$.platform`, so the same code is expected to work on 4.x and 5.x. 5.0 requires Flutter 3.44 / Dart 3.12, so 5.x compatibility tests run on a separate SDK. Sources: [patrol changelog](https://pub.dev/packages/patrol/changelog), [compatibility table](https://github.com/leancodepl/patrol/blob/master/docs/documentation/compatibility-table.mdx) (checked 2026-12-02).

The compatibility tests are the `.github/workflows/patrol-compat.yaml` workflow. For each version, `.github/scripts/pin_patrol.sh` takes `example/` out of the pub workspace, so it resolves like a user's app (the workspace's dev dependencies such as `test` and `build_test` need a newer Dart than 3.8, and patrol 5 needs patrol_finders 4), pins patrol and this checkout's generator in `example/pubspec_overrides.yaml`, and checks that `pubspec.lock` resolved that version. The job then installs the patrol_cli released with it, runs `generate` (not `--check`, since the available steps follow the resolved version) and `flutter analyze`, then runs the example's tests on an Android emulator. It runs weekly (Mondays 03:00 UTC), by hand, and on pull requests that change the runtime, the generator (`lib/` and `bin/`), the example, the dependencies or the workflow. iOS runs only weekly and by hand, because macOS runners are scarce. The entry on the lowest Flutter (3.32) stops after `flutter analyze`: the example's Android project uses Gradle 9.5 and AGP 9.3, and Flutter 3.32's Gradle plugin does not compile on Gradle 9 (`Unresolved reference 'fileMode'`), so a device run there would test the example's build setup rather than scenario_patrol. Each job writes its row to the run summary; the table below is updated from those results. The first iOS results (2026-12-08) come from local runs on an iOS 26.4 simulator with Xcode 27.1; 4.12.0 is also what the `e2e-ios` job in `ci.yaml` resolves.

| patrol | patrol_cli | Flutter | Android | iOS | Checked |
| --- | --- | --- | --- | --- | --- |
| 5.0.0-dev.2 (prerelease) | 5.0.0-dev.2 | 3.50 | ✅ 8/8 | ✅ 8/8 | 2026-12-08, 0.4.0-dev.1 |
| 4.12.0 (latest 4.x) | 4.10.0 | 3.50 | ✅ 8/8 | ✅ 8/8 | 2026-12-08, 0.4.0-dev.1 |
| 4.10.0 (lowest) | 4.8.0 | 3.50 | ✅ 8/8 | ✅ 8/8 | 2026-12-08, 0.4.0-dev.1 |
| 4.10.0 (lowest) | 4.8.0 | 3.32 | ✅ resolves, generates, analyzes | – | 2026-12-08, 0.4.0-dev.1 |

### Quality

- **Unit tests**: parser, variable expansion, selector resolution, code output per step
- **Snapshot tests**: pairs of `fixtures/*.yaml` and expected Dart files, compared with generated output; every step is covered
- **Import direction test**: the layers in [Import direction](#import-direction)
- **Error message tests**: pairs of invalid YAML and expected error output (en and ja)
- **Device tests**: run tests generated for `example/` with `patrol test` on an Android emulator and an iOS simulator in GitHub Actions (the `e2e-android` and `e2e-ios` jobs), on every pull request and push to `main`
- **Compatibility tests**: device tests per supported Patrol version; the results feed the compatibility table

### Publishing to pub.dev

- Publish from a verified publisher
- README and API docs in English; Japanese guides on a docs site or in articles
- Start at 0.x and release 1.0 once the YAML spec is stable. Breaking YAML changes in 0.x always come with a CHANGELOG entry and migration steps, collected in [Upgrading](migration.md)
- A Patrol / patrol_cli compatibility table in the README, in the same format as Patrol's own
- Aim for full pub.dev points (documentation, example, static analysis)
- Topics: `testing`, `patrol`, `e2e`, `integration-test`, `code-generation`

### What 1.0 freezes

From 1.0, the packages follow semantic versioning: a change that can make a valid project fail, or change what it does, needs a new major version ([#54](https://github.com/masa-futa/scenario_patrol/issues/54)). What that covers:

| | Covered | Not covered |
| --- | --- | --- |
| YAML | The keys and their meaning in scenario files, flow files, the identifier catalog and `scenario_patrol.yaml`; built-in step names and arguments; selectors and the short form; `${name}`, `${env.NAME}` and `${example.column}` | `platform:` methods and their arguments, and the Patrol parameter names that steps accept (`settlePolicy`, `visibleTimeout`, ...): they follow the resolved patrol version, so a patrol release can change them |
| CLI | Commands, options and exit codes; `--format json` with `"version": 1`, whose rules are in "JSON output" | The wording of text output, messages and hints, and new warnings, which never change the exit code |
| Dart | `package:scenario_patrol/scenario_patrol.dart` and `annotations.dart`: the annotations, `LaunchContext` and `PresetContext` | `package:scenario_patrol/runtime.dart` and the generated code: `scenario_patrol` pins the generator to its own version, so the helpers and the code that calls them always change together, and a minor version may change them |

Additions are minor versions: a new step, key, option, enum value or JSON key. Unknown keys and steps are errors, so an addition never changes the meaning of a file that was valid before. Some forms are left free so they can be added later without breaking anything, because they are errors today: an escape for a literal `${` (such as `${$}`), a default value for an env value (`${env.NAME:-value}`), a per-scenario `app.locale`, and `windows` in `platforms`. Public enums such as `ScenarioPlatform` may gain values, so code should not switch over them exhaustively.

Before freezing, 1.0 makes five breaking changes, each with its migration in [Upgrading](migration.md):

- **`notSee` waits** until the element is gone, like `see` waits until it appears. A check that passed still passes at once; one that failed because the element was still there now passes if it goes within `timeout`, and fails after `timeout` if it stays. Writers no longer need to know that an element that goes away after loading or saving needs another step
- **`waitGone` is `waitUntilGone`**, after Patrol's `waitUntilVisible` and `waitUntilExists` and the runtime helper that was already called `waitUntilGone`. Validation answers `waitGone` with the new name in scenarios and the flows they include (a flow that no scenario includes is not checked, as before)
- **Messages are in English by default** (`messages.locale`, `init --locale`). The README, `--help` and the documentation site are in English, and `init` writes `messages.locale` either way, so only projects without the key change; `messages.locale: ja` keeps Japanese
- **`ctx.locale` is a `Locale`**, read from the language tag in `app.locale`, instead of the text every launch function had to parse
- **The Dart API is split** into `scenario_patrol.dart` for code people write and `runtime.dart` for generated code, and the runtime no longer exports helpers that generated code does not call (`sendBack`, `textOf`, `enabledStateOf`, `currentScenarioPlatform`, `hasPermissionDialogs`)

Kept as they are, after looking at them for 1.0: `key` as an alias of `id`; `paths.ids_dart` in snake_case, like the rest of the config file's own keys; `timeout` on checks and Patrol's `visibleTimeout` on actions; `ok` in JSON documents meaning "exit code 0"; `--check` on both `generate` and `ids`; the short form of native selectors being visible text (ADR 0003); `seeCount` and `ifVisible` not waiting; `include: { flow }` beside `step: { name }`; and `app:` taking `launch` and `locale` in the config file and `args` in scenario files.

## E2E requirements

We expose what Patrol already provides through YAML and the config file, and build no new mechanisms. Presets assume tests start from a clean state, so resetting state in CI is required.

| Requirement | Patrol (4.12.0) | This package |
| --- | --- | --- |
| Isolation | Test bundling runs each test in a fresh app process, but app data survives. Android: `clearPackageData`; iOS simulator: `--full-isolation` (experimental) | `init` explains the Android `clearPackageData` setting; `doctor` warns when it is missing |
| Test data and backends | No official mock server. Switch with `--dart-define` / `--dart-define-from-file` | Inject fakes through presets (`given`). Env values used by a scenario are collected automatically; an empty one fails the scenario before its first step with a clear message |
| Locale | No dedicated API | Text selectors depend on the app's language, so `app.locale` fixes it. Projects that test several locales are nudged by validation to target key buttons by identifier |
| Waiting and flakiness | `settlePolicy` and timeouts. patrol_cli has no retries | No fixed-time sleeps. Retries are not part of YAML; leave them to device farms or Marathon |
| Failure artifacts | `screenshot_on_failure` (patrol 4.10 / cli 4.8+), `--record-video`, JUnit / xcresult | Generated comments and runtime logs point to the YAML line of a failure. Document how to map JUnit results to YAML lines in PR comments |
| CI and sharding | `--tags`, build-time test discovery (`emit_test_manifest`) and `test-without-building` for sharding | Use tags as they are. Patrol's docs say Firebase Test Lab shuts down on 2027-09-30, so do not depend on a specific device farm |
| Deep links | `$.platform.mobile.openUrl` | The `openUrl` alias (step catalog) |
| Flavors and environments | `--flavor`, `--dart-define` | The `test` command forwards arguments to `patrol test` |

The empty-env check exists because `String.fromEnvironment` returns an empty string when a value is not passed; the test would then type nothing and fail somewhere confusing. Sources: [Patrol docs](https://patrol.leancode.co/), [patrol changelog](https://pub.dev/packages/patrol/changelog) (checked 2026-12-02).

## Roadmap

We will settle the YAML spec by using it in real apps through v0.2, and publish to pub.dev at v0.3. There are no dates; each stage ends when its exit criteria are met.

| Stage | Main contents | Exit criteria |
| --- | --- | --- |
| v0.1 (MVP) | Basic steps (`launch`, `tap`, `enterText`, `scrollTo`, `see`, `notSee`, `waitUntilVisible`, `pumpAndSettle`, `permission` allow / deny, `step`), identifier catalog and Dart constants, launch function (`@ScenarioLaunch`) and the `init` template, custom step discovery with analyzer (unknown names, missing required arguments, wrong argument types), `generate` / `validate`, Japanese errors, snapshot tests | Login and one main flow of a real app run in CI |
| v0.2 | Native steps imported through `platform:` and aliases for common ones, screenshots, more Flutter actions (long press, swipe, ...), JSON Schema and VS Code integration (including custom step completion), English errors | A non-engineer completes a scenario relying on completion |
| v0.3 | Sub-flows (`include`), `examples`, control flow, presets (`given`), the `type` selector | Every step in the catalog has snapshot tests (the packages were first published during v0.2) |
| v0.4 | build_runner integration, `--watch`, `doctor`, the `test` wrapper, JSON output | Device tests on Android and iOS run continuously in CI |
| 1.0 | Frozen YAML spec, `ids` / `ids --check`, web and macOS in `platform:`, documentation site, Patrol compatibility table | No more breaking changes from 0.x; migration guides complete |
| After 1.0 | Plugins: built-in steps shipped as Dart packages ([Adding built-in steps](#adding-built-in-steps-plugins-after-10)), and the follow-ups in the [After 1.0 milestone](https://github.com/masa-futa/scenario_patrol/milestone/4) | Added without breaking changes, in minor versions |

Custom step discovery ships in v0.1 with `step` itself: the launch function already needs `package:analyzer` in v0.1, and a `step` call that is not validated would surface mistakes as compile errors in generated code, against the goal in "Validation and errors". The bundled SKILL.md and the patrol_mcp guide ship with the v0.3 release.

## Open questions

- [x] How far to support features with limited Patrol support, such as `$.platform.web` and iOS foldables. Checked against patrol 4.10.0, 4.11.0, 4.12.0, 5.0.0-dev.1 and 5.0.0-dev.2 ([#59](https://github.com/masa-futa/scenario_patrol/issues/59)): the `WebAutomator` interface has kept its methods and arguments since 4.10 (4.12 added `takeNativeScreenshot`, 5.0.0-dev.1 `getNativeViews`, which returns a value), and `MacOSAutomator` has not changed since it came in 4.11 (5.0.0-dev.1 makes `tap` honour `instance`, a change in behaviour only). Neither is marked experimental, so `platform:` offers both. Foldables (`$.platform.mobile.setFoldPosture`, `$.platform.ios.setHingeAngle`, `$.platform.android.setFoldPosture` / `resetFoldPosture`, all from 4.11) are still `@experimental` in 5.0.0-dev.2 and are left out, like every experimental method; they appear on their own once a patrol release drops the annotation, and should be looked at again then, or at the latest with patrol 5.0.0. The experimental `$.platform.windows` of 5.0 waits for `windows` in `platforms`