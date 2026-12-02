/// Generates Patrol E2E tests from YAML scenarios.
///
/// Most users run the CLI: `dart run scenario_patrol generate`.
library;

export 'src/cli/cli.dart' show runCli;
export 'src/generator.dart' show GenerationResult, runPipeline;
export 'src/validator/diagnostic.dart'
    show Diagnostic, Diagnostics, Severity, formatDiagnostic;
