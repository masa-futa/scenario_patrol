// The package supports Flutter 3.32 and later, so the tests keep the
// Material and Cupertino libraries that ship with Flutter.
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol_finders/patrol_finders.dart';
import 'package:scenario_patrol/runtime.dart';

Widget _app(Widget child) => MaterialApp(
  home: Scaffold(body: Center(child: child)),
);

/// Pumps [enabled] and [disabled] side by side, keyed `on` and `off`.
Future<void> _pumpPair(
  PatrolTester $,
  Widget Function(Key key, bool enabled) build,
) => $.pumpWidget(
  _app(
    Column(
      mainAxisSize: MainAxisSize.min,
      children: [build(const Key('on'), true), build(const Key('off'), false)],
    ),
  ),
);

Future<String> _failureMessage(Future<void> Function() body) async {
  try {
    await body();
  } on TestFailure catch (e) {
    return e.message ?? '';
  }
  fail('Expected a TestFailure');
}

void _readsState(String kind, Widget Function(Key key, bool enabled) build) {
  patrolWidgetTest('reads the state of $kind', ($) async {
    await _pumpPair($, build);
    await expectEnabled($(#on));
    await expectDisabled($(#off));
    expect(
      await _failureMessage(
        () => expectDisabled($(#on), timeout: Duration.zero),
      ),
      contains('was still enabled'),
    );
    expect(
      await _failureMessage(
        () => expectEnabled($(#off), timeout: Duration.zero),
      ),
      contains('was still disabled'),
    );
  });
}

void main() {
  _readsState(
    'ElevatedButton',
    (key, enabled) => ElevatedButton(
      key: key,
      onPressed: enabled ? () {} : null,
      child: const Text('Save'),
    ),
  );
  _readsState(
    'TextButton',
    (key, enabled) => TextButton(
      key: key,
      onPressed: enabled ? () {} : null,
      child: const Text('Reset'),
    ),
  );
  _readsState(
    'IconButton',
    (key, enabled) => IconButton(
      key: key,
      onPressed: enabled ? () {} : null,
      icon: const Icon(Icons.add),
    ),
  );
  _readsState(
    'Switch',
    (key, enabled) =>
        Switch(key: key, value: true, onChanged: enabled ? (_) {} : null),
  );
  _readsState(
    'Checkbox',
    (key, enabled) =>
        Checkbox(key: key, value: true, onChanged: enabled ? (_) {} : null),
  );
  _readsState(
    'TextField',
    (key, enabled) => SizedBox(
      width: 200,
      child: TextField(key: key, enabled: enabled),
    ),
  );
  _readsState(
    'ListTile',
    (key, enabled) => ListTile(
      key: key,
      enabled: enabled,
      onTap: () {},
      title: const Text('Notifications'),
    ),
  );
  _readsState(
    'CupertinoButton',
    (key, enabled) => CupertinoButton(
      key: key,
      onPressed: enabled ? () {} : null,
      child: const Text('Done'),
    ),
  );
  _readsState(
    'CupertinoSwitch',
    (key, enabled) => CupertinoSwitch(
      key: key,
      value: true,
      onChanged: enabled ? (_) {} : null,
    ),
  );
  _readsState(
    'a custom widget that sets Semantics(enabled: ...)',
    (key, enabled) => Semantics(
      key: key,
      enabled: enabled,
      child: GestureDetector(
        onTap: enabled ? () {} : null,
        child: const ColoredBox(
          color: Colors.blue,
          child: SizedBox(width: 40, height: 40),
        ),
      ),
    ),
  );
  _readsState(
    'a button found by the key on a wrapper around it',
    (key, enabled) => Padding(
      key: key,
      padding: const EdgeInsets.all(4),
      child: FilledButton(
        onPressed: enabled ? () {} : null,
        child: const Text('Go'),
      ),
    ),
  );

  patrolWidgetTest('reads a button by the text of its label', ($) async {
    await $.pumpWidget(
      _app(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ElevatedButton(onPressed: () {}, child: const Text('Save')),
            const ElevatedButton(onPressed: null, child: Text('既定に戻す')),
          ],
        ),
      ),
    );
    await expectEnabled($('Save'));
    await expectDisabled($('既定に戻す'));
  });

  patrolWidgetTest('waits until the state changes', ($) async {
    var enabled = false;
    late StateSetter setState;
    await $.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, set) {
            setState = set;
            return ElevatedButton(
              key: const Key('reset'),
              onPressed: enabled ? () {} : null,
              child: const Text('Reset'),
            );
          },
        ),
      ),
    );
    await expectDisabled($(#reset));
    Future<void>.delayed(const Duration(milliseconds: 300), () {
      setState(() => enabled = true);
    });
    await expectEnabled($(#reset), timeout: const Duration(seconds: 2));
  });

  patrolWidgetTest('does not pass once the element is off screen', ($) async {
    var moved = false;
    late StateSetter setState;
    await $.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, set) {
            setState = set;
            // Enabled only once it has moved off screen.
            return Transform.translate(
              offset: Offset(moved ? 5000 : 0, 0),
              child: ElevatedButton(
                key: const Key('reset'),
                onPressed: moved ? () {} : null,
                child: const Text('Reset'),
              ),
            );
          },
        ),
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 300), () {
      setState(() => moved = true);
    });
    final message = await _failureMessage(
      () => expectEnabled($(#reset), timeout: const Duration(seconds: 1)),
    );
    expect(message, contains('was no longer visible'));
  });

  patrolWidgetTest('says when the element has no state', ($) async {
    await $.pumpWidget(_app(const Text('Hello', key: Key('hello'))));
    final message = await _failureMessage(
      () => expectEnabled($(#hello), timeout: Duration.zero),
    );
    expect(message, contains('has no enabled or disabled state'));
    expect(message, contains('Semantics(enabled: ...)'));
  });

  patrolWidgetTest('fails when the element is not visible', ($) async {
    await $.pumpWidget(_app(const SizedBox()));
    // expectLater cannot wrap guarded Patrol calls, so await and catch.
    try {
      await expectEnabled(
        $(#missing),
        timeout: const Duration(milliseconds: 200),
      );
    } on WaitUntilVisibleTimeoutException {
      return;
    }
    fail('Expected a WaitUntilVisibleTimeoutException');
  });

  // As on a device where accessibility is off. The test fails at its end if
  // the helper leaves a SemanticsHandle open.
  patrolWidgetTest(
    'turns semantics on only while it reads the state',
    semanticsEnabled: false,
    ($) async {
      await _pumpPair(
        $,
        (key, enabled) => ElevatedButton(
          key: key,
          onPressed: enabled ? () {} : null,
          child: const Text('Save'),
        ),
      );
      await expectEnabled($(#on));
      await expectDisabled($(#off));
      expect($.tester.binding.semanticsEnabled, isFalse);
    },
  );
}
