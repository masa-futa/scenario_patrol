## Unreleased

- Add `generate --watch` ([#49](https://github.com/masa-futa/scenario_patrol/issues/49)): it generates once, then again whenever a scenario, a flow, the identifier catalog, a custom step, preset or launch function, a Dart file under `lib/` (for the `type` selector), `scenario_patrol.yaml`, `pubspec.yaml` or `pubspec.lock` changes, until Ctrl+C. A burst of saves gives one run. A run with errors, or one that could not read a file, prints why and keeps the files generated last time; it never leaves a half-written output. It cannot be combined with `--check`.
- Add a build_runner Builder ([#49](https://github.com/masa-futa/scenario_patrol/issues/49)), `scenario_patrol_generator:scenario_patrol`, so `dart run build_runner build` or `watch` writes the same tests and identifier constants as `generate`. It is off until enabled in `build.yaml`, with the scenario folders added to `sources` (see the README). It does not write the JSON Schema. When only scenario files have errors, the other scenarios' tests and the identifier constants are still written, since build_runner would delete them. The generator now depends on `build` (`>=2.4.2 <6.0.0`), `glob` and `watcher`.

## 0.3.0-dev.1

- Add sub-flows ([#41](https://github.com/masa-futa/scenario_patrol/issues/41)): a flow file under `paths.flows` (`e2e/flows` by default) names a list of steps and the parameters they take (`flow`, `params`, `steps`), and `include: { flow: name, ...args }` runs it from a scenario, `background`, `teardown` or another flow. Each test file that includes a flow gets it once as a function, called from every caller. Unknown flows and arguments (with close names suggested), missing arguments and circular includes are errors; a parameter named like a file variable wins, with a warning. A flow's steps are checked against the platforms of the scenarios that include it, and a parameter that a caller passes an env value to is kept out of logs like the env value itself. Flows are listed by `steps` and offered in editor completion, and `init` adds `paths.flows` and the flow directory to the VS Code settings.
- Add data-driven scenarios ([#42](https://github.com/masa-futa/scenario_patrol/issues/42)): `examples:` in a scenario lists rows of values, and each row becomes its own `patrolTest`, with `${example.column}` expanded in the scenario's `name`, steps and `app.args`. Test names that are the same after expansion, a column a row does not have, `${example...}` outside a scenario with `examples`, rows or values of the wrong shape, and values that contain `${` are errors. Column names can be any text, such as `${example.ケース}`. The Android test-name length warning checks each expanded name. The same problem at the same place is now reported once.
- A number written in a one-line map (`{ pin: 123 }`) no longer keeps the spaces before the `}` as part of its text.
- Add the steps `seeEnabled` and `seeDisabled` ([#47](https://github.com/masa-futa/scenario_patrol/issues/47)), which check that a button, switch or field is enabled or disabled (greyed out). They wait like `see` until the element is visible and in that state, and take `timeout`. `see` with an `enabled` or `disabled` key is an error that names them.
- Add presets ([#43](https://github.com/masa-futa/scenario_patrol/issues/43)): `given:` in a scenario file or a scenario names functions annotated with `@ScenarioPreset`, which run before the app is launched (the file's first, then the scenario's) to set up a starting state, such as a signed-in user. A preset can wrap the app with `PresetContext.wrapApp` to inject fakes. Presets are listed by `steps` and offered in editor completion. Unknown names are errors with close matches suggested, and a preset that wraps the app cannot be combined with `app.launch: main`.
- Add launch arguments ([#45](https://github.com/masa-futa/scenario_patrol/issues/45)): `app: { args: { ... } }` in a scenario file or a scenario passes values (text, numbers, booleans, `${env.NAME}`) to the launch function as `LaunchContext.args`, the scenario's merged over the file's. `args` needs `app.launch: function`, and `app.launch` / `app.locale` stay in `scenario_patrol.yaml`; validation reports either mistake. Files without `args` or presets generate the same code as before.
- Add the `type` selector ([#46](https://github.com/masa-futa/scenario_patrol/issues/46)): `{ type: ElevatedButton }` in the detailed form finds an element by its exact widget class (not a subclass), with `within`, `containing` and `index` like `id` and `text`. It is meant for engineers. Flutter's widgets are imported from `package:flutter/widgets.dart`, Material or Cupertino (from `material_ui` / `cupertino_ui` when the app imports them), and a class declared in the app's `lib/` from its file by `package:` URI with a prefix (`$(product_card.ProductCard)`); no setting is needed. A name found nowhere (with close names suggested), declared in more than one place, abstract or generic is a validation error, and so is a widget of another package, which cannot be named yet. A widget of another package with the same name as a Flutter or app class is taken for that class instead, so it needs `id`.
- Add the control-flow steps `repeat: { times, steps }`, `ifVisible: { target, then, else }` (checks now, does not wait), `onPlatform: { android, ios, web, macos }` and `optional: [...]`, which continues the scenario after a failure and writes a line naming the nested step that failed to the Patrol log ([#44](https://github.com/masa-futa/scenario_patrol/issues/44)). The steps nested in them are validated like any other, and the generated code keeps the YAML comment above each. Steps under an `onPlatform` key are checked for that platform alone, so native steps can be used under `android` / `ios` and Android-only steps under `android`; a key for a platform the scenario's `platforms` excludes is a warning. They are in the JSON Schema and the `steps` listing. A device setting changed in a nested `platform:` step is checked against `teardown` too.

## 0.2.0-dev.6

- `validate` no longer ends with "No problems" when it printed warnings; it says there are no errors and how many warnings there were. The exit code is still 0.
- `generate --check` reports a test or folder it cannot read in the output directory, instead of passing without it or stopping with an exception ([#29](https://github.com/masa-futa/scenario_patrol/issues/29)). An unreadable folder there no longer stops `validate` or `generate` either, and `generate` warns about what it could not read, since stale tests there are not deleted.
- A stale test moved aside that cannot be deleted after a successful run is reported. A copy left behind by a stopped run (`.<name>.scenario_patrol-undo`) is reported by `validate` and `generate`, with the file it was. It can usually be deleted, since a successful run whose cleanup failed leaves the same copy; the hint says when renaming it back makes sense.
- Custom steps are looked for without listing an output directory that leads outside the project, so an unreadable folder there no longer stops the run. Links elsewhere are still followed, each directory once and in a fixed order, and a search directory under `build/` or a hidden one is skipped as before.

## 0.2.0-dev.5

- When an identifier is not in the catalog and no identifier there is close to it, the error now says first how to add a new one (to the catalog, and as the element's `Key` in the app), and only then that a bare string can be written as `{ text: ... }`. It used to offer only `{ text: ... }`, which is wrong for an element without text ([#33](https://github.com/masa-futa/scenario_patrol/issues/33)). With `{ id: ... }`, the text form is not offered.
- Warn when a scenario's test name is too long for Android. The Android test orchestrator names a file after each test (the generated file's path, `feature` and the scenario name), and a name over 255 bytes crashes it and skips the rest of the run, with only "Process crashed" to show for it ([#32](https://github.com/masa-futa/scenario_patrol/issues/32)). Japanese text takes 3 bytes per character, so a long `feature` and scenario name can reach the limit.

## 0.2.0-dev.4

- **Behavior change:** the text selectors (`text`, `textContains`, and the short form for visible text) no longer find what was typed into a text field the user can edit; read-only text such as `SelectableText` is still found. After typing `Padding` into a search field, `tap: Padding` used to tap the field instead of the search result ([#25](https://github.com/masa-futa/scenario_patrol/issues/25)). Generated code finds text with `shownText(...)` instead of `$('...')`. To migrate: check a field's contents with `seeText` on the field's identifier instead of `see: <typed text>`, and give a field an identifier where `enterText` or `clear` named it by text, which is now a validation error.
- Add the `goBack` step, which goes back one screen as the OS back action does inside the app, on iOS and Android, and fails where the OS would close the app. Using `pressBack` (Android only) in a scenario for other platforms now points to it.
- Add [Writing scenarios](https://github.com/masa-futa/scenario_patrol/blob/main/docs/writing-scenarios.md), a guide for the people who write scenarios. `init` links to it in the sample scenario and in its closing message.
- An output directory (`paths.output`) that leads out of the project through a symbolic link is an error, reported before anything in it is read.
- A file in the output or custom step directories that cannot be read no longer stops the run: a generated test is left alone, and a Dart file is skipped with a warning.
- Undoing a failed run puts back only the files that are still as the run left them, at the same place; a file that something else changed meanwhile, or whose path now leads elsewhere, is reported instead of overwritten. A stale test is moved aside until the run succeeds, so undoing puts the same file back, and directories the run created are removed again.

## 0.2.0-dev.3

- A target whose text uses an env value (`tap: "${env.NAME}"`, also inside `within` and `containing`) is found with `secretText`, which keeps the value out of Patrol's step log. Such a step, and a native step or `openUrl` that uses an env value, runs through `hideSecrets`, so its failure message names only the error type.
- `generate`, `schema` and `init` check every file they would change before changing any, and write nothing when one of them is outside the project, or two of them are the same file, once symbolic links are followed. `generate` no longer follows links when it looks for stale tests.
- If a file cannot be written, `generate` and `init` undo the changes the run made, and report the file instead of stopping with an exception.
- `paths.ids` and `paths.ids_dart` cannot be `.scenario_patrol/schema.json`. `generate` and `schema` refuse to replace a file there that is not a schema scenario_patrol wrote.
- A file of the patrol package that cannot be read is reported as an error at a `platform:` step, and as a warning when the schema is written without the `platform:` methods. It used to stop the run.
- A `scenario_patrol.yaml` that exists but cannot be read is reported as an error instead of stopping the run. When it cannot be read, `init` shows why and does not create `.vscode/settings.json`, which would point at the default scenario directory. Run `init` again once the config reads.
- Warn when a scenario turns a device setting on or off with `platform:` (`disableWifi`, `enableAirplaneMode`, ... : a method with an `enable` / `disable` pair) and the file's `teardown` does not set it again, since the change stays for later tests on the device.
- `scenario_patrol steps | head` and other commands whose output pipe closes early end quietly instead of with a `Broken pipe` stack trace.
- Read `scenario_patrol.yaml` once: `messages.locale` comes from the same parse as the rest of the config.

## 0.2.0-dev.2

- Point the README and the pub.dev Example tab to `scenario_patrol`, the package apps add.
- `seeText` whose target or expected text uses an env value generates `secret: true`, which keeps the value out of its failure messages. `log` / `screenshot` warn when they use an env value, since they write it out as is.

## 0.2.0-dev.1

- Add English messages (`messages.locale: en`), including schema descriptions and `steps` output, and `init --locale en` for English templates.
- Add the JSON Schema for editor completion: `generate` and the new `schema` command write `.scenario_patrol/schema.json` (built-in steps, identifiers, custom steps, `platform:` methods), and `init` sets up VS Code to use it.
- Add the `steps` command, which lists the steps a scenario can use.
- Add native steps: `nativeTap`, `nativeEnterText`, `openUrl`, `pressHome`, `pressBack`, `permission: allowOnce`, `permission: { location: fine | coarse }`, and `platform:` for any `$.platform` method of the resolved patrol package, read from its source.
- Add native selectors (`text`, `textContains`, `id`, `index`, or per-platform `android` / `ios` fields).
- Generated groups call `setUp(ignoreSemanticsEnabledChanges)`, closing a race that occasionally failed the first test on Android.
- Add the steps `longPress`, `clear`, `swipe`, `pullToRefresh`, `seeCount`, `seeText`, `waitUntilExists`, `waitGone`, `pump`, `screenshot` and `log`.
- Warn when `screenshot` is used in a scenario whose `platforms` name iOS or macOS (Patrol 4.x skips it there).
- Warn when `screenshot` is used on web with patrol 4.10 or 4.11 (web screenshots need 4.12).
- Reject `.inf` and `.nan` where a number is expected; they used to produce Dart that does not compile.
- `nativeTap` / `nativeEnterText` with an invalid target still check their other arguments, and a misspelled argument of a `platform:` method with one positional parameter is reported by name.

## 0.1.0-dev.1

- Initial development version: v0.1 steps, identifier catalog, launch function, custom steps, `init` / `generate` / `validate`, Japanese messages.
