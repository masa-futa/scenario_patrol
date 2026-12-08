// The package supports Flutter 3.32 and later, so the tests keep the
// Material library that ships with Flutter.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol_finders/patrol_finders.dart';
import 'package:scenario_patrol/runtime.dart';

Widget _app(Widget child) => MaterialApp(home: Scaffold(body: child));

// expectLater cannot wrap guarded Patrol calls, so await and catch instead.
Future<void> _expectFailure(Future<void> Function() body) async {
  try {
    await body();
  } on TestFailure {
    return;
  }
  fail('Expected a TestFailure');
}

Future<String> _failureMessage(Future<void> Function() body) async {
  try {
    await body();
  } on TestFailure catch (e) {
    return e.message ?? '';
  }
  fail('Expected a TestFailure');
}

void main() {
  patrolWidgetTest('swipeOn moves the finger the given way', ($) async {
    final moves = <Offset>[];
    await $.pumpWidget(
      _app(
        GestureDetector(
          key: const Key('pad'),
          behavior: HitTestBehavior.opaque,
          onPanUpdate: (d) => moves.add(d.delta),
          child: const SizedBox(width: 400, height: 400),
        ),
      ),
    );

    await swipeOn($(#pad), SwipeDirection.left, distance: 200);
    final total = moves.fold(Offset.zero, (a, b) => a + b);
    expect(total.dx, lessThan(-100));
    expect(total.dy, 0);
  });

  patrolWidgetTest('pullToRefreshOn starts a refresh', ($) async {
    var refreshed = 0;
    await $.pumpWidget(
      _app(
        RefreshIndicator(
          onRefresh: () async => refreshed++,
          child: ListView(
            key: const Key('list'),
            children: [for (var i = 0; i < 30; i++) Text('row $i')],
          ),
        ),
      ),
    );

    await pullToRefreshOn($(#list));
    expect(refreshed, 1);
  });

  patrolWidgetTest('waitUntilGone returns once the element is gone', ($) async {
    await $.pumpWidget(
      _app(
        FutureBuilder(
          future: Future<void>.delayed(const Duration(milliseconds: 500)),
          builder: (_, s) => s.connectionState == ConnectionState.done
              ? const Text('Done')
              : const Text('Loading'),
        ),
      ),
    );

    await waitUntilGone($('Loading'));
    expect($('Done'), findsOneWidget);
  });

  patrolWidgetTest('waitUntilGone fails after the timeout', ($) async {
    await $.pumpWidget(_app(const Text('Loading')));

    await _expectFailure(
      () => waitUntilGone($('Loading'), timeout: const Duration(seconds: 1)),
    );
  });

  patrolWidgetTest('expectGone passes at once when nothing is found', (
    $,
  ) async {
    var builds = 0;
    await $.pumpWidget(
      _app(
        Builder(
          builder: (_) {
            builds++;
            return const Text('Done');
          },
        ),
      ),
    );
    final before = builds;

    await expectGone($('Loading'));
    expect(builds, before);
  });

  patrolWidgetTest('expectGone waits until the element is gone', ($) async {
    await $.pumpWidget(
      _app(
        FutureBuilder(
          future: Future<void>.delayed(const Duration(milliseconds: 500)),
          builder: (_, s) => s.connectionState == ConnectionState.done
              ? const Text('Done')
              : const Text('Loading'),
        ),
      ),
    );

    await expectGone($('Loading'));
    expect($('Done'), findsOneWidget);
  });

  patrolWidgetTest('expectGone fails after the timeout', ($) async {
    await $.pumpWidget(_app(const Text('Loading')));

    await _expectFailure(
      () => expectGone($('Loading'), timeout: const Duration(seconds: 1)),
    );
  });

  patrolWidgetTest('expectText reads text, labels and fields', ($) async {
    await $.pumpWidget(
      _app(
        Column(
          children: [
            const Text('Total: 3', key: Key('total')),
            ElevatedButton(
              key: const Key('submit'),
              onPressed: () {},
              child: const Text('Log in'),
            ),
            ElevatedButton.icon(
              key: const Key('icon_submit'),
              onPressed: () {},
              icon: const Icon(Icons.login),
              label: const Text('Log in'),
            ),
            TextField(
              key: const Key('email'),
              controller: TextEditingController(text: 'a@example.com'),
            ),
          ],
        ),
      ),
    );

    await expectText($(#total), 'Total: 3');
    await expectText($(#submit), 'Log in');
    // The icon comes first in the tree, but its glyph is not the label.
    await expectText($(#icon_submit), 'Log in');
    await expectText($(#email), 'a@example.com');
    await _expectFailure(() => expectText($(#total), 'Total: 4'));
  });

  patrolWidgetTest('expectText leaves secret values out of failures', (
    $,
  ) async {
    await $.pumpWidget(
      _app(
        Column(
          children: [
            const Text('token-1234', key: Key('token')),
            TextField(
              key: const Key('password'),
              obscureText: true,
              controller: TextEditingController(text: 'hunter2'),
            ),
          ],
        ),
      ),
    );

    await expectText($(#password), 'hunter2');
    final obscured = await _failureMessage(
      () => expectText($(#password), 'hunter3'),
    );
    expect(obscured, isNot(contains('hunter')));
    expect(obscured, contains('obscured'));

    await expectText($(#token), 'token-1234', secret: true);
    final secret = await _failureMessage(
      () => expectText($(#token), 'token-9999', secret: true),
    );
    expect(secret, isNot(contains('token-')));
    expect(secret, contains('--dart-define'));

    final missing = await _failureMessage(
      () => expectText(
        $('token-0000'),
        'token-0000',
        secret: true,
        timeout: const Duration(milliseconds: 200),
      ),
    );
    expect(missing, isNot(contains('token-')));

    final plain = await _failureMessage(
      () => expectText($(#token), 'token-9999'),
    );
    expect(plain, contains('token-9999'));
  });
}
