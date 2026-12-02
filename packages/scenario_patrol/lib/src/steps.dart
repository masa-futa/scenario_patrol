import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

/// Waits until [finder] is visible, then asserts that it is.
///
/// Generated for the `see` step.
Future<void> expectVisible(PatrolFinder finder, {Duration? timeout}) async {
  await finder.waitUntilVisible(timeout: timeout);
  expect(finder.visible, isTrue);
}

/// How to answer an OS permission dialog.
enum PermissionAnswer { allow, deny }

/// Answers a permission dialog if one is visible, and does nothing otherwise.
///
/// Generated for the `permission` step.
Future<void> handlePermission(
  PatrolIntegrationTester $,
  PermissionAnswer answer,
) async {
  if (!await $.platform.mobile.isPermissionDialogVisible()) return;
  switch (answer) {
    case PermissionAnswer.allow:
      await $.platform.mobile.grantPermissionWhenInUse();
    case PermissionAnswer.deny:
      await $.platform.mobile.denyPermission();
  }
}

/// Fails the scenario, naming any `--dart-define` values that were not passed.
///
/// `String.fromEnvironment` returns an empty string for a missing value, so
/// without this check a test would type nothing and fail somewhere confusing.
void requireEnv(Map<String, String> values) {
  final missing = [
    for (final e in values.entries)
      if (e.value.isEmpty) e.key,
  ];
  if (missing.isNotEmpty) {
    fail('Pass these values with --dart-define: ${missing.join(', ')}');
  }
}
