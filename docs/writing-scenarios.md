# Writing scenarios

This guide is for the people who write scenarios: what goes in a scenario file, how to point at things on the screen, which step to use for what you want to do, and what to ask an engineer for. It covers what you can write in the current version (`0.2.0-dev`). [The design document](design.md) has the full specification.

- [How you work](#how-you-work)
- [A scenario file](#a-scenario-file)
- [Pointing at an element](#pointing-at-an-element)
- [Steps by what you want to do](#steps-by-what-you-want-to-do)
- [Values: text, numbers, durations, variables](#values-text-numbers-durations-variables)
- [Common mistakes](#common-mistakes)
- [What to ask an engineer for](#what-to-ask-an-engineer-for)

## How you work

1. Write or edit a file in the scenario folder: any `.yaml` file there, also in subfolders. It is `e2e/scenarios/` unless `paths.scenarios` in `scenario_patrol.yaml` names another folder; files elsewhere are not read.
2. Check it:

   ```bash
   dart run scenario_patrol validate
   ```

   Every mistake is listed with its file, line and a suggested fix. Nothing is generated until there are none.
3. Generate the tests and run them on a device or emulator (or let CI do it when you open a pull request):

   ```bash
   dart run scenario_patrol test                           # every scenario
   dart run scenario_patrol test e2e/scenarios/login.yaml  # only this file (or a folder)
   ```

   `test` checks the files first and runs nothing while there are mistakes. It needs Patrol's command-line tool (`patrol`); ask an engineer to set it up if it says `patrol` was not found. Options for Patrol, such as `--dart-define=EMAIL=...` or `--tags smoke`, go after the file names. `dart run scenario_patrol generate` only writes the tests, without running them.

   While you edit, `dart run scenario_patrol generate --watch` in a terminal generates again every time you save, and prints any mistakes; the tests from the last good save stay until you fix them. Stop it with Ctrl+C.

In VS Code with the [YAML extension by Red Hat](https://marketplace.visualstudio.com/items?itemName=redhat.vscode-yaml), the editor suggests steps, identifiers and custom steps as you type, and underlines mistakes. Each suggestion shows a short description. `dart run scenario_patrol steps` prints the same list in the terminal.

If you work with an AI coding agent, install the skill that ships with scenario_patrol so the agent follows this guide too, and connect Patrol's MCP server so it can run the tests and look at the screen: see [Using scenario_patrol with AI agents and patrol_mcp](patrol-mcp.md).

## A scenario file

```yaml
feature: Login                    # what this file is about
platforms: [android, ios]         # optional: where these scenarios run

background:                       # optional: steps at the start of every scenario
  - launch

scenarios:
  - name: logs in with a valid account
    steps:
      - enterText:
          target: login_email
          text: "${env.EMAIL}"
      - enterText:
          target: login_password
          text: "${env.PASSWORD}"
      - tap: login_submit
      - see: Welcome

  - name: shows an error for a wrong password
    steps:
      - enterText:
          target: login_email
          text: user@example.com
      - enterText:
          target: login_password
          text: wrong
      - tap: login_submit
      - see: Incorrect password
```

A file is a `feature` with a list of `scenarios`. Each scenario becomes one test and starts the app with `launch`. Write each one so that it works on its own, without relying on what another scenario did. A step is one line: the step's name, a colon and its value (`tap: login_submit`). A step without a value is its name alone (`launch`).

### File keys

| Key | Required | Meaning |
| --- | --- | --- |
| `feature` | yes | The name of the file's group of tests. Shown in test reports |
| `scenarios` | yes | The scenarios |
| `background` | | Steps that run at the start of every scenario in the file, before its own steps. Usually `launch` and anything every scenario does first |
| `given` | | Presets to start every scenario from (see [Start from a prepared state](#start-from-a-prepared-state)) |
| `teardown` | | Steps that run at the end of every scenario, also when it fails. Use it to undo device settings (see [Device settings](../README.md#device-settings)) |
| `platforms` | | `android`, `ios`, `web`, `macos`. The scenarios run only there and are skipped elsewhere. Without it, they run everywhere |
| `tags` | | Labels such as `[smoke]`. Run only some tests with `dart run scenario_patrol test --tags smoke` |
| `vars` | | Names for values you use several times in the file (see [Variables](#variables)) |
| `config` | | Waiting times for this file, such as `visibleTimeout: 20s` (see [Waiting](#waiting)) |
| `app` | | Values passed to the launch function for every scenario in the file (see [Start the app differently](#start-the-app-differently)) |

### Scenario keys

| Key | Required | Meaning |
| --- | --- | --- |
| `name` | yes | What the scenario checks, as a sentence. Give each scenario in a file a different name, so test reports tell them apart. Keep `feature` and `name` short enough together: Android cannot run a test whose name is too long (see [Common mistakes](#common-mistakes)) |
| `steps` | yes | The steps |
| `platforms` | | Replaces the file's `platforms` for this scenario |
| `tags` | | Added to the file's `tags` |
| `skip` | | `true`, or the reason as text (`skip: waiting for the new login screen`). The scenario is not run |
| `given` | | Presets for this scenario, applied after the file's |
| `examples` | | Rows of values; the scenario runs once per row (see [Run one scenario with several sets of values](#run-one-scenario-with-several-sets-of-values)) |
| `app` | | Values passed to the launch function for this scenario; they replace the file's values of the same name |

### Start from a prepared state

Signing in or creating data through the screens at the start of every scenario makes scenarios long, slow and fragile. Instead, an engineer can write a *preset* that sets up the state before the app starts, and a scenario names it with `given`:

```yaml
feature: Cart
given: signed_in              # every scenario in this file starts signed in

background:
  - launch

scenarios:
  - name: shows the items in the cart
    given: [cart_has_items]   # this one also starts with items in the cart
    steps:
      - see: Limited set
```

Presets run before anything else in the scenario: the file's `given`, then the scenario's, then `background` and the steps. The editor and `dart run scenario_patrol steps` list the presets of your project with what each one does. Ask an engineer when you need one that is not there.

### Run one scenario with several sets of values

When the same steps should be checked with different values, such as each kind of wrong input on a form, write the values as rows under `examples` instead of copying the scenario. Each row becomes its own test, and `${example.column}` puts in that row's value:

```yaml
feature: Login
scenarios:
  - name: "shows an error for ${example.case}"
    examples:
      - { case: an empty email, email: "", message: Enter your email }
      - { case: an invalid email, email: abc, message: Enter a valid email }
    steps:
      - launch
      - enterText: { target: login_email, text: "${example.email}" }
      - tap: login_submit
      - see: "${example.message}"
```

This makes two tests, "shows an error for an empty email" and "shows an error for an invalid email". A few rules:

- Each row's test needs its own name, so put a column that differs per row in `name`, as `${example.case}` does here. Validation reports rows that give the same name.
- Every row needs every column the scenario uses. A row that is missing one is reported at the place that uses it.
- Values are text or numbers, used as written: they cannot contain `${...}`, so write `${env.NAME}` in the steps, not in a row. Write an empty value as `""`.
- `${example.column}` works in `name`, `steps` and `app.args` of a scenario with `examples`, not in `background`, `teardown` or other scenarios.

### Start the app differently

`launch` starts the app the same way in every scenario. When one scenario needs it started differently, such as against another backend, with a feature switched on, or without network, an engineer can make the launch function (`patrol_test/launch.dart`) read values that the scenario passes with `app.args`:

```yaml
feature: Checkout
app:
  args: { flavor: staging }   # every scenario in this file

background:
  - launch

scenarios:
  - name: pays with a saved card
    steps:
      - tap: checkout

  - name: shows an error when offline
    app:
      args: { offline: true } # this one also starts offline
    steps:
      - tap: checkout
      - see: You are offline
```

A scenario's values are added to the file's, and replace the file's values of the same name. Values can be text, numbers or `true` / `false`, and can use variables and `${env.NAME}`. Which names mean something is up to the launch function: ask an engineer which ones your project reads. How the app is launched (`app.launch`) and its language (`app.locale`) are set for the whole project in `scenario_patrol.yaml` and cannot be changed in a scenario file.

## Pointing at an element

Most steps act on an element on the screen: a button, a text field, a line of text. You can point at it in two ways.

### By identifier

An identifier is a name an engineer gives an element in the app, listed with a description in `e2e/test_ids.yaml`:

```yaml
auth:
  login_email: Email field on the login screen
  login_submit: Login button
```

```yaml
- tap: login_submit
```

An identifier keeps working when the wording or language of the screen changes, and it tells similar elements apart. Text fields usually need one. If an element you need has none, ask an engineer to add it (see [What to ask an engineer for](#what-to-ask-an-engineer-for)).

`dart run scenario_patrol ids` lists the identifiers with their descriptions. An identifier in `test_ids.yaml` only works once the element in the app has it as its key; `dart run scenario_patrol ids --check` warns about identifiers that no element in the app has yet, and says which scenarios use them.

### By visible text

```yaml
- tap: Log in
- see: Welcome back!
- tap: ログイン
```

Visible text is text the screen shows: what was typed into a text field is not searched. To type into a field or check what it holds, give it an identifier.

A text that wraps onto several lines on the screen, or has a word in bold or another style, is still one text: write it whole, on one line, as you would read it. If a short form does not find it, the app may show it as separate pieces; `textContains` with a part of it usually does.

### How the short form is read

When you write a single string, its shape decides which it is:

- **lowercase letters, digits and `_` only, starting with a letter** (`login_submit`, `ok`, `next`) → an identifier. If it is not in `test_ids.yaml`, validation reports it.
- **anything else** (an uppercase letter, a space, a symbol, non-English text) → visible text.

So a button labelled `ok` or `next` (all lowercase, one word) has to be written as text explicitly:

```yaml
- tap: { text: ok }
```

### The detailed form

| Key | Finds | Example |
| --- | --- | --- |
| `id` | The element with this identifier | `{ id: login_submit }` |
| `text` | Text that is exactly this | `{ text: ok }` |
| `textContains` | Text that contains this | `{ textContains: items in your cart }` |
| `type` | The widget of exactly this class, not of a subclass (for engineers) | `{ type: ElevatedButton }` |
| `within` | ... inside another element | `{ text: Delete, within: { id: cart_item } }` |
| `containing` | The element that contains another element | `{ id: cart_item, containing: Limited set }` |
| `index` | Which one, when several match (counting from 0) | `{ text: Delete, index: 1 }` is the second one |

Start with exactly one of `id`, `text`, `textContains` and `type`, then add the others as needed:

```yaml
# The "Delete" button in the card that shows "Limited set"
- tap:
    text: Delete
    within:
      id: cart_item
      containing: Limited set
```

`type` names a widget class, such as `ElevatedButton` or a widget of the app, and is meant for engineers who know the app's code. It finds widgets of exactly that class: if `B` extends `A`, `type: A` does not find a `B`, so name the class the screen actually builds. If you do not, use identifiers and visible text: they describe what the user sees, and keep working when an engineer changes how a screen is built. Validation checks the name against Flutter's widgets and the classes in the app's `lib/` folder, and suggests the right spelling.

### OS screens

Permission dialogs, the system settings, web pages inside the app and other apps are not part of the app's own screens. Steps that start with `native` act on them, and their short form is always visible text:

```yaml
- nativeTap: Allow            # the button that shows "Allow"
- nativeTap: { id: com.example:id/agree }   # an Android resource ID or an iOS identifier
```

## Steps by what you want to do

Each step below shows the short way to write it. Steps that act on an element take it as the value (`tap: login_submit`); steps that need more than one thing take a map with `target` for the element (`enterText: { target: ..., text: ... }`).

### Start the app

| Step | Use it to | Example |
| --- | --- | --- |
| `launch` | Start the app. Every scenario needs it once, usually in `background` | `- launch` |

### Touch and type

| Step | Use it to | Example |
| --- | --- | --- |
| `tap` | Tap an element. Waits until it is visible first | `- tap: login_submit` |
| `longPress` | Press and hold | `- longPress: photo_tile` |
| `enterText` | Type into a text field. It replaces what is there. Add `hideKeyboard: true` to close the keyboard afterwards | see below |
| `clear` | Empty a text field | `- clear: search_field` |
| `scrollTo` | Scroll until an element is on the screen, for example before tapping something far down a list | `- scrollTo: terms_checkbox` |
| `swipe` | Swipe on an element. The finger starts at the element's center; `direction` is the way it moves (`up`, `down`, `left`, `right`), and `distance` how far, 300 by default, in the app's logical pixels (a phone screen is roughly 700 to 900 tall) | see below |
| `pullToRefresh` | Pull a list down to refresh it | `- pullToRefresh: news_list` |

```yaml
- enterText:
    target: search_field
    text: coffee beans
- swipe:
    target: { text: Message from Alice }
    direction: left
```

### Check what is on the screen

| Step | Use it to | Waits? | Example |
| --- | --- | --- | --- |
| `see` | Check that something is visible. **The usual way to check a result** | Yes, until it appears | `- see: Order placed` |
| `notSee` | Check that something is not on the screen **now** | No | `- notSee: Error` |
| `waitGone` | Wait until something disappears, such as a loading indicator or a closed dialog. Fails if it is still there after the waiting time | Yes, until it is gone | `- waitGone: Loading` |
| `seeText` | Check the exact text an element shows, such as the value in a field or a total | Until the element appears, then reads its text once | see below |
| `seeCount` | Check how many elements match **now** | No | see below |
| `seeEnabled` | Check that a button, switch or field can be used | Yes, until it appears and can be used | `- seeEnabled: reset_button` |
| `seeDisabled` | Check that a button, switch or field cannot be used: it is greyed out | Yes, until it appears and is greyed out | `- seeDisabled: reset_button` |

```yaml
- seeText:
    target: cart_total
    text: "¥1,200"
- seeCount:
    target: cart_item
    count: 3
```

`seeEnabled` and `seeDisabled` check whether an element can be used, such as a "Reset to default" button that is greyed out until you change a setting:

```yaml
- seeDisabled: reset_button
- tap: dark_mode_switch
- seeEnabled: reset_button
```

They read what the app tells screen readers, which Flutter's buttons, switches, checkboxes, list items and text fields always do. You can point at the element by its identifier or by the text of its label (`seeDisabled: Reset to default`). If the step says the element "has no enabled or disabled state", it is a custom widget that does not say; ask an engineer to add it (`Semantics(enabled: ...)` in the app). They wait like `see`, so a button that becomes usable a moment later (after a check with the server) passes once it does; if it never does, the step fails after the waiting time.

`see` versus `seeText`: `see: ¥1,200` passes if that text is anywhere on the screen. `seeText` checks that a particular element shows it, which matters when the same text could appear in several places, or when the element is a text field. `seeText` does not wait for the text to change: if the element is already there and its text updates a moment later (a total being recalculated), wait for the update first. When the new text appears nowhere else on the screen, `see` it before `seeText`. Otherwise `see` may find it elsewhere and pass too early: wait for a sign that the update has finished (`waitGone` on a loading indicator), or ask an engineer for a custom step that waits for that element.

### Go somewhere else

| Step | Use it to | Example |
| --- | --- | --- |
| `goBack` | Go back one screen, as the device's back action does: it closes what that action would close, such as the top screen, an open dialog, or a sheet that slid up over the screen and dimmed it. A panel that always stays at the bottom of the screen is not closed this way. Works on iOS and Android, with any back button. On the app's first screen, where the device would close the app, the scenario fails instead | `- goBack` |
| `pressHome` | Go to the device's home screen, leaving the app in the background | `- pressHome` |
| `pressBack` | Press Android's own back button. **Android only**: the scenario's `platforms` must be `[android]`. To go back inside the app, use `goBack` | `- pressBack` |
| `openUrl` | Open a link (a deep link into the app, or a web page) | `- openUrl: "myapp://orders/123"` |

### Answer the OS and act on OS screens

| Step | Use it to | Example |
| --- | --- | --- |
| `permission` | Answer a permission dialog: `allow`, `allowOnce`, `deny`, or `{ location: fine }` / `{ location: coarse }` to choose location precision. Does nothing if no dialog is shown, so it is safe to write where a dialog may or may not appear | `- permission: allow` |
| `nativeTap` | Tap something on an OS screen | `- nativeTap: Allow` |
| `nativeEnterText` | Type into a text field on an OS screen | see below |
| `platform` | Any other device action of Patrol: notifications, Wi-Fi, dark mode, location and more, and browser and macOS actions in a scenario for `[web]` or `[macos]` alone (cookies, keys, permissions, the menu bar, ...). The editor and `steps` list what your version has, with the platforms each works on | `- platform: enableDarkMode` |

```yaml
- nativeEnterText:
    target: Email
    text: user@example.com
- platform:
    setMockLocation:
      latitude: 35.68
      longitude: 139.76
```

In a scenario for the browser (`platforms: [web]`), an element of the page is written as on an OS screen: a plain value is visible text, and a map uses `role`, `label`, `placeholder`, `text`, `altText`, `title`, `testId` or `cssOrXpath`:

```yaml
- platform: { tap: { role: button, text: Log in } }
- platform: { pressKeyCombo: { keys: [Control, a] } }
```

A `platform` step that changes a device setting (Wi-Fi, airplane mode, dark mode, a mock location, ...) changes the device, not the app, and later tests on that device keep the change. Set it back in `teardown`. Validation warns only for settings that have an `enable` / `disable` pair, such as `disableWifi`; it cannot check the others, such as `setMockLocation` (set it back with `stopMockLocation`).

### Record

| Step | Use it to | Example |
| --- | --- | --- |
| `screenshot` | Take a screenshot. The value is added to the file name. With patrol 4 it works on Android, and on web from patrol 4.12. On iOS and macOS, and on web with patrol 4.10 or 4.11, it does nothing. Validation warns when the scenario's `platforms` names iOS or macOS (or web with those versions); without `platforms` it does not | `- screenshot: cart_before_checkout` |
| `log` | Write a line to the test log, to make a long scenario easier to follow | `- log: Cart is ready` |

Do not put passwords or other `${env...}` values in either: both write them out as they are.

### Repeat, branch and keep going

These steps hold other steps. The steps inside are written and checked like any others, and can be nested.

| Step | Use it to | Example |
| --- | --- | --- |
| `repeat` | Run the steps under `steps` a number of times (`times`, 1 or more) | see below |
| `ifVisible` | Run the steps under `then` if an element is visible **now**, else the steps under `else` (optional). It does not wait: an element still loading counts as not visible, so wait for the screen first (`see`, `waitGone`) | see below |
| `onPlatform` | Run different steps on each platform: `android`, `ios`, `web`, `macos`. On a platform without a key it does nothing | see below |
| `optional` | Run steps that are allowed to fail, such as closing a banner that only sometimes appears. If one fails, the rest of them are skipped, a line naming the step that failed (its file and line) and the error goes to the test log, and the scenario goes on | see below |

```yaml
- repeat:
    times: 3
    steps:
      - tap: next_page
- ifVisible:
    target: tutorial_skip
    then:
      - tap: tutorial_skip
    else:
      - log: No tutorial this time
- onPlatform:
    android:
      - pressBack
    ios:
      - goBack
- optional:
    - tap: close_banner
```

The steps under a key of `onPlatform` are checked as if `platforms` were that platform alone, so OS steps such as `nativeTap` can be used under `android` and `ios`, and Android-only steps such as `pressBack` under `android`, in a scenario that also runs on other platforms. A key for a platform the scenario's `platforms` leaves out gets a warning, since its steps never run.

Prefer a plain step where you can: a scenario that checks a fixed result is easier to trust than one that branches. `ifVisible` and `optional` are for things the test cannot control, such as a one-time tutorial or a promotion banner.

### Use a step an engineer wrote

| Step | Use it to | Example |
| --- | --- | --- |
| `step` | Run a custom step: something the built-in steps cannot do, or a sequence you repeat in many scenarios | see below |

```yaml
- step: clear_cart                 # without values
- step:
    name: add_to_cart
    product: Limited set
    quantity: 2
```

The editor and `steps` list the custom steps of your project with what they do and the values they take.

### Reuse steps from another file

When several scenarios repeat the same steps, such as logging in, write them once in a *flow* file under `e2e/flows/` (`paths.flows` in `scenario_patrol.yaml`) and run them with `include`. A flow file has a name, the names of the values it takes (`params`), and steps:

```yaml
# e2e/flows/sign_in.yaml
flow: sign_in
description: Signs in from the login screen     # optional, shown in completion
params: [email, password]
steps:
  - enterText: { target: login_email, text: "${email}" }
  - enterText: { target: login_password, text: "${password}" }
  - tap: login_submit
```

```yaml
# in a scenario
- include:
    flow: sign_in
    email: "${env.EMAIL}"
    password: "${env.PASSWORD}"
- include: open_cart               # a flow without params
```

- Every value in `params` must be given, as text. Inside the flow, `${email}` is the value the scenario gave
- A flow can use the `vars` of the file that includes it. If a param has the same name as one of those variables, the param wins and validation warns
- In a scenario with `examples`, pass a row's values to the flow as params (`email: "${example.email}"`); a flow cannot read `${example...}` itself
- A flow can include other flows, but not itself, directly or through others
- The steps in a flow are checked like any other steps, against the `platforms` of every scenario that includes it. A flow that no scenario includes is not checked; validation warns about it
- Keep flow files in the flow folder. Every YAML file under `paths.scenarios` is read as a scenario, except the files in `paths.flows` when that folder is inside it (for example `paths.flows: e2e/scenarios/flows`)
- `include` works inside `repeat`, `ifVisible`, `optional` and `onPlatform`, and a flow can use them too. Under an `onPlatform` key, the flow's steps are checked for that platform alone

The editor and `steps` list the flows of your project with their params. A flow is for steps you can write yourself; for something the steps cannot do, ask an engineer for a custom step.

### Waiting

You rarely need to wait yourself. `tap`, `see` and most other steps wait until their element is visible, and after an action they wait for the screen to stop moving. If something takes longer than the usual 10 seconds, give that step more time, or the whole file with `config`. The name of a step's waiting time depends on the step: checks and waits (`see`, `seeText`, `seeEnabled`, `seeDisabled`, `waitGone`) and `nativeTap` / `nativeEnterText` take `timeout`, and `tap`, `longPress`, `enterText` and `clear` take `visibleTimeout`, as in Patrol. The editor suggests the names each step takes:

```yaml
- see:
    target: Payment complete
    timeout: 30s
- tap:
    target: pay_button
    visibleTimeout: 30s
```

```yaml
config:
  visibleTimeout: 20s
```

There is no step that waits a fixed time: a fixed wait is either too short on a slow device or wastes time on a fast one. Wait for what you expect to happen instead (`see`, `waitGone`).

The steps `pumpAndSettle`, `pump`, `waitUntilVisible` and `waitUntilExists` are for engineers dealing with animations that never stop and similar cases. For checks, use `see`.

## Values: text, numbers, durations, variables

### Quoting

Most text can be written as it is. Put it in double quotes when it:

- contains `${...}`: `text: "${env.EMAIL}"`
- contains `: ` or ` #`, or starts with a symbol such as `*`, `&`, `!`, `[`, `{`, `@` or `` ` ``
- is `true`, `false` or `null`, which YAML reads as something other than text: `see: "true"`

Other text needs no quotes, including Japanese brackets and punctuation (`see: 「zzzz」に一致する Widget はありません`) and numbers, which are kept as written (`see: 1.50`, `swipe: { target: 1, direction: left }`).

Inside `{ }` on one line, commas separate values, so text with a comma needs quotes there. For steps with several values, prefer writing one value per line, as in the examples above. Inside double quotes, a backslash starts an escape: `"C:\temp"` contains a tab, not `\t`. Write `\\` for a backslash and `\"` for a double quote, or use single quotes, where a backslash is just a backslash (`'C:\temp'`) and a single quote is written twice (`'It''s done'`).

### Durations

`500ms`, `2s`, `1.5s`, `1m`.

### Variables

`vars` names values you use several times in a file, and `${name}` puts them in:

```yaml
feature: Cart
vars:
  product: Limited set

scenarios:
  - name: adds to the cart
    steps:
      - tap: "${product}"
      - see: "${product} was added to your cart"
```

In a scenario with `examples`, `${example.column}` puts in a value from the current row (see [Run one scenario with several sets of values](#run-one-scenario-with-several-sets-of-values)).

### Passwords and other secrets

Never write a password, token or other secret in a scenario file. Write `${env.NAME}`, and pass the value when the tests run (`patrol test --dart-define=NAME=...`, usually set up in CI by an engineer). If a value is not passed, the scenario fails at once and names the missing value. The [README](../README.md#secret-values) lists what each step does to keep these values out of logs and failure messages.

## Common mistakes

**Checking what was typed with `see`.** Visible text means what the screen shows, not what was typed into a text field, so `see: user@example.com` does not look inside the email field. To check a field's contents, use `seeText` with the field's identifier. (This also means that after typing `Padding` into a search field, `tap: Padding` taps the search result, not the field.)

**Checking that something has gone with `notSee`.** `notSee` checks the screen as it is at that moment. If the element goes away only after something finishes, such as loading or saving, the check runs too early and fails on some runs. When something should disappear because of what you just did, use `waitGone`, which waits for it.

**Two elements with the same text.** `tap: Delete` taps the first one. Narrow it down with `within`, `containing` or `index`, or ask for an identifier.

**An element far down the screen.** Steps wait for an element to be visible, but they do not scroll. Use `scrollTo` first.

**A lowercase one-word label.** `tap: ok` is read as the identifier `ok`. Write `tap: { text: ok }`.

**A long `feature` and scenario name.** On Android, a test's full name (the generated file's path, `feature` and the scenario name) becomes a file name, which can be at most 255 bytes. Japanese text takes 3 bytes per character, so a sentence-long `feature` plus a sentence-long name can go over. The test run then stops partway with only "Process crashed", and the scenarios after it are not run. Validation warns about a name that is too long; shorten the `feature` (it is repeated in every scenario's name) or the scenario name.

**A scenario that relies on an earlier one.** Each scenario starts the app again with `launch`, but what the app saved earlier (a login, settings, data) may still be there: whether it is cleared between scenarios depends on the project's setup and the platform. Do not rely on either. Put shared steps in `background`, and ask an engineer for a preset (`given`) that sets up the state a scenario needs.

**An Android-only step in a scenario for iOS too.** `pressBack` and some `platform` actions exist only on Android. Validation says which; set the scenario's `platforms`, or write the scenario differently for iOS. To go back a screen on both, use `goBack`.

## What to ask an engineer for

| You need | Ask for |
| --- | --- |
| A reliable way to point at an element: a text field, an icon without text, one of several similar elements | An identifier. The engineer adds it to `e2e/test_ids.yaml` and to the element in the app |
| Something the steps cannot do, or a sequence that is long or slow through the screens (adding test data) | A custom step, called with `step`. Steps you can write yourself and repeat in many scenarios can go in a [flow](#reuse-steps-from-another-file) instead |
| A scenario that needs a particular starting state, such as a signed-in user or data already in the app | A preset, named with `given` |
| A secret value in a scenario | An `${env...}` name, and the value passed in CI |
| A change to how the app starts in tests | A change to the launch function (`patrol_test/launch.dart`). For one scenario only, a value it reads from `app.args` |
| Help when `patrol test` does not start or cannot find the tests | A check of the setup with `dart run scenario_patrol doctor`, which lists what is missing in the project and how to fix it |
