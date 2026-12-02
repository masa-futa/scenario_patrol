# 0006. Supported versions are patrol >=4.10.0 <6.0.0 and patrol_cli >=4.8.0

- Status: Accepted
- Date: 2026-12-02

## Context

Facts as of 2026-12-02 (from the [patrol changelog](https://pub.dev/packages/patrol/changelog), the [compatibility table](https://github.com/leancodepl/patrol/blob/master/docs/documentation/compatibility-table.mdx) and pub.dev download data):

- Latest releases: patrol 4.12.0, patrol_finders 3.7.1, patrol_cli 4.10.0. patrol 5.0.0-dev.1 is in prerelease, with no stable date announced
- patrol 3.18.0 through 4.12.0 all require Flutter 3.32 / Dart 3.8. 5.0.0-dev.1 requires Flutter 3.44 / Dart 3.12
- `$.platform` arrived in 4.0.0. Failure screenshots on Android arrived in patrol 4.10.0 + patrol_cli 4.8.0, and the current build-time test discovery format (used for sharding) also starts there; patrol_cli 4.8.0+ rejects the older 4.9.0 format
- iOS native screenshots exist only in 5.0.0-dev.1. macOS support arrived in 4.11.0
- 5.0's main breaking change is removing the `$.native` APIs deprecated in 4.0
- Downloads in the week of 2026-11-29: 4.10–4.12 about 56%, 4.0–4.8 about 24%, 3.x about 9%, 5.x almost none

The early draft also had a `patrol.target` setting where users declared the Patrol API version.

## Decision

- Support patrol >=4.10.0 <6.0.0 with patrol_cli >=4.8.0
- Announce 5.0 support only after its stable release passes our compatibility tests
- Remove `patrol.target`. Read the resolved patrol version from `pubspec.lock`; the available steps come from that version's source ([0002](0002-import-native-steps-from-patrol.md))
- Steps unavailable in the resolved version are validation errors (for example macOS before 4.11, iOS screenshots before 5.0)
- `doctor` checks that patrol and patrol_cli are inside the supported range and compatible with each other
- Compatibility tests run on the lowest 4.10.x, the latest 4.x and 5.x (on a separate SDK)
- The generator package is pure Dart and requires Dart 3.8

## Consequences

- One consistent baseline: failure screenshots on Android and the current sharding format can be assumed
- Users on 4.0–4.8 (about a quarter of downloads) must upgrade Patrol to adopt the package
- Generated code only uses `$.platform`, so the same output is expected to work on 4.x and 5.x
- Users never configure a Patrol version by hand, and it cannot drift from what is installed

## Alternatives considered

- **patrol >=4.0.0.** Widest reach, but adds branches for the old discovery format and missing features, and multiplies the compatibility test matrix.
- **patrol >=4.12.0 only.** Simplest, but covered only about 6% of downloads at the time.
- **Keep `patrol.target`.** Explicit, but duplicates information already in `pubspec.lock` and can drift from it.
