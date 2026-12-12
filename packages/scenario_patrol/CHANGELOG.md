## 1.1.0

- Depend on `scenario_patrol_generator` 1.1.0, whose `doctor` can skip a platform the project does not run Patrol on (`doctor: { platforms: [...] }` in `scenario_patrol.yaml`) and catches more setup problems ([#76](https://github.com/masa-futa/scenario_patrol/issues/76)). The runtime helpers are unchanged.
- The bundled skill describes 1.1.0.

## 1.0.0

The first stable release. From 1.0, `package:scenario_patrol/scenario_patrol.dart` and `annotations.dart` follow semantic versioning, as [What 1.0 freezes](https://github.com/masa-futa/scenario_patrol/blob/main/docs/design.md#what-10-freezes) describes. Coming from 0.x, see [Upgrading](https://github.com/masa-futa/scenario_patrol/blob/main/docs/migration.md); there are no breaking changes since 1.0.0-dev.1.

- Depend on `scenario_patrol_generator` 1.0.0, whose `ids --check` follows more of the app's code ([#82](https://github.com/masa-futa/scenario_patrol/issues/82)). The runtime helpers are unchanged.
- The bundled skill describes 1.0.0.

## 1.0.0-dev.1

The Dart API is frozen for 1.0 ([#54](https://github.com/masa-futa/scenario_patrol/issues/54)); [Upgrading](https://github.com/masa-futa/scenario_patrol/blob/main/docs/migration.md) lists every breaking change since 0.1 with how to migrate.

- Depend on `scenario_patrol_generator` 1.0.0-dev.1, which freezes the YAML spec and the CLI, makes `notSee` wait, renames `waitGone` to `waitUntilGone`, prints English messages unless `messages.locale: ja` is set, and adds `ids` and the web and macOS `platform:` methods.
- The bundled skill describes 1.0.0-dev.1: it marks `notSee` waiting and `waitUntilGone` as *(1.0.0-dev.1+)*. Install it again after upgrading.
- Add `package:scenario_patrol/scenario_patrol.dart`, with the annotations, `LaunchContext` and `PresetContext`: what custom steps, presets and the launch function use, and the API that semantic versioning covers from 1.0. The `init` template, the example and the docs import it.
- **Breaking:** `LaunchContext.locale` and `PresetContext.locale` are a `Locale?`, read from the language tag in `app.locale` (`ja`, `en-US`, `zh-Hant-TW`), instead of its text. To migrate: pass `ctx.locale` to the app as it is (`MaterialApp(locale: ctx.locale)`) and remove the code that turned the text into a `Locale`; `ctx.locale?.toLanguageTag()` gives the text back.
- **Breaking:** `package:scenario_patrol/runtime.dart` is documented as the API of generated tests, which changes together with the generator and is not covered by semantic versioning. It no longer exports helpers that generated tests do not call: `sendBack`, `textOf`, `enabledStateOf`, `currentScenarioPlatform` and `hasPermissionDialogs`. To migrate: import `package:scenario_patrol/scenario_patrol.dart` in code you write; replace a removed helper with Patrol's or flutter_test's API (`patrolTargetPlatform` for the platform).
- Add the runtime helper `expectGone`, which generated tests call for `notSee`, now that the step waits until the element is gone. Run `generate` after upgrading, and commit what it changed as [Upgrading](https://github.com/masa-futa/scenario_patrol/blob/main/docs/migration.md#upgrading-in-general) says.
- The generated tests of the example app now run on patrol 4.10.0, 4.12.0 and 5.0.0-dev.2 in CI ([#57](https://github.com/masa-futa/scenario_patrol/issues/57)), and the README links to the resulting [Patrol compatibility table](https://github.com/masa-futa/scenario_patrol#patrol-compatibility).
- Link the new documentation site (https://masa-futa.github.io/scenario_patrol/) from the README and as `documentation` in pubspec.yaml ([#56](https://github.com/masa-futa/scenario_patrol/issues/56)).

## 0.4.0-dev.1

- Depend on `scenario_patrol_generator` 0.4.0-dev.1, which adds the `test`, `doctor` and `generate --watch` commands, a build_runner Builder and `--format json`. The runtime helpers are unchanged.
- The README and the bundled skill run the tests with the new `dart run scenario_patrol test` command ([#51](https://github.com/masa-futa/scenario_patrol/issues/51)). The skill now describes 0.4.0-dev.1, marks `test` and `doctor` as *(0.4.0-dev.1+)*, and runs `doctor` when the tests do not start at all.
- Correct the skill install command in the README: `dart run skills@ get scenario_patrol` only lists the skill; add `--skill scenario-patrol-write-scenarios` to install it.

## 0.3.0-dev.1

- Ship an Agent Skill for AI coding agents that write and fix scenarios: `skills/scenario-patrol-write-scenarios/SKILL.md`. Install it with `dart run skills@ get scenario_patrol --skill scenario-patrol-write-scenarios`. [Using scenario_patrol with AI agents and patrol_mcp](https://github.com/masa-futa/scenario_patrol/blob/main/docs/patrol-mcp.md) explains how to set it up with Patrol's skills and MCP server.
- Add `expectEnabled` and `expectDisabled` for the `seeEnabled` / `seeDisabled` steps ([#47](https://github.com/masa-futa/scenario_patrol/issues/47)). They read the state from the semantics tree (the flags screen readers read), and from `CupertinoButton.enabled`, which semantics lacks.
- Add `@ScenarioPreset` and `PresetContext` for presets (`given:`). `LaunchContext.expectWrapped()`, which generated tests call after the launch function, fails a scenario whose preset registered a wrapper that the launch function did not apply with `ctx.wrap(...)`.
- `LaunchContext.args` now carries the scenario's launch arguments (`app.args`), and presets can read them as `PresetContext.args` ([#45](https://github.com/masa-futa/scenario_patrol/issues/45)).
- Add the runtime helpers `onPlatform`, which runs the branch for the platform the test targets (built on Patrol's `patrolTargetPlatform`, like `platforms:`), and `runOptional`, which logs a failure of the steps it runs, naming the step that failed, instead of failing the scenario. Generated tests call them for the `onPlatform` and `optional` steps ([#44](https://github.com/masa-futa/scenario_patrol/issues/44)).
- Depend on `scenario_patrol_generator` 0.3.0-dev.1, whose generated tests call these helpers.

## 0.2.0-dev.6

- Depend on `scenario_patrol_generator` 0.2.0-dev.6, which handles unreadable and leftover files in the output directory more carefully and no longer says "No problems" after warnings. The runtime helpers are unchanged.

## 0.2.0-dev.5

- Depend on `scenario_patrol_generator` 0.2.0-dev.5, which warns about test names too long for Android and explains how to add a new identifier. The runtime helpers are unchanged.

## 0.2.0-dev.4

- Add the runtime helper `shownText`, which generated tests use to find visible text. Unlike Patrol's `$('...')`, it does not find what was typed into a text field the user can edit. `secretText` leaves such fields out too.
- Add the runtime helper `goBack`, which generated tests call for the `goBack` step. It sends the app the OS back action (`popRoute`), and fails instead of letting the OS close the app.
- Depend on `scenario_patrol_generator` 0.2.0-dev.4, whose generated tests call these helpers.

## 0.2.0-dev.3

- Add the runtime helpers `secretText` and `hideSecrets`. `secretText` finds a text like `$(...)` but describes itself without it, and `hideSecrets` replaces a failure with one that names only the error type.
- Depend on `scenario_patrol_generator` 0.2.0-dev.3, whose generated tests call these helpers when a step uses an env value.

## 0.2.0-dev.2

- Depend on exactly the same version of `scenario_patrol_generator`, so generated tests always match the runtime helpers they call (`expectText(..., secret: true)` needs this version).
- Add an example for the pub.dev Example tab, and explain how this package relates to `scenario_patrol_generator`.
- `expectText` takes `secret:` and leaves both texts out of its failure message when it is set or the field is obscured; with `secret:`, Patrol does not log the wait and a timeout leaves the target out too. These messages no longer print the matched widget, whose description includes a text field's contents.

## 0.2.0-dev.1

- Add `PermissionAnswer.allowOnce` and the `selectLocationPrecision` runtime helper.
- Add `ignoreSemanticsEnabledChanges`, which generated tests run in `setUp` so that Android turning on accessibility mid-test no longer fails a test with "A SemanticsHandle was active at the end of the test".
- Add the runtime helpers `swipeOn`, `pullToRefreshOn`, `waitUntilGone` and `expectText`, used by the new v0.2 steps.

## 0.1.0-dev.1

- Initial development version: v0.1 steps, identifier catalog, launch function, custom steps, `init` / `generate` / `validate`, Japanese messages.
