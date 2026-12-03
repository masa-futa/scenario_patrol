// The package supports Flutter 3.32 and later, so the tests keep the
// Material library that ships with Flutter.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol_finders/patrol_finders.dart';
import 'package:scenario_patrol/runtime.dart';

Widget _app(Widget child) => MaterialApp(home: Scaffold(body: child));

Future<String> _failureMessage(Future<void> Function() body) async {
  try {
    await body();
  } on TestFailure catch (e) {
    return e.message ?? '';
  }
  fail('Expected a TestFailure');
}

void main() {
  patrolWidgetTest('secretText finds text like \$() does', ($) async {
    var taps = 0;
    await $.pumpWidget(
      _app(
        Column(
          children: [
            TextButton(onPressed: () => taps++, child: const Text('a.b (1)')),
            const Text.rich(TextSpan(text: 'rich token-1234')),
          ],
        ),
      ),
    );

    await $(secretText('a.b (1)')).tap();
    expect(taps, 1);
    // Special characters match themselves.
    await $(secretText('.b (', contains: true)).tap();
    expect(taps, 2);
    expect($(secretText('a.b')), findsNothing);
    // RichText too, as Patrol's `$('...')` finds it.
    expect($(secretText('rich token-1234')), findsOneWidget);
    expect($(secretText('token-', contains: true)), findsOneWidget);
  });

  patrolWidgetTest('secretText describes itself without the text', ($) async {
    await $.pumpWidget(_app(const Text('token-1234')));

    final finder = secretText('token-1234');
    // What Patrol's step log prints.
    expect(finder.toString(describeSelf: true), isNot(contains('token-')));
    // A plain toString lists the widgets found, with their text.
    expect(finder.toString(), isNot(contains('token-')));
    expect(finder.toString(), contains('--dart-define'));
    expect(
      secretText('token', contains: true).toString(),
      isNot(contains('token')),
    );
  });

  patrolWidgetTest('hideSecrets leaves the message out of failures', ($) async {
    var taps = 0;
    await $.pumpWidget(
      _app(
        Column(
          children: [
            const Card(child: Text('Alice')),
            Card(
              child: TextButton(
                onPressed: () => taps++,
                child: const Text('token-1234'),
              ),
            ),
            const Text('token-1234'),
          ],
        ),
      ),
    );

    await hideSecrets(() async {
      await $(Card).containing($(secretText('token-1234'))).tap();
    });
    expect(taps, 1);

    // A finder built from secretText lists the widgets it found, and their
    // descriptions show the text.
    final count = await _failureMessage(
      () => hideSecrets(() async {
        expect($(secretText('token-1234')).hitTestable(), findsOneWidget);
      }),
    );
    expect(count, isNot(contains('token-')));
    expect(count, contains('TestFailure'));
    expect(count, contains('--dart-define'));

    final missing = await _failureMessage(
      () => hideSecrets(() async {
        await $(
          secretText('token-0000'),
        ).waitUntilVisible(timeout: const Duration(milliseconds: 200));
      }),
    );
    expect(missing, isNot(contains('token-')));
    expect(missing, contains('WaitUntilVisibleTimeoutException'));
  });
}
