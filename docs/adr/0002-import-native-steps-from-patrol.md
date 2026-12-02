# 0002. Native steps are imported from the resolved patrol package

- Status: Accepted
- Date: 2026-12-02

## Context

Patrol's native API (`$.platform`) is large and keeps growing. As of patrol 4.12.0, `$.platform.mobile` has about 40 methods covering notifications, device settings, permissions, camera and location, and releases keep adding more (`stopMockLocation` in 4.4, `sendKeyboardEnter` in 4.7, `$.platform.macos` and `setFoldPosture` in 4.11). The early draft mapped each method to a YAML step by hand.

A hand-written mapping means the generator must change for every Patrol release, coverage lags behind Patrol, and whether a step exists in the user's Patrol version has to be tracked separately.

## Decision

- At generation time, read the source of the patrol package that the user's project resolved, using `package:analyzer`
- Public methods of `MobileAutomator`, `AndroidAutomator` and `IOSAutomator` whose parameters can be passed from YAML (`String`, `int`, `double`, `bool`, `Duration`, selectors) become steps, called through `platform:`:
  ```yaml
  - platform: enableWifi
  - platform: { tapOnNotificationByIndex: 0 }
  ```
- Step and argument names are the Dart method and parameter names. A method with one positional parameter takes its value directly. Descriptions come from Dart doc comments
- The generator keeps short aliases only for steps that are long to write or that bundle several calls in a runtime helper: `permission`, `nativeTap`, `nativeEnterText`, `openUrl`, `pressHome`, `pressBack`. Aliases that wrap a single method keep that method's name
- Unknown methods, platform-specific methods used in a scenario whose `platforms` do not match, and methods missing from the resolved version are validation errors

## Consequences

- Every native capability of the installed Patrol version is available without generator changes
- Version checks come for free: the available steps are exactly those in the resolved version (see [0006](0006-supported-patrol-versions.md))
- JSON Schema completion lists native steps with Patrol's own doc comments, which are in English; Japanese descriptions are bundled only for commonly used steps
- The generator depends on the shape of Patrol's source (class names, method signatures). Compatibility tests across supported versions must catch changes there

## Alternatives considered

- **Hand-written mapping table.** Full control over names and Japanese descriptions, but permanently behind Patrol and costly to maintain.
- **A generic call step with no validation (`native: { method: ..., args: ... }`).** Covers everything, but typos and wrong arguments surface only at run time, which defeats validation for non-engineers.
