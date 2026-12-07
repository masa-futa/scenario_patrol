import 'package:patrol/patrol.dart';

/// Platforms that scenarios can target with `platforms:`.
enum ScenarioPlatform { android, ios, web, macos }

/// The platform the test run targets.
///
/// Uses Patrol's [patrolTargetPlatform] rather than `defaultTargetPlatform`
/// or `dart:io`'s `Platform`. Build-time test discovery registers tests once
/// on the host to build the manifest, and those getters would describe the
/// host there (`defaultTargetPlatform` is always android under
/// `flutter test`). A `skip:` that disagreed between the host and the device
/// would keep a test from ever running.
///
/// Matched by name (`iOS` → `ios`) rather than with an exhaustive switch, so
/// that a platform added to [PatrolTargetPlatform] in a later Patrol version
/// does not break compilation across the supported range.
ScenarioPlatform currentScenarioPlatform() {
  final name = patrolTargetPlatform.name.toLowerCase();
  for (final platform in ScenarioPlatform.values) {
    if (platform.name == name) return platform;
  }
  throw UnsupportedError('scenario_patrol does not support $name');
}

/// Whether the target platform shows OS permission dialogs that the
/// `permission` step answers (Android and iOS).
bool hasPermissionDialogs() =>
    isOnPlatform({ScenarioPlatform.android, ScenarioPlatform.ios});

/// Whether the test run targets one of [platforms].
///
/// Generated code passes the result to `patrolTest(skip: ...)`.
bool isOnPlatform(Set<ScenarioPlatform> platforms) =>
    platforms.contains(currentScenarioPlatform());

/// Runs the branch for the platform the test run targets, and nothing on a
/// platform without one.
///
/// Generated for the `onPlatform` step. Uses [currentScenarioPlatform], so
/// it follows the target device on web too, where `defaultTargetPlatform`
/// reports the host OS and `dart:io`'s `Platform` is unavailable.
Future<void> onPlatform({
  Future<void> Function()? android,
  Future<void> Function()? ios,
  Future<void> Function()? web,
  Future<void> Function()? macos,
}) async {
  final branch = switch (currentScenarioPlatform()) {
    ScenarioPlatform.android => android,
    ScenarioPlatform.ios => ios,
    ScenarioPlatform.web => web,
    ScenarioPlatform.macos => macos,
  };
  await branch?.call();
}
