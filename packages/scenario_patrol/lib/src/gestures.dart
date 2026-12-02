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
/// (`PatrolTesterConfig.existsTimeout` by default).
///
/// Generated for the `waitGone` step.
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
/// Generated for the `seeText` step.
Future<void> expectText(
  PatrolFinder finder,
  String expected, {
  Duration? timeout,
}) async {
  final found = await finder.waitUntilVisible(timeout: timeout);
  expect(
    textOf(found.evaluate().first),
    expected,
    reason: 'Text shown by $finder',
  );
}

/// The text shown by [element], or by the first text widget inside it;
/// null if there is none.
@visibleForTesting
String? textOf(Element element) {
  String? read(Widget widget) => switch (widget) {
    Text(:final data?) => data,
    Text(:final textSpan?) => textSpan.toPlainText(),
    RichText(:final text) => text.toPlainText(),
    EditableText(:final controller) => controller.text,
    _ => null,
  };

  final own = read(element.widget);
  if (own != null) return own;
  String? found;
  void visit(Element child) {
    if (found != null) return;
    // An icon draws its glyph with RichText; it is never the label.
    if (child.widget is Icon) return;
    found = read(child.widget);
    if (found == null) child.visitChildren(visit);
  }

  element.visitChildren(visit);
  return found;
}
