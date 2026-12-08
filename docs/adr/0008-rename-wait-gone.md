# 0008. `waitGone` is renamed `waitUntilGone`, and `notSee` waits

- Status: Accepted
- Date: 2026-12-08
- Amends: [0001](0001-align-step-names-with-patrol.md), which lists `waitGone` among the steps with our own names

## Context

[ADR 0001](0001-align-step-names-with-patrol.md) names steps after Patrol's methods, and gives our own names to steps Patrol has no method for. `waitGone` was one of them. Before freezing the YAML spec for 1.0 ([#54](https://github.com/masa-futa/scenario_patrol/issues/54)), we looked at the waits and checks together:

- The other waits use Patrol's names, `waitUntilVisible` and `waitUntilExists`. `waitGone` alone had another shape, and its runtime helper was already called `waitUntilGone`
- `see` waits until an element appears, but `notSee` checked once, without waiting. The guide for scenario writers had to warn that `notSee` fails on an element that goes away after loading or saving, and to use `waitGone` there instead
- After 1.0, renaming a step needs a major version

## Decision

- `waitGone` is renamed `waitUntilGone`, with the same arguments. It is a wait for engineers, next to `waitUntilVisible` and `waitUntilExists`
- `notSee` waits until the element is gone, then asserts, failing after `timeout` (`existsTimeout` by default). It passes at once when nothing is found. `see` / `waitUntilVisible` and `notSee` / `waitUntilGone` are then the same pair: a check that waits, and a wait for engineers
- Validation answers `waitGone` with an error that names `waitUntilGone`, instead of the usual close-name suggestion, which does not reach it. Like every step, it is checked in scenarios and in the flows they include: a flow that no scenario includes is not resolved, and validation only warns that its steps are unchecked
- The rest of ADR 0001 stands: `waitUntilGone` is still our own name, since Patrol has no such method; it follows the shape of Patrol's names

## Consequences

- Scenarios, and flows that a scenario includes, that use `waitGone` fail validation until it is renamed; a `waitGone` in a flow nothing includes is found only once a scenario includes it. [Upgrading](../migration.md) says how
- A `notSee` that passed still passes. One that failed because the element was still there now passes if the element goes within `timeout` (one that disappears after 2 seconds used to fail at once); only an element that stays makes it fail, after `timeout`
- A `waitGone` right before a `notSee` of the same element is no longer needed; its `timeout`, if any, moves to the `notSee`

## Alternatives considered

- **Keep `waitGone`**: no migration, but the one wait whose name does not follow Patrol's would stay so for good after 1.0
- **Keep `waitGone` as an alias of `waitUntilGone`**: no error for existing files, but two names for one step in completion, the docs and the schema, forever
- **Make `notSee` wait and remove `waitGone`**: one step fewer, but engineers lose the plain wait that matches `waitUntilVisible`
