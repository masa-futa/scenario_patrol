# 0003. The selector short form is resolved by the string's shape

- Status: Accepted
- Date: 2026-12-02

## Context

Most steps take an element. Non-engineers should be able to write a single string (`tap: login_submit`, `tap: Log in`) instead of a map. A single string can mean an identifier (a Flutter `Key` from the catalog) or visible text, so the generator has to decide which.

The early draft decided by catalog lookup: if the string is in the identifier catalog it is a Key, otherwise visible text. That rule has two problems:

- A typo in an identifier (`tap: login_sumbit`) is not in the catalog, so it silently becomes a text selector. Validation passes and the test fails at run time with "element not found", which is hard for non-engineers to diagnose
- Adding an identifier to the catalog can change the meaning of an existing scenario whose text happens to match it

## Decision

The shape of the string alone decides:

- A string matching `^[a-z][a-z0-9_]*$` (lowercase snake_case) is an identifier. If it is not in the catalog, validation fails and suggests close matches
- Any other string (uppercase letters, spaces, non-ASCII text, ...) is visible text
- Visible text that looks like snake_case (`ok`, `next`) must be written explicitly as `{ text: ok }`; validation explains this when it finds such a string missing from the catalog
- Native elements have no catalog, so their short form is always visible text

## Consequences

- Identifier typos always fail validation, with a "did you mean" suggestion
- The meaning of a scenario never depends on the catalog's contents, so adding identifiers is always safe and needs no extra review
- Apps with Japanese UI rarely notice the rule. Apps with English UI need `{ text: ... }` for single lowercase words
- Identifiers must be lowercase snake_case, which the catalog already requires

## Alternatives considered

- **Catalog lookup (the early draft).** Easiest to write, but typos surface only at run time and catalog changes can silently change scenarios.
- **Short form is always an identifier.** Safe, but non-engineers would need the map form every time they target text, which is their most natural way to describe a screen.
- **Short form is always text.** Natural for non-engineers, but pushes scenarios toward locale-dependent, brittle selectors, against the policy of preferring Keys.
- **A prefix sigil for identifiers (for example `#login_submit`).** Mirrors Patrol's `$(#key)`, but `#` starts a YAML comment unless quoted, and other sigils are reserved in YAML.
