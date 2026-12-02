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
enum PermissionAnswer { allow, allowOnce, deny }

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
    case PermissionAnswer.allowOnce:
      await $.platform.mobile.grantPermissionOnlyThisTime();
    case PermissionAnswer.deny:
      await $.platform.mobile.denyPermission();
  }
}

/// The location precision to pick in a location permission dialog.
enum LocationPrecision { fine, coarse }

/// Picks precise or approximate location in a location permission dialog if
/// one is visible, and does nothing otherwise (like [handlePermission]).
///
/// Generated for the `permission: { location: ... }` step.
Future<void> selectLocationPrecision(
  PatrolIntegrationTester $,
  LocationPrecision precision,
) async {
  if (!hasPermissionDialogs()) return;
  if (!await $.platform.mobile.isPermissionDialogVisible()) return;
  switch (precision) {
    case LocationPrecision.fine:
      await $.platform.mobile.selectFineLocation();
    case LocationPrecision.coarse:
      await $.platform.mobile.selectCoarseLocation();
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
