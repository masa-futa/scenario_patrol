import 'package:flutter/foundation.dart';

/// Platforms that scenarios can target with `platforms:`.
enum ScenarioPlatform { android, ios, web, macos }

/// The platform the test is running on.
///
/// Checks [kIsWeb] first, because [defaultTargetPlatform] reports the host
/// operating system on web.
ScenarioPlatform currentScenarioPlatform() {
  if (kIsWeb) return ScenarioPlatform.web;
  return switch (defaultTargetPlatform) {
    TargetPlatform.android => ScenarioPlatform.android,
    TargetPlatform.iOS => ScenarioPlatform.ios,
    TargetPlatform.macOS => ScenarioPlatform.macos,
    final other => throw UnsupportedError(
      'scenario_patrol does not support $other',
    ),
  };
}

/// Whether the test is running on one of [platforms].
bool isOnPlatform(Set<ScenarioPlatform> platforms) =>
    platforms.contains(currentScenarioPlatform());
