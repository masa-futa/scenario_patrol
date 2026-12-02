# scenario_patrol_generator

The generator behind [scenario_patrol](https://github.com/masa-futa/scenario_patrol): it parses YAML scenarios, validates them (every error, with file, line and a suggested fix) and writes [Patrol](https://patrol.leancode.co/) tests.

It is pure Dart and does not depend on Flutter. Apps normally depend on `scenario_patrol`, which pulls this package in and provides the `dart run scenario_patrol` command.

## Pipeline

1. **Parse**: YAML to a syntax tree that keeps source spans (`lib/src/parser/`)
2. **Resolve**: variables, identifiers, custom steps and the launch function (`lib/src/resolver/`, `lib/src/steps/`)
3. **Validate**: report every problem at once (`lib/src/validator/`)
4. **Emit**: Dart per step, formatted with `dart_style` (`lib/src/emitter/`)

If validation finds any error, nothing is written.

## Tests

```bash
dart test                      # unit, snapshot and error-message tests
UPDATE_GOLDENS=1 dart test     # rewrite expected files after an intended change
```
