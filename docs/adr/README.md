# Architecture decision records

Each record captures one design decision: the context, the decision, why, and the alternatives we rejected. Records are not edited after acceptance; a later record supersedes an earlier one instead.

| No. | Decision | Status | Date |
| --- | --- | --- | --- |
| [0001](0001-align-step-names-with-patrol.md) | Step names follow Patrol's method names | Accepted | 2026-12-02 |
| [0002](0002-import-native-steps-from-patrol.md) | Native steps are imported from the resolved patrol package | Accepted | 2026-12-02 |
| [0003](0003-selector-short-form-by-shape.md) | The selector short form is resolved by the string's shape | Accepted | 2026-12-02 |
| [0004](0004-default-launch-function.md) | The default launch method is a launch function | Accepted | 2026-12-02 |
| [0005](0005-generated-files-commit-policy.md) | Projects choose whether to commit generated files; tests are not committed by default | Accepted | 2026-12-02 |
| [0006](0006-supported-patrol-versions.md) | Supported versions are patrol >=4.10.0 <6.0.0 and patrol_cli >=4.8.0 | Accepted | 2026-12-02 |
| [0007](0007-documentation-site.md) | The documentation site is built with VitePress from docs/ | Accepted | 2026-12-08 |
| [0008](0008-rename-wait-gone.md) | `waitGone` is renamed `waitUntilGone`, and `notSee` waits (amends 0001) | Accepted | 2026-12-08 |

New records use the next number and the same sections: Context, Decision, Consequences, Alternatives considered.
