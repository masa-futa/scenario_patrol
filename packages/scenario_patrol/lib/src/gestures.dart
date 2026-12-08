import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

/// The direction a finger moves in a `swipe` step.
enum SwipeDirection { up, down, left, right }

/// Swipes on [finder] once it is visible, then waits for the screen to
/// settle as `tap` does (`trySettle`).
///
/// Generated for the `swipe` step. [distance] is in logical pixels.
Future<void> swipeOn(
  PatrolFinder finder,
  SwipeDirection direction, {
  double distance = 300,
}) async {
  final target = await finder.waitUntilVisible();
  final offset = switch (direction) {
    SwipeDirection.up => Offset(0, -distance),
    SwipeDirection.down => Offset(0, distance),
    SwipeDirection.left => Offset(-distance, 0),
    SwipeDirection.right => Offset(distance, 0),
  };
  await finder.tester.tester.drag(target.first, offset);
  await finder.tester.pumpAndTrySettle();
}

/// Pulls [finder] (a scrollable) down to start a refresh, then waits for
/// the screen to settle.
///
/// Generated for the `pullToRefresh` step.
Future<void> pullToRefreshOn(PatrolFinder finder) async {
  final target = await finder.waitUntilVisible();
  await finder.tester.tester.fling(target.first, const Offset(0, 300), 1000);
  await finder.tester.pumpAndTrySettle();
}

/// Pumps until [finder] finds nothing, failing after [timeout]
/// (`PatrolTesterConfig.existsTimeout` by default). Returns at once, without
/// pumping, when it finds nothing already.
///
/// Generated for the `waitUntilGone` step.
Future<void> waitUntilGone(PatrolFinder finder, {Duration? timeout}) async {
  final $ = finder.tester;
  final limit = timeout ?? $.config.existsTimeout;
  final clock = $.tester.binding.clock;
  final end = clock.now().add(limit);
  while (finder.evaluate().isNotEmpty) {
    if (clock.now().isAfter(end)) {
      fail('$finder was still found after ${limit.inMilliseconds} ms.');
    }
    await $.pump(const Duration(milliseconds: 100));
  }
}

/// Waits until [finder] is visible, then asserts that the text it shows is
/// [expected].
///
/// The text is read from the first match: a `Text`, `RichText` or text
/// field, or else the first of those inside it (a button's label, ...),
/// skipping icons.
///
/// Generated for the `seeText` step. The failure message leaves out both
/// texts when the field is obscured (a password field) or when [secret] is
/// set, which the generator does when the target or the expected text uses
/// a `--dart-define` value. With [secret], Patrol does not log the wait and a
/// timeout leaves the target out too: CI logs are often readable by more people than the
/// values themselves.
Future<void> expectText(
  PatrolFinder finder,
  String expected, {
  Duration? timeout,
  bool secret = false,
}) async {
  final PatrolFinder found;
  try {
    // Patrol logs the wait with the finder, whose text may be the secret.
    found = await finder.waitUntilVisible(
      timeout: timeout,
      enablePatrolLog: !secret,
    );
  } on WaitUntilVisibleTimeoutException {
    if (!secret) rethrow;
    // Patrol's message quotes the finder, whose text may be the secret.
    fail(
      'No visible widget matched the target within the timeout. The target '
      'is left out of this message because the step uses a --dart-define '
      'value.',
    );
  }
  final (actual, obscured) = _readText(found.evaluate().first);
  if (!secret && !obscured) {
    expect(actual, expected, reason: 'Text shown by $finder');
    return;
  }
  if (actual != expected) {
    // `$finder` lists the matched widgets, and a text field's description
    // includes its controller's text. A secret step may also search for a
    // secret text, so name the finder only when the step has none.
    final what = secret
        ? 'the matched widget'
        : 'the ${finder.finder.describeMatch(Plurality.one)}';
    final why = secret
        ? 'the step uses a --dart-define value'
        : 'the field is obscured';
    fail(
      'Text shown by $what does not match the expected text. '
      'Both texts are left out of this message because $why.',
    );
  }
}

/// The text shown by [element], or by the first text widget inside it;
/// null if there is none.
@visibleForTesting
String? textOf(Element element) => _readText(element).$1;

/// The text shown by [element] (see [textOf]), and whether it comes from an
/// obscured text field.
(String?, bool) _readText(Element element) {
  (String?, bool)? read(Widget widget) => switch (widget) {
    Text(:final data?) => (data, false),
    Text(:final textSpan?) => (textSpan.toPlainText(), false),
    RichText(:final text) => (text.toPlainText(), false),
    EditableText(:final controller, :final obscureText) => (
      controller.text,
      obscureText,
    ),
    _ => null,
  };

  final own = read(element.widget);
  if (own != null) return own;
  (String?, bool)? found;
  void visit(Element child) {
    if (found != null) return;
    // An icon draws its glyph with RichText; it is never the label.
    if (child.widget is Icon) return;
    found = read(child.widget);
    if (found == null) child.visitChildren(visit);
  }

  element.visitChildren(visit);
  return found ?? (null, false);
}
