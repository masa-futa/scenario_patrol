## Unreleased

- Generated groups call `setUp(ignoreSemanticsEnabledChanges)`, closing a race that occasionally failed the first test on Android.
- Add the steps `longPress`, `clear`, `swipe`, `pullToRefresh`, `seeCount`, `seeText`, `waitUntilExists`, `waitGone`, `pump`, `screenshot` and `log`.
- Warn when `screenshot` is used in a scenario whose `platforms` name iOS or macOS (Patrol 4.x skips it there).

## 0.1.0-dev.1

- Initial development version: v0.1 steps, identifier catalog, launch function, custom steps, `init` / `generate` / `validate`, Japanese messages.
