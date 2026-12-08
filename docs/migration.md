# Upgrading

This page lists every change since 0.1 that can make a project that worked stop working, or work differently, and what to change. Each section starts with who it concerns, so you can skip the ones that do not.

From 1.0, scenario_patrol follows semantic versioning; [What 1.0 freezes](design.md#what-10-freezes) says what that covers.

## Upgrading in general

1. Change the version of `scenario_patrol` in `pubspec.yaml` and run `flutter pub get`. Upgrade `scenario_patrol` only: it depends on `scenario_patrol_generator` of exactly the same version. If `scenario_patrol_generator` is in your `pubspec.yaml` too, remove it, or give it the same version.
2. Run `dart run scenario_patrol doctor`. It reports a generator of another version, and setup that the new version needs.
3. Run `dart run scenario_patrol validate` and fix what it reports. Each breaking change below says what validation tells you, when it can tell.
4. Run `dart run scenario_patrol generate` and commit the generated files it changed: the identifier constants (`lib/test_ids.g.dart`), which are committed by default (`commit.ids: true`) and whose header names the version, and the generated tests if you commit them (`commit.tests: true`). `generate --check` compares the files on disk with the YAML, so it passes on your machine as soon as you regenerate, but it fails in CI, which checks out what is committed, until you commit the regenerated files (see [Generated code and committed tests](#generated-code-and-committed-tests)).
5. If you use the skill for AI agents, install it again, so that it describes the version you use: `dart run skills@ get scenario_patrol --skill scenario-patrol-write-scenarios`.

## 0.4 to 1.0

### `notSee` waits until the element is gone

**Concerns** scenarios and flows that use `notSee`. Nothing to change.

`notSee` used to check the screen once, at that moment. It now waits until the element is gone, then checks, like `see` waits until an element appears. It fails if the element is still there after `timeout` (`existsTimeout`, 10 seconds by default):

```yaml
- tap: save_button
- notSee: Saving…                      # waits until the indicator is gone
- notSee: { target: Error, timeout: 2s }
```

A `notSee` that passed before still passes, at once: when nothing is found, it returns without waiting. One that failed because the element was still there now waits for it to go, and passes if it goes within `timeout`: an element that disappears after 2 seconds used to fail `notSee` at once, and now passes it. Only an element that stays makes `notSee` fail, after `timeout`. A `waitGone` (now `waitUntilGone`) right before a `notSee` of the same element is no longer needed. When you remove it, move its `timeout`, if it has one, to the `notSee`, or the `notSee` waits only `existsTimeout`:

```yaml
# before
- waitGone: { target: Loading, timeout: 30s }
- notSee: Loading
# after
- notSee: { target: Loading, timeout: 30s }
```

### `waitGone` is now `waitUntilGone`

**Concerns** scenarios and flows that use `waitGone`.

The step was renamed after Patrol's `waitUntilVisible` and `waitUntilExists`. Its arguments are the same. Validation reports the old name:

```
e2e/scenarios/checkout.yaml:15:9 error
  "waitGone" was renamed to "waitUntilGone" in 1.0. Write "waitUntilGone" instead; its arguments are the same.
  Did you mean: waitUntilGone
  See "Upgrading" in the documentation: https://masa-futa.github.io/scenario_patrol/migration

  14 |       - tap: place_order
  15 |       - waitGone: Loading
     |         ^^^^^^^^
```

```yaml
# before
- waitGone: Loading
# after
- waitUntilGone: Loading
```

Validation reports `waitGone` in scenarios and in flows that a scenario includes. A flow that no scenario includes is not checked (validation only warns that its steps are unchecked), so search your flow folder for `waitGone` as well.

`waitUntilGone` is for engineers, like `waitUntilVisible`. To check that something has gone, write `notSee`, which now waits too.

### Messages are in English by default

**Concerns** projects whose `scenario_patrol.yaml` has no `messages.locale`, and running `init` without `--locale`.

Validation messages, `doctor`, `steps`, `--format json` and the descriptions in the JSON Schema were in Japanese unless `messages.locale` said `en`. They are now in English unless it says `ja`. `init` writes `messages.locale` either way, so a project that `init` set up keeps its language. To keep Japanese, add this line to `scenario_patrol.yaml`:

```yaml
messages: { locale: ja }
```

`init` writes English templates unless you pass `--locale ja`:

```bash
dart run scenario_patrol init --locale ja
```

### `ctx.locale` is a `Locale`

**Concerns** launch functions and presets that read `ctx.locale`.

`LaunchContext.locale` and `PresetContext.locale` were the text of `app.locale` (`String?`). They are now a Flutter `Locale?`, read from that text. Remove the code that turned the text into a `Locale` and pass `ctx.locale` on as it is. The compiler points at the code to change:

```dart
// before
final locale = ctx.locale == null ? null : Locale(ctx.locale!);
await $.pumpWidgetAndSettle(ctx.wrap(MyApp(locale: locale)));

// after
await $.pumpWidgetAndSettle(ctx.wrap(MyApp(locale: ctx.locale)));
```

If you still need the text, `ctx.locale?.toLanguageTag()` gives it back (`en-US`).

`app.locale` must now be a language tag: a language, then optionally a script (four letters) and a region (two letters or three digits), joined by `-` or `_`, such as `ja`, `en-US`, `en_US`, `zh-Hant-TW` or `es-419`. Validation reports anything else in `scenario_patrol.yaml`:

```
scenario_patrol.yaml:16:11 error
  "Japanese" in app.locale is not a language tag.
  Write a language, then optionally a script (4 letters) and a region (2 letters or 3 digits), joined by - or _ (ja, en-US, zh-Hant-TW, es-419). The launch function gets it as a Locale.

  16 |   locale: Japanese
     |           ^^^^^^^^
```

### Dart code imports `package:scenario_patrol/scenario_patrol.dart`

**Concerns** custom steps, presets and launch functions. Nothing to change unless you call runtime helpers yourself.

`package:scenario_patrol/scenario_patrol.dart` is new: it has the annotations (`@ScenarioStep`, `@ScenarioPreset`, `@ScenarioLaunch`) and `LaunchContext` / `PresetContext`, the API that semantic versioning covers. `annotations.dart` and `runtime.dart` still work, so existing imports compile, but new code and the `init` template import the new library:

```dart
// before
import 'package:scenario_patrol/annotations.dart';
import 'package:scenario_patrol/runtime.dart';
// after
import 'package:scenario_patrol/scenario_patrol.dart';
```

`runtime.dart` is for generated tests. It changes together with the generator and is not covered by semantic versioning, so do not call its helpers from your own code. It no longer exports the helpers that generated tests do not call: `sendBack`, `textOf`, `enabledStateOf`, `currentScenarioPlatform` and `hasPermissionDialogs`. If your code used one, the compiler reports it: use Patrol's or flutter_test's API instead (for the platform, Patrol's `patrolTargetPlatform`).

## 0.3 to 0.4

No breaking changes. 0.4 adds commands (`test`, `doctor`, `generate --watch`), the build_runner Builder and `--format json`, which leave existing projects as they were.

## 0.2 to 0.3

### A flows folder inside the scenarios folder

**Concerns** projects whose `paths.scenarios` contains the folder of `paths.flows` (`e2e/flows` by default), for example `paths.scenarios: e2e`. The default paths are not affected.

0.3 added flow files, read from `paths.flows`. When that folder is inside `paths.scenarios`, its files are flows, not scenarios. A scenario file kept in that folder is then read as a flow, and validation reports that it has no `flow` key. Move such scenarios out of the flows folder, or set `paths.flows` to another folder.

## 0.1 to 0.2

### Visible text no longer finds what was typed into a field (0.2.0-dev.4)

**Concerns** scenarios that check typed text with `see`, or point at a text field by its text.

The text selectors (`text`, `textContains` and the short form for visible text) find text the screen shows. They used to find a text field the user can edit whose contents equal the text too, so after typing `Padding` into a search field, `tap: Padding` tapped the field instead of the search result. Read-only text such as `SelectableText` is still found.

- To check what a field holds, use `seeText` with the field's identifier instead of `see` with the typed text:

  ```yaml
  # before
  - see: user@example.com
  # after
  - seeText: { target: login_email, text: user@example.com }
  ```

- `enterText` and `clear` need an identifier. Validation reports a text target: give the field an identifier in `e2e/test_ids.yaml` and as its `Key` in the app.

  ```
  "enterText" finds a text field by its identifier. Visible text does not find a field: ...
  ```

A `see` of typed text does not fail validation; it fails when the test runs, because the text is not on the screen outside the field.

### The runtime and the generator are the same version (0.2.0-dev.2)

**Concerns** projects that list `scenario_patrol_generator` in `pubspec.yaml` themselves.

`scenario_patrol` depends on exactly its own version of `scenario_patrol_generator` (it used to accept a newer generator too), so that generated tests always call helpers the runtime has. A project that pins the generator to another version no longer resolves. Remove `scenario_patrol_generator` from `pubspec.yaml`, or give it the same version. From 0.4, `doctor` reports two different versions.

### Paths must stay inside the project (0.2.0-dev.3, 0.2.0-dev.4)

**Concerns** unusual `paths` settings. Validation reports each case with the path.

`generate`, `schema` and `init` check every file they would write before writing any:

- `paths.ids` and `paths.ids_dart` cannot be `.scenario_patrol/schema.json`.
- A path, once symbolic links are followed, must stay inside the project, and two outputs cannot be the same file. `paths.output` that leads out of the project through a link is an error.
- `generate` and `schema` replace only files they wrote (with the `// GENERATED by scenario_patrol` header, or a schema whose `title` is scenario_patrol's).

### `.inf` and `.nan` are not numbers (0.2.0-dev.1)

**Concerns** no working project: these values used to produce Dart that did not compile. Validation now reports them. Write a number.

## Generated code and committed tests

**Concerns** projects that commit generated files: the identifier constants by default (`commit.ids: true`), the generated tests with `commit.tests: true`. Also anyone who edits generated tests.

Every version can change the generated tests and the runtime helpers they call, together; this is not a breaking change in itself, since generated files are made again from the YAML. Every generated file's header names the generator version, so an upgrade changes `lib/test_ids.g.dart` too, even when the catalog did not change. After upgrading, run `generate` and commit what it changed: `lib/test_ids.g.dart`, and the generated tests with `commit.tests: true`. `generate --check` compares the files on disk with the YAML, so it passes locally once you regenerate, but CI's clean checkout fails it until the regenerated files are committed. Do not edit generated tests: the next `generate` replaces them.
