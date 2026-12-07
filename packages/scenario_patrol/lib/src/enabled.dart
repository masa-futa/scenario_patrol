import 'dart:ui' show SemanticsFlag;

// CupertinoButton is read from the widget; see enabledStateOf. The package
// supports Flutter 3.32 and later, which ship this library.
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart' show CupertinoButton;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

/// Waits until [finder] is visible and enabled, failing after [timeout]
/// (`PatrolTesterConfig.visibleTimeout` by default).
///
/// Generated for the `seeEnabled` step. See [enabledStateOf] for how the
/// state is read.
Future<void> expectEnabled(PatrolFinder finder, {Duration? timeout}) =>
    _expectEnabledState(finder, enabled: true, timeout: timeout);

/// Waits until [finder] is visible and disabled, failing after [timeout]
/// (`PatrolTesterConfig.visibleTimeout` by default).
///
/// Generated for the `seeDisabled` step. See [enabledStateOf] for how the
/// state is read.
Future<void> expectDisabled(PatrolFinder finder, {Duration? timeout}) =>
    _expectEnabledState(finder, enabled: false, timeout: timeout);

Future<void> _expectEnabledState(
  PatrolFinder finder, {
  required bool enabled,
  Duration? timeout,
}) async {
  final $ = finder.tester;
  final limit = timeout ?? $.config.visibleTimeout;
  final clock = $.tester.binding.clock;
  final end = clock.now().add(limit);
  await finder.waitUntilVisible(timeout: limit);

  // The state is read from the semantics tree, which is built only while
  // something asks for it.
  final handle = $.tester.ensureSemantics();
  try {
    await $.pump();
    bool? state;
    var visible = true;
    while (true) {
      // Only a visible match counts, as for `see`: the element may move
      // off screen while the step waits.
      final found = finder.hitTestable().evaluate();
      visible = found.isNotEmpty;
      state = visible ? enabledStateOf(found.first) : null;
      if (state == enabled) return;
      if (clock.now().isAfter(end)) break;
      await $.pump(const Duration(milliseconds: 100));
    }
    final want = enabled ? 'enabled' : 'disabled';
    final ms = limit.inMilliseconds;
    if (!visible) {
      fail(
        '$finder was no longer visible after $ms ms, so it could not be '
        'checked for being $want.',
      );
    }
    if (state == null) {
      fail(
        '$finder has no enabled or disabled state, so it cannot be checked '
        'for being $want (waited $ms ms). Neither the element, the widgets '
        'inside it, nor the ones around it tell accessibility whether they '
        'are enabled. Point the target at the button, switch or field '
        'itself, or wrap a custom widget in Semantics(enabled: ...).',
      );
    }
    fail(
      '$finder was still ${state ? 'enabled' : 'disabled'} after $ms ms; '
      'expected it to be $want.',
    );
  } finally {
    handle.dispose();
  }
}

/// Whether [element] is enabled: true or false, or null when it has no such
/// state. Semantics must be on (`WidgetTester.ensureSemantics`).
///
/// The state is what the app tells accessibility services, so it is the
/// same one a screen reader announces as "dimmed" or "disabled". It is read
/// from the first semantics node that has one: the element's own, else the
/// first inside it (a key on a wrapper around a button), else the nearest
/// around it (the visible text of a button's label). Material buttons,
/// switches, checkboxes, list tiles and text fields set it, as does
/// `Semantics(enabled: ...)` in a custom widget. `CupertinoButton` tells
/// accessibility nothing about its state (and keeps its tap action when
/// disabled), so its own `enabled` is read instead.
@visibleForTesting
bool? enabledStateOf(Element element) {
  bool? found;
  void visit(Element child) {
    if (found != null) return;
    found = _ownState(child);
    if (found == null) child.visitChildren(visit);
  }

  visit(element);
  if (found != null) return found;
  element.visitAncestorElements((ancestor) {
    found = _ownState(ancestor);
    return found == null;
  });
  return found;
}

/// The state of [element]: a `CupertinoButton`'s own, or else that of the
/// semantics node its render object owns.
bool? _ownState(Element element) {
  final widget = element.widget;
  if (widget is CupertinoButton) return widget.enabled;
  if (element is! RenderObjectElement) return null;
  final node = element.renderObject.debugSemantics;
  if (node == null) return null;
  final data = node.getSemanticsData();
  // `hasFlag` is deprecated in newer Flutter, but its replacement
  // (`flagsCollection`) does not exist in Flutter 3.32, which this package
  // supports.
  // ignore: deprecated_member_use
  if (data.hasFlag(SemanticsFlag.hasEnabledState)) {
    // ignore: deprecated_member_use
    return data.hasFlag(SemanticsFlag.isEnabled);
  }
  return null;
}
