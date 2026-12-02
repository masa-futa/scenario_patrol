# 0004. The default launch method is a launch function

- Status: Accepted
- Date: 2026-12-02

## Context

The `launch` step has to start the app under test. There are three ways to do it in a Patrol test:

- `widget`: `await $.pumpWidgetAndSettle(const MyApp())`. Minimal setup, but skips everything `main()` does (Firebase, DI, flavor configuration, ...)
- `main`: call the app's `main()`. Close to production, but there is no place to wrap the app, so presets (`given`) cannot inject fakes
- A launch function written by engineers that runs the same initialization as `main()` and then pumps the app

Presets need a way to wrap the app (`ctx.wrapApp`) to inject fakes, and tests also need to fix the app's locale because text selectors depend on it.

## Decision

- The default (`app.launch: function`) calls a launch function annotated with `@ScenarioLaunch`:
  ```dart
  @ScenarioLaunch()
  Future<void> launchApp(PatrolIntegrationTester $, LaunchContext ctx) async {
    await bootstrap();                                    // shared with main()
    await $.pumpWidgetAndSettle(ctx.wrap(const MyApp()));
  }
  ```
- `LaunchContext` carries the wrappers registered by presets (`wrap`), the locale (`locale`) and scenario arguments (`args`)
- `init` generates a template for the launch function. The app only needs to split its initialization (`bootstrap()`) from `runApp`
- A project has exactly one launch function, discovered with `package:analyzer`; none or more than one is a validation error
- `widget` remains for small apps and examples; the generated code applies preset wrappers itself
- `main` remains for apps whose `main()` cannot be split; combining it with a preset that calls `wrapApp` is a validation error

## Consequences

- Real apps start in a production-like state, so the first test rarely fails on missing initialization
- Preset fakes, the locale and flavor switches (read from `--dart-define` inside the function) all flow through one place
- Adopting the package requires a small refactor of `main()` in most apps

## Alternatives considered

- **`widget` as the default.** Lowest setup cost, but most real apps fail immediately on missing initialization, which is a poor first experience.
- **`main` as the default.** Production-like with no refactor, but presets cannot inject fakes, which undermines `given`.
- **Launch function as the only method.** Simplest spec, but small apps and examples would carry boilerplate they do not need.
