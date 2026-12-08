import 'dart:collection';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import 'gestures.dart';
import 'platform.dart';

/// Waits until [finder] is visible, then asserts that it is.
///
/// Generated for the `see` step.
Future<void> expectVisible(PatrolFinder finder, {Duration? timeout}) async {
  await finder.waitUntilVisible(timeout: timeout);
  expect(finder.visible, isTrue);
}

/// Waits until [finder] finds nothing, then asserts it, failing after
/// [timeout] (`PatrolTesterConfig.existsTimeout` by default). When it finds
/// nothing already, it passes at once, without pumping.
///
/// Generated for the `notSee` step, the counterpart of [expectVisible].
Future<void> expectGone(PatrolFinder finder, {Duration? timeout}) async {
  await waitUntilGone(finder, timeout: timeout);
  expect(finder, findsNothing);
}

/// Runs [steps] and, if one of them fails, writes a line to [log] instead
/// of failing the scenario. The steps after the one that failed are not
/// run.
///
/// Generated for the `optional` step, with `$.log` as [log] and the
/// step's `file.yaml:line` as [where]. Each nested step calls the function
/// [steps] receives with its own `file.yaml:line` before it runs, so the
/// line names the step that failed as well as the error. A nested step that
/// uses a `--dart-define` value where its failure could print it runs
/// through [hideSecrets], so the error written here does not show the
/// value.
Future<void> runOptional(
  void Function(String message) log,
  String where,
  Future<void> Function(void Function(String step) at) steps,
) async {
  String? current;
  try {
    await steps((step) => current = step);
  } catch (error) {
    final step = current == null ? '' : ' (the step at $current)';
    log('optional steps at $where failed$step, continuing: $error');
  }
}

/// Goes back one screen, as the OS back action does inside the app.
///
/// Generated for the `goBack` step. It sends Flutter the same `popRoute`
/// message as Android's back button, so the app handles it as it handles
/// the OS: the top route or dialog closes, a `PopScope` can keep it open,
/// and nested navigators and `Router` apps go back the way they do on the
/// device. Unlike `WidgetTester.pageBack`, it does not look for a back
/// button, so it works with custom ones and on iOS. Then it waits for the
/// screen to settle as `tap` does (`trySettle`).
///
/// Where the OS would close the app instead (nothing handled the message),
/// the scenario fails and the app stays open (see [sendBack]).
Future<void> goBack(PatrolIntegrationTester $) async {
  await sendBack($.tester);
  await $.pumpAndTrySettle();
}

/// Sends the OS back action to the app, without waiting for the screen to
/// settle. [goBack] calls it; tests call it directly.
///
/// Fails if the app's back handling throws, or if the OS would close the
/// app, which it does when nothing in the app handled the message. To see that, the platform channel is mocked
/// while the message is handled; other platform calls in that moment get no
/// answer.
@visibleForTesting
Future<void> sendBack(WidgetTester tester) async {
  final messenger = tester.binding.defaultBinaryMessenger;
  var wouldClose = false;
  ByteData? reply;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'SystemNavigator.pop') wouldClose = true;
    return null;
  });
  try {
    await messenger.handlePlatformMessage(
      SystemChannels.navigation.name,
      SystemChannels.navigation.codec.encodeMethodCall(
        const MethodCall('popRoute'),
      ),
      (data) => reply = data,
    );
  } finally {
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
  }
  // The channel turns an exception in the app's back handling into an error
  // reply instead of throwing; decoding it throws that error here.
  if (reply case final data?) {
    SystemChannels.navigation.codec.decodeEnvelope(data);
  }
  if (wouldClose) {
    fail(
      'goBack: there is no screen to go back to (the OS would close the app)',
    );
  }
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
