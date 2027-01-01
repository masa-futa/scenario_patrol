# scenario_patrol_generator

The generator behind [scenario_patrol](https://github.com/masa-futa/scenario_patrol): it parses YAML scenarios, validates them (every error, with file, line and a suggested fix) and writes [Patrol](https://patrol.leancode.co/) tests.

It is pure Dart and does not depend on Flutter. Apps do not add it themselves:

| Package | What it is | Add it to your app |
| --- | --- | --- |
| [scenario_patrol](https://pub.dev/packages/scenario_patrol) | Runtime helpers, annotations and the `dart run scenario_patrol` command | Yes, in `dev_dependencies` |
| [scenario_patrol_generator](https://pub.dev/packages/scenario_patrol_generator) | Reads, validates and turns YAML scenarios into Patrol tests | No: `scenario_patrol` depends on the exact matching version |

See the [scenario_patrol example](https://pub.dev/packages/scenario_patrol/example) for how scenarios look. The [documentation site](https://masa-futa.github.io/scenario_patrol/) has the guides and a [step reference](https://masa-futa.github.io/scenario_patrol/reference/steps) generated from this package's step catalog.

## Pipeline

1. **Parse**: YAML to a syntax tree that keeps source spans (`lib/src/parser/`)
2. **Resolve**: variables, identifiers, custom steps and the launch function (`lib/src/scenario_resolver.dart`, `lib/src/resolver/`, `lib/src/steps/`)
3. **Validate**: report every problem at once (`lib/src/validator/`)
4. **Emit**: Dart per step, formatted with `dart_style` (`lib/src/emitter/`)

If validation finds any error, nothing is written.

`generate --watch` runs the pipeline again after each change, and the build_runner Builder in `package:scenario_patrol_generator/builder.dart` runs it from `dart run build_runner build`; see [Generating on save, or with build_runner](https://github.com/masa-futa/scenario_patrol#generating-on-save-or-with-build_runner).

## Tests

```bash
dart test                      # unit, snapshot and error-message tests
UPDATE_GOLDENS=1 dart test     # rewrite expected files after an intended change
```
