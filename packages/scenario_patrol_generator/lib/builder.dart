/// The build_runner Builder: `dart run build_runner build` or `watch`
/// writes the same tests and identifier constants as
/// `dart run scenario_patrol generate`.
///
/// It is not applied on its own; enable it in the project's `build.yaml`
/// (see the README).
library;

import 'dart:io';

import 'package:build/build.dart';

import 'src/builder/scenario_builder.dart';

export 'src/builder/scenario_builder.dart' show ScenarioPatrolBuilder;

/// The factory build.yaml names. build_runner runs builders in the root
/// package's directory, which is where `scenario_patrol.yaml` is.
Builder scenarioPatrolBuilder(BuilderOptions options) =>
    ScenarioPatrolBuilder(root: Directory.current.path);
