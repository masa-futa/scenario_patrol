import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

/// The longest file name the Android test orchestrator can create.
///
/// With `ANDROIDX_TEST_ORCHESTRATOR` (part of Patrol's Android setup), each
/// test's output goes to a file named after the test. A name over this
/// limit crashes the orchestrator, and the rest of the run is skipped
/// (#32).
const androidTestFileNameLimit = 255;

/// How long the names of generated tests are on Android.
///
/// Patrol names a test `<group> <feature> <scenario>`, where the group is the
/// test file's path relative to Patrol's `test_directory` (see
/// [patrolGroupName]). Android runs it as
/// `<package>.MainActivityTest#runDartTest[<name>]`, and the orchestrator
/// writes that plus `.txt`.
class AndroidTestNames {
  AndroidTestNames({required this.testDirectory, required this.package});

  /// Reads `patrol: test_directory` and `patrol: android: package_name`
  /// from the project's pubspec.yaml. Without them, Patrol's default test
  /// directory and a package name of typical length are assumed.
  factory AndroidTestNames.forProject(String root) {
    String? testDirectory;
    String? package;
    try {
      final yaml = loadYaml(
        File(p.join(root, 'pubspec.yaml')).readAsStringSync(),
      );
      if (yaml case {'patrol': final Map<Object?, Object?> patrol}) {
        if (patrol['test_directory'] case final String dir) {
          testDirectory = dir;
        }
        if (patrol case {'android': {'package_name': final String name}}) {
          package = name;
        }
      }
    } on Exception {
      // No readable pubspec: use the defaults.
    }
    return AndroidTestNames(
      testDirectory: testDirectory ?? 'patrol_test',
      package: package ?? _typicalPackage,
    );
  }

  /// Stands in for an unknown package name (`com.example.my_app` is 18).
  static const _typicalPackage = 'com.example.app_name';

  /// Patrol's test directory, relative to the project root.
  final String testDirectory;

  /// The app's Android package, which `MainActivityTest` lives in.
  final String package;

  /// The length in bytes of the orchestrator's file name for a scenario
  /// in the generated test file [testPath] (relative to the project root).
  int fileNameBytes(String testPath, String feature, String scenario) {
    final name =
        '${patrolGroupName(testDirectory, testPath)} $feature $scenario';
    return utf8
        .encode('$package.MainActivityTest#runDartTest[$name].txt')
        .length;
  }
}

/// The group Patrol gives the tests of [testPath], as patrol_cli's test
/// bundler does: the path relative to [testDirectory] without `.dart`, with
/// `/` as `.` and other characters that are not allowed in a Dart
/// identifier as `_`.
String patrolGroupName(String testDirectory, String testPath) {
  var name = p.posix.relative(testPath, from: p.posix.normalize(testDirectory));
  if (name.endsWith('.dart')) name = name.substring(0, name.length - 5);
  while (name.startsWith('../')) {
    name = name.substring(3);
  }
  name = name.replaceAll('/', '__').replaceAll(RegExp('[^a-zA-Z0-9_]'), '_');
  if (name.isNotEmpty && RegExp('[0-9]').hasMatch(name[0])) name = '_$name';
  return name.replaceAll('__', '.');
}
