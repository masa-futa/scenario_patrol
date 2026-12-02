import 'dart:io';

import 'package:scenario_patrol_generator/scenario_patrol_generator.dart';

/// `dart run scenario_patrol <command>` forwards to the generator's CLI, so
/// apps can use the short name from the docs.
Future<void> main(List<String> args) async {
  exitCode = await runCli(args);
}
