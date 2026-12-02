# 0001. Step names follow Patrol's method names, not Maestro's

- Status: Accepted
- Date: 2026-12-02

## Context

Scenario YAML needs names for its steps. Two existing vocabularies were candidates: Patrol's own API (`tap`, `enterText`, `waitUntilVisible`, ...) and Maestro's YAML commands (`tapOn`, `inputText`, `assertVisible`, `runFlow`, ...). The early draft used names of its own (`input`, `waitFor`, `settle`).

Engineers review the generated Dart and debug failures in it. Non-engineers write the YAML with editor completion.

## Decision

- Flutter actions use Patrol's method names as their official names: `tap`, `longPress`, `enterText`, `scrollTo`, `waitUntilVisible`, `waitUntilExists`, `pumpAndSettle`, `pump`
- Steps that have no Patrol equivalent get our own names and are marked as such in the step catalog: `launch`, `clear`, `swipe`, `pullToRefresh`, `waitGone`
- Assertions are not a Patrol concept, so they get our own names: `see`, `notSee`, `seeCount`, `seeText`
- Each step accepts the named parameters of the Patrol method it maps to, under the same names (`settlePolicy`, `visibleTimeout`, ...)
- Steps that take arguments always put the element under `target` (`enterText: { target: login_email, text: ... }`)

## Consequences

- An engineer can map each YAML step to one line of generated code without a lookup table
- Patrol's documentation applies directly to step behavior and parameters
- Non-engineers see names such as `waitUntilVisible`, which are longer than Maestro's. Usability docs mitigate this by teaching non-engineers only `see`, `tap`, `enterText`, `scrollTo` and a few others
- `target` avoids a clash between the selector key `text` (find by visible text) and the `text` to type

## Alternatives considered

- **Maestro's names.** People who know Maestro could write scenarios without learning anything new, and a Maestro migration tool would be mechanical. Rejected because Maestro drives the app from outside and waits for and finds elements differently; identical names with different behavior would mislead users.
- **Our own names (`input`, `waitFor`, `settle`).** Short and friendly, but they add a vocabulary that matches neither the generated code nor any existing tool.
- **Flattening selector keys into the step map (`input: { id: ..., text: ... }`).** Rejected because `text` would mean both "find by text" and "text to type".
