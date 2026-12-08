---
name: scenario-patrol-write-scenarios
description: Write, fix and review scenario_patrol YAML scenarios (Patrol E2E tests generated from YAML) in a Flutter project that has scenario_patrol.yaml and a scenario folder (e2e/scenarios/ by default). Use when asked to add or change a test scenario, to fix errors or warnings from `dart run scenario_patrol validate` or `generate`, or to explain why a generated scenario test fails. Not for hand-written Patrol tests or for custom steps written in Dart.
---

# Writing scenario_patrol scenarios

scenario_patrol turns YAML scenarios into Patrol tests. People who are not engineers write the YAML; engineers provide identifiers, custom steps, presets and the launch function. Your job here is the YAML. Generated Dart under the output directory (`patrol_test/generated/` by default) is never edited by hand: change the YAML and generate again.

This skill describes the scenario_patrol version it ships with: 1.0.0-dev.1. Features marked *(0.3.0-dev.1+)* are not in 0.2.x, those marked *(0.4.0-dev.1+)* are not in 0.3.x, and those marked *(1.0.0-dev.1+)* are not in 0.4.x (before 1.0, `notSee` did not wait, and `waitUntilGone` was called `waitGone`): check the `scenario_patrol` version in `pubspec.lock`, and do not use them with an older one (its `validate` reports unknown steps and keys as errors, and an unknown command fails). If the project's version is newer, `dart run scenario_patrol steps` and validation are the source of truth. Full reference: [Writing scenarios](https://github.com/masa-futa/scenario_patrol/blob/main/docs/writing-scenarios.md) (read it before writing anything non-trivial) and the [design document](https://github.com/masa-futa/scenario_patrol/blob/main/docs/design.md).

## Before you write

1. Read `scenario_patrol.yaml` at the project root. `paths.scenarios` (default `e2e/scenarios`) is the only folder that is read, `paths.ids` (default `e2e/test_ids.yaml`) is the identifier catalog, and `app.locale` is the language the tests are meant to run in. It is only passed on: with `app.launch: function` (the default) the launch function applies it only if it passes `ctx.locale` to the app, and with `app.launch: widget` or `main` it is not applied. Check the language the app actually shows in tests (the launch function in `patrol_test/launch.dart`, the app's localization setup, existing scenarios) before writing visible text; when unsure, prefer identifiers.
2. Run `dart run scenario_patrol steps`. It lists the built-in steps, the project's custom steps (`step:`) with their arguments, its presets (`given:`) and the `platform:` methods of the installed patrol version. Use only what it lists.
3. Read the identifier catalog and one or two existing scenario files, and follow their style (language of names, use of `background`, tags).
4. Look at the app's screens in `lib/` to find the texts and the `Key`s the identifiers belong to, when the task names a screen.

## Workflow

```bash
dart run scenario_patrol validate   # every mistake with file:line:column and a fix; exit 1 on errors
dart run scenario_patrol generate   # validate, then write the tests, test_ids.g.dart and the JSON Schema
dart run scenario_patrol test <paths.scenarios>/<path>.yaml   # (0.4.0-dev.1+) validate, generate, then patrol test on that file's test
dart run scenario_patrol doctor     # (0.4.0-dev.1+) check the project setup: versions, patrol_cli, Patrol's Android and iOS setup
```

A scenario file's test is at the same relative path under `paths.output` (default `patrol_test/generated`) as the YAML under `paths.scenarios`, with `_test.dart` in place of `.yaml`: `e2e/scenarios/cart/checkout.yaml` becomes `patrol_test/generated/cart/checkout_test.dart` with the defaults. `test` takes scenario files or folders first; the arguments after them go to `patrol test` unchanged (`--dart-define`, `--tags`, `-d <device>`). With an older version, run `generate`, then `patrol test --target <that test>`.

- When the tests do not start at all (the build fails, Patrol finds no tests, the runner is missing), run `doctor` before changing any scenario: it names the setting that is wrong and where. Setting up the project is an engineer's task; report what `doctor` says instead of changing Android or iOS files unless you were asked to.

- Run `validate` after every edit. Fix every error; errors stop generation. Read every warning and decide: fix it, or keep the scenario as it is when the warning describes something intended (for example a step that does nothing on one of the scenario's platforms), and say so. Do not work around a message: it names the fix.
- If generated files are committed (`commit.tests: true`), run `generate` and commit them with the YAML; `generate --check` in CI fails otherwise.
- Secrets come from `--dart-define` (`patrol test --dart-define=EMAIL=...`). Never write their values in YAML.
- A failing test's generated code has a comment `// <file>.yaml:<line>  <step>` above each step: map the failure back to that YAML line and fix the YAML (or report what the app does differently).

## File and scenario keys

```yaml
feature: Cart                     # required: group name in reports
platforms: [android, ios]         # optional: android, ios, web, macos
tags: [smoke]                     # optional: patrol test --tags smoke
given: signed_in                  # optional: presets for every scenario (0.3.0-dev.1+)
vars:                             # optional: ${product} below
  product: Limited set
config:                           # optional: waiting times for this file
  visibleTimeout: 20s
app:                              # optional: values for the launch function (0.3.0-dev.1+)
  args: { flavor: staging }
background:                       # optional: steps before every scenario
  - launch
teardown:                         # optional: steps after every scenario, also on failure
  - platform: enableWifi

scenarios:                        # required
  - name: shows the items in the cart   # required, unique in the file
    given: [cart_has_items]       # added after the file's presets
    tags: [cart]                  # added to the file's tags
    platforms: [android]          # replaces the file's platforms
    skip: waiting for the new cart screen   # or true
    app:
      args: { offline: true }     # added to the file's app.args
    steps:                        # required
      - see: "${product}"
```

- Every scenario must run `launch` once (usually in `background`) and must work on its own: never rely on another scenario's state. Use a preset for a starting state.
- *(0.3.0-dev.1+)* `app.args` passes values to the launch function, for example to start against another backend; a scenario's values replace the file's values of the same name. Which names mean something depends on the project's launch function (`patrol_test/launch.dart`): read it, and use only names it reads. `app.launch` and `app.locale` belong in `scenario_patrol.yaml`, not in scenario files.
- *(0.3.0-dev.1+)* When the same steps should run with different values (each kind of wrong input), add `examples` to the scenario instead of copying it: each row becomes its own test, and `${example.column}` inserts the row's value in `name`, `steps` and `app.args`. Put a column that differs per row in `name`; every row needs every column used; row values cannot contain `${...}`.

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
- Keep `feature` + `name` short: on Android the full test name becomes a file name of at most 255 bytes (Japanese is 3 bytes per character). Validation warns.

## Selectors

Short form, a single string:

- lowercase letters, digits and `_`, starting with a letter (`login_submit`) → an **identifier** from the catalog; unknown ones are errors
- anything else (uppercase, spaces, symbols, non-ASCII) → **visible text**, matched exactly
- a lowercase one-word label must be written as text: `tap: { text: ok }`

Detailed form: start with exactly one of `id`, `text`, `textContains` (or `type`, below), then add `within`, `containing` or `index` (from 0):

```yaml
- tap:
    text: Delete
    within: { id: cart_item, containing: Limited set }
```

*(0.3.0-dev.1+)* `type: ElevatedButton` finds widgets of exactly that class (not subclasses). It is for engineers who know the app's code: use it only when the user asked for it or the scenario file already does, and prefer identifiers and visible text, which keep working when a screen is rebuilt differently.

Visible text is what the screen shows, never what was typed into a field. To type into or check a field, use its identifier. Prefer identifiers for text fields, icons, repeated elements and anything whose wording changes; prefer visible text for checking messages the user reads.

`native*` steps act on OS screens (permission dialogs, settings, WebViews); their short form is always visible text, `{ id: ... }` is an Android resource ID or iOS identifier.

## Steps by purpose

| Purpose | Steps |
| --- | --- |
| Start | `launch` |
| Touch and type | `tap`, `longPress`, `enterText: { target, text, hideKeyboard? }`, `clear`, `scrollTo`, `swipe: { target, direction, distance? }`, `pullToRefresh` |
| Check | `see` (waits until it appears; the usual check), `notSee` *(1.0.0-dev.1+: waits until it is gone)*, `seeText: { target, text }` (exact text of one element, e.g. a field), `seeCount: { target, count }` (now), `seeEnabled` / `seeDisabled` *(0.3.0-dev.1+)* (waits until the element appears and is usable / greyed out) |
| Navigate | `goBack` (in-app back, iOS and Android), `pressHome`, `pressBack` (Android only), `openUrl` |
| OS | `permission: allow \| allowOnce \| deny \| { location: fine \| coarse }`, `nativeTap`, `nativeEnterText: { target, text }`, `platform: <method>` or `platform: { <method>: { args } }` |
| Record | `screenshot: <name>`, `log: <text>` |
| Repeat and branch *(0.3.0-dev.1+)* | `repeat: { times, steps }`, `ifVisible: { target, then, else? }` (checks now, no wait), `onPlatform: { android: [...], ios: [...] }`, `optional: [...]` (steps allowed to fail) |
| Reuse *(0.3.0-dev.1+)* | `include: <flow>` or `include: { flow, <param>: <value> }` (see below) |
| Custom | `step: <name>` or `step: { name, <arg>: <value> }` |
| Engineer-only waits | `waitUntilVisible`, `waitUntilExists`, `waitUntilGone` *(1.0.0-dev.1+)*, `pumpAndSettle`, `pump`: use `see` and `notSee` for checks |

Waiting: steps wait for their element (10 s by default). Give one step more time with `timeout: 30s` (`see`, `notSee`, `seeText`, `seeEnabled`, `seeDisabled`, `nativeTap`, `nativeEnterText`) or `visibleTimeout: 30s` (`tap`, `longPress`, `enterText`, `clear`), or a whole file with `config`. There is no fixed-time sleep; wait for what should happen.

Prefer plain steps to `repeat` / `ifVisible` / `optional`: a scenario that checks a fixed result is easier to trust. Use `ifVisible` and `optional` only for what the test cannot control (a one-time tutorial, a promotion banner), and wait for the screen first, since `ifVisible` does not wait. Under an `onPlatform` key, steps are checked as if `platforms` were that platform alone, so Android-only steps can go under `android`.

## Values

- Quote text that contains `${...}`, `: ` or ` #`, starts with a symbol (`*&![{@` and backtick), or is `true`/`false`/`null`.
- Durations: `500ms`, `2s`, `1.5s`, `1m`.
- `${name}` uses `vars`; `${env.NAME}` uses a `--dart-define` value. Do not put `${env...}` in `log` or `screenshot`.

## Presets (`given`) *(0.3.0-dev.1+)*

A preset is a Dart function an engineer wrote with `@ScenarioPreset` that prepares state (signed in, data present) before the app starts. Order: the file's `given`, the scenario's `given`, then `background`, then the steps. Use only presets listed by `steps`. Prefer a preset to logging in through the UI in every scenario.

## Ask an engineer instead of guessing

Stop and ask (or say clearly what is needed) when the scenario needs:

| Need | Ask for |
| --- | --- |
| An element with no usable text or identifier (text field, icon, one of several identical items) | An identifier in the catalog and a `Key` on the widget |
| Something no step can do, or a long sequence repeated in many files | A custom step (`step:`) |
| A starting state (signed in, data in the app) | A preset (`given:`) |
| A secret value | An `${env...}` name and the value in CI |
| A different app start (flavor, backend) | A change to the launch function (`patrol_test/launch.dart`); for some scenarios only, a value it reads from `app.args` |

Use identifiers from the catalog freely. Use only the custom steps and presets that `steps` lists, and do not create new identifiers, custom steps or presets on your own. Do not add a `Key` or edit `test_ids.yaml` unless you were asked to change the app too. If you do add an identifier, add it to both the catalog and the widget, and run `generate` so `test_ids.g.dart` is updated.

## Common mistakes

- `see: user@example.com` to check a text field: use `seeText` with the field's identifier.
- `waitGone`: it is `waitUntilGone` from 1.0, and checks that something disappeared are written with `notSee`, which waits.
- `tap: Delete` when several match: narrow with `within`, `containing`, `index`, or ask for an identifier.
- Tapping an element below the fold: `scrollTo` it first; steps do not scroll.
- `pressBack` or an Android-only `platform:` method in a scenario that also runs on iOS: set `platforms: [android]`, put it under `onPlatform: { android: ... }`, or use `goBack`.
- A web-only or macOS-only `platform:` method (`pressKey`, `addCookie`, `tapMenu`, ...) in a scenario for other platforms: set `platforms: [web]` or `[macos]`, or put it under that `onPlatform` key. `steps` shows which platforms each method works on.
- A `platform:` step that changes a device setting (`disableWifi`, `enableDarkMode`, `setMockLocation`) without undoing it in `teardown`.
- `seeEnabled` / `seeDisabled` failing with "has no enabled or disabled state": the widget does not report it to screen readers. Ask an engineer for `Semantics(enabled: ...)` in the app; do not replace the check with `see`.
- Editing a generated `_test.dart` file instead of the YAML.

## Reusing steps: flows and `include` *(0.3.0-dev.1+)*

When several scenarios repeat the same steps (signing in, opening the cart), write them once in a flow file under `paths.flows` (default `e2e/flows/`) and run it with `include`:

```yaml
# e2e/flows/sign_in.yaml
flow: sign_in
description: Signs in from the login screen
params: [email, password]
steps:
  - enterText: { target: login_email, text: "${email}" }
  - enterText: { target: login_password, text: "${password}" }
  - tap: login_submit
```

```yaml
- include: { flow: sign_in, email: "${env.EMAIL}", password: "${env.PASSWORD}" }
- include: open_cart               # a flow without params
```

- Give every value in `params`, as text. A flow cannot read `${example...}`: pass a row's values as params.
- Keep flow files in the flow folder; other YAML under `paths.scenarios` is read as scenarios.
- `include` works inside `repeat`, `ifVisible`, `optional` and `onPlatform`, and flows can include other flows (not themselves).
- `dart run scenario_patrol steps` and editor completion list the project's flows with their params. Use a flow for steps you can write yourself; ask an engineer for a custom step only for what the steps cannot do.

## Running and debugging on a device

To run a generated test, take screenshots or inspect the native UI tree from an agent, use Patrol's MCP server. See [Using scenario_patrol with patrol_mcp](https://github.com/masa-futa/scenario_patrol/blob/main/docs/patrol-mcp.md).
