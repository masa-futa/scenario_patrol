import 'dart:collection';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import 'platform.dart';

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
/// Generated for the `permission` step. Web and macOS have no OS permission
/// dialog of this kind, so the step does nothing there too, as when no
/// dialog is shown.
Future<void> handlePermission(
  PatrolIntegrationTester $,
  PermissionAnswer answer,
) async {
  if (!hasPermissionDialogs()) return;
  if (!await $.platform.mobile.isPermissionDialogVisible()) return;
  switch (answer) {
    case PermissionAnswer.allow:
      await $.platform.mobile.grantPermissionWhenInUse();
    case PermissionAnswer.deny:
      await $.platform.mobile.denyPermission();
  }
}

/// Keeps the OS from turning on semantics in the middle of a test.
///
/// On Android the OS turns on accessibility when Patrol's native side
/// connects, and Flutter answers by creating a `SemanticsHandle` that the
/// end-of-test check reports as never disposed ("A SemanticsHandle was
/// active at the end of the test"). Patrol ignores that notification
/// (leancodepl/patrol#1474), but only once the test body starts, after
/// `testWidgets` has counted the handles; a notification in between still
/// fails the test. Generated tests call this in `setUp`, before the count.
void ignoreSemanticsEnabledChanges() {
  WidgetsBinding.instance.platformDispatcher.onSemanticsEnabledChanged = () {};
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

/// [finder] with each element counted once, for `index` after `containing`.
///
/// Flutter's ancestor finder (behind Patrol's `containing`) adds an ancestor
/// once for every matching descendant, so a card holding two matches would
/// take two places and shift `.at(index)`. Generated code wraps the finder
/// with this before `.at(index)`.
PatrolFinder distinctMatches(PatrolFinder finder) =>
    finder.tester(_DistinctFinder(finder.finder));

class _DistinctFinder extends Finder {
  _DistinctFinder(this._parent) : super(skipOffstage: _parent.skipOffstage);

  final Finder _parent;

  @override
  String describeMatch(Plurality plurality) => _parent.describeMatch(plurality);

  // Required by Flutter's legacy Finder API; delegates to the parent.
  @override
  // ignore: deprecated_member_use
  String get description => _parent.description;

  @override
  Iterable<Element> get allCandidates => _parent.allCandidates;

  @override
  Iterable<Element> findInCandidates(Iterable<Element> candidates) =>
      LinkedHashSet<Element>.of(_parent.findInCandidates(candidates));
}
