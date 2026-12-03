## Unreleased

- `expectText` takes `secret:` and leaves both texts out of its failure message when it is set or the field is obscured; with `secret:`, Patrol does not log the wait and a timeout leaves the target out too. These messages no longer print the matched widget, whose description includes a text field's contents.

## 0.2.0-dev.1

- Add `PermissionAnswer.allowOnce` and the `selectLocationPrecision` runtime helper.
- Add `ignoreSemanticsEnabledChanges`, which generated tests run in `setUp` so that Android turning on accessibility mid-test no longer fails a test with "A SemanticsHandle was active at the end of the test".
- Add the runtime helpers `swipeOn`, `pullToRefreshOn`, `waitUntilGone` and `expectText`, used by the new v0.2 steps.

## 0.1.0-dev.1

- Initial development version: v0.1 steps, identifier catalog, launch function, custom steps, `init` / `generate` / `validate`, Japanese messages.
