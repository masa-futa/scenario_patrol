import 'dart:io';

import 'package:scenario_patrol_generator/src/cli/cli.dart';

Future<void> main(List<String> args) async {
  exitCode = await runCli(args);
}
