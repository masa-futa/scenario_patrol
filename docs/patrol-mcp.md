# Using scenario_patrol with AI agents and patrol_mcp

This guide is for teams that let AI coding agents (Claude Code, Cursor, Copilot and others) work on their E2E tests. It covers the skill that ships with scenario_patrol, Patrol's own AI tooling, when to use which, and a workflow that combines them. Facts about Patrol's tooling were checked on 2026-12-07 against patrol_mcp 0.2.2 and the sources linked below.

- [What each tool does](#what-each-tool-does)
- [When to use which](#when-to-use-which)
- [Setting up](#setting-up)
- [A combined workflow](#a-combined-workflow)
- [Limits](#limits)

## What each tool does

| Tool | From | What it gives an agent |
| --- | --- | --- |
| `scenario-patrol-write-scenarios` skill | scenario_patrol | Instructions for writing and fixing scenario YAML: the workflow (`validate` → `generate` → `patrol test`), keys, selectors, steps, presets, what to ask an engineer for and common mistakes |
| `patrol-write-test` and other Patrol skills | patrol | Instructions for writing Patrol tests in Dart: order of actions, finders and assertions, native dialogs, test keys ([Agent Skills](https://patrol.leancode.co/documentation/other/agent-skills)) |
| patrol_mcp | Patrol team | An MCP server that wraps `patrol develop` and gives the agent tools to run a test on a device and look at the result ([Patrol MCP](https://patrol.leancode.co/documentation/other/patrol-mcp), [pub.dev](https://pub.dev/packages/patrol_mcp)) |

The skills teach an agent how to write tests; patrol_mcp lets it run them. scenario_patrol's skill and Patrol's skills cover different files: YAML scenarios, and hand-written Dart (custom steps, presets, the launch function).

### patrol_mcp's tools

As listed in the [patrol_mcp README](https://pub.dev/packages/patrol_mcp) (0.2.2):

| Tool | What it does |
| --- | --- |
| `run` | Runs a test file and waits for it to finish. Picks a device on its own (Android device, then Android emulator, then iOS device, then iOS simulator) or takes `device`. If `PATROL_FLAGS` contains `--device`, that device is always used and `device` is ignored |
| `devices` | Lists attached Android and iOS devices |
| `status` | Returns the session's state and recent output |
| `screenshot` | Takes a screenshot of the device in the active session |
| `native-tree` | Fetches the native UI tree of the device in the active session |
| `quit` | Stops the active session |

The session is a `patrol develop` session, kept alive between runs. Flavors, a fixed device and other `patrol develop` flags are passed through the `PATROL_FLAGS` environment variable of the server, not per call: to use another device while `PATROL_FLAGS` pins one with `--device`, change that flag and restart the server.

## When to use which

| You want to | Use |
| --- | --- |
| Add or change a scenario made of standard actions (tap, type, check text, answer a permission dialog) | scenario_patrol skill: the agent edits YAML, and `validate` checks it before any code exists |
| Fix a validation error or warning | scenario_patrol skill: each message names the file, line and fix |
| Do something YAML cannot express (a complex gesture, reading app state, talking to a backend) | Patrol's `patrol-write-test` skill: the agent writes a custom step in Dart (`@ScenarioStep`), and the scenario calls it with `step:` |
| Prepare a starting state (signed in, data present) | Patrol's skill for the Dart side of a preset (`@ScenarioPreset`), then `given:` in YAML |
| Run a generated test, see why it failed, look at the screen | patrol_mcp |
| A one-off, screen-specific test that will not be reused by non-engineers | Patrol's skills alone, without YAML |

Generated tests come out the same for the same YAML, can be regenerated in CI, and can be read by people who do not read Dart; tests an agent writes directly in Dart can differ between runs and need a closer review. See [Relation to existing tools](design.md#relation-to-existing-tools) in the design document.

## Setting up

### The scenario_patrol skill

The skill ships inside the `scenario_patrol` package from 0.3.0-dev.1 at `skills/scenario-patrol-write-scenarios/SKILL.md`, in the [Agent Skills](https://agentskills.io/) format. The skill describes the scenario_patrol version it ships with, and uses features that 0.2.x does not have: presets (`given`), `app.args`, `examples`, `seeEnabled` / `seeDisabled`, the `type` selector, the control-flow steps (`repeat`, `ifVisible`, `onPlatform`, `optional`) and `include`. If your project uses 0.2.x, upgrade scenario_patrol before using the skill; 0.2.x's `validate` reports each of these as an error.

Install it with the Dart [`skills`](https://pub.dev/packages/skills) command, which copies the skills of your dependencies into your agent's folder:

```bash
dart run skills@ get scenario_patrol --agent claude --skill scenario-patrol-write-scenarios
```

Name the skill with `--skill` (or pass `--all`, which also installs the skills of your other dependencies): without either, the command only lists the skills it found.

`--agent` is `claude` (`.claude/skills/`), `cursor` (`.cursor/skills/`), `copilot` (`.github/skills/`), `generic` (`.agents/skills/`) and others listed in the `skills` README. Without it, the agent is detected from the project, except GitHub Copilot, which is never detected (its `.github/` folder is used for other things): pass `--agent copilot` for it. Run it again after upgrading scenario_patrol, so the skill matches the version you use. `dart run skills@` needs Dart 3.12 or later. On Dart 3.10 and 3.11, run `dart pub global activate skills` and then `dart pub global run skills get scenario_patrol --agent claude --skill scenario-patrol-write-scenarios`. The `skills` command does not support older SDKs.

If you cannot use the `skills` command, copy the `skills/scenario-patrol-write-scenarios` folder into your agent's skills folder (for Claude Code, `.claude/skills/`): from the package, whose location is the `rootUri` of `scenario_patrol` in `.dart_tool/package_config.json`, or from [GitHub](https://github.com/masa-futa/scenario_patrol/tree/main/packages/scenario_patrol/skills), choosing the tag of the version you use (`v0.3.0-dev.1` or later).

### Patrol's skills

Patrol bundles its skills from patrol 4.11.0 ([changelog](https://pub.dev/packages/patrol/changelog)). scenario_patrol supports patrol 4.10.0 and later, so with 4.10.x, upgrade patrol or install the skills from GitHub. From [Patrol's Agent Skills docs](https://patrol.leancode.co/documentation/other/agent-skills):

```bash
dart run skills@ get --agent claude -p patrol -s patrol-setup -s patrol-write-test
```

On Dart 3.10 and 3.11:

```bash
dart pub global activate skills
```

```bash
dart pub global run skills get --agent claude -p patrol -s patrol-setup -s patrol-write-test
```

On older SDKs or with patrol 4.10.x, install them from GitHub with Node.js (this follows Patrol's `master` branch, not your patrol version):

```bash
npx skills add leancodepl/patrol/skills -s '*' -a claude-code -y
```

### patrol_mcp

From [Patrol's MCP docs](https://patrol.leancode.co/documentation/other/patrol-mcp):

```bash
dart pub add --dev patrol_mcp
```

and in the agent's MCP configuration (`.mcp.json` at the project root for Claude Code; `.cursor/mcp.json` for Cursor; other editors in the docs):

```json
{
  "mcpServers": {
    "patrol": {
      "command": "dart",
      "args": ["run", "patrol_mcp"],
      "env": {
        "PROJECT_ROOT": ".",
        "PATROL_FLAGS": "--dart-define=EMAIL=test@example.com",
        "SHOW_TERMINAL": "false"
      }
    }
  }
}
```

`PROJECT_ROOT` is the folder with the app's `pubspec.yaml`. Put the `--dart-define` values your scenarios read through `${env.NAME}` in `PATROL_FLAGS`, with test values only: the configuration file is usually committed. patrol_mcp 0.2.1 and later need patrol_cli ^4.8.0, which needs patrol 4.9.0 or later; scenario_patrol needs patrol 4.10.0 or later, so any supported setup fits.

## A combined workflow

An agent with all three asked to "add a scenario: removing the last item empties the cart":

1. **Read the project.** With the scenario_patrol skill, the agent reads `scenario_patrol.yaml`, the identifier catalog and existing scenarios, and runs `dart run scenario_patrol steps` to see the steps, custom steps and presets it can use.
2. **Write the YAML.** It adds the scenario to `cart.yaml` in the scenario folder (`paths.scenarios` in `scenario_patrol.yaml`, `e2e/scenarios/` by default), using `given: cart_has_items` if that preset exists.
3. **Validate.** `dart run scenario_patrol validate`, then fix what it reports until it passes. No device is needed, so this loop takes seconds.
4. **Fill the gaps in Dart, if needed.** If no identifier, custom step or preset fits, the agent says what is missing. When the task allows changing the app or test code, it adds a `Key` and the catalog entry, or writes the custom step or preset with Patrol's `patrol-write-test` skill, and validates again.
5. **Generate.** `dart run scenario_patrol generate` writes `cart_test.dart` in the output folder (`paths.output`, `patrol_test/generated/` by default).
6. **Run it.** The agent calls patrol_mcp's `run` with the generated file. Use `devices` first to pick one when several are attached. While a session is running, `run` with the same file hot-restarts it on the same device and ignores a new `device`, and `run` with a different file is refused: call `quit` first to switch devices or files.
7. **Investigate a failure.** `status` shows the output. Each step in the generated test has a comment with its YAML line (`// cart.yaml:14  tap: remove_button`), so the agent maps the failing line back to the scenario. `screenshot` and `native-tree` show the device as it is when they are called, not necessarily at the moment of the failure: the scenario's `teardown` runs after a failed step and may have changed the screen. They are most useful to see what is on the screen now, for example an OS screen such as a permission dialog that the test left open.
8. **Fix the YAML, not the generated test.** The agent changes the scenario (a selector that matched two elements, `see` on a text field where `seeText` was needed, a missing `scrollTo`), validates, generates and runs again. Running the same file again is a hot restart of the app already on the device, not a new install, so permissions it was granted and data it saved stay: a scenario that expects a permission dialog or a first-launch screen can then fail. To start clean, `quit`, uninstall the app or clear its data on the device (on Android, `adb shell pm clear <package>`), and `run` again. If the app itself behaves differently from the scenario, it reports that instead of changing the scenario to match.
9. **Finish.** `quit` ends the session. If generated files are committed in the project (`commit.tests: true`), the agent commits them with the YAML.

The same steps work for a person: write YAML with editor completion, `validate`, and ask the agent to run the scenario and explain a failure.

## Limits

- patrol_mcp runs tests in a `patrol develop` session on a local device or emulator. It is meant for writing and debugging; in CI, keep running `patrol test`.
- `run` takes a test file, so it runs every scenario of a feature file. To try one scenario, run the file and read its result, or `skip` the others temporarily and remove `skip` afterwards. Run `generate` after adding `skip` and again after removing it: the generated test changes only then.
- patrol_mcp has no tool for reading Flutter's widget tree; `native-tree` shows the native UI. To find an element in the app, the agent reads `lib/` and the identifier catalog.
- The scenario_patrol skill describes the version it ships with. After an upgrade, reinstall it; `dart run scenario_patrol steps` and validation always reflect the installed version.
