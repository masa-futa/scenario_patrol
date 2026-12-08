// The package supports Flutter 3.32 and later, so the tests keep the
// Material library that ships with Flutter.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol_finders/patrol_finders.dart';
import 'package:scenario_patrol/runtime.dart';
import 'package:scenario_patrol/src/steps.dart' show sendBack;

/// A first screen whose button opens [next].
Widget _app(Widget next) => MaterialApp(
  home: Builder(
    builder: (context) => Scaffold(
      body: TextButton(
        onPressed: () => Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => next)),
        child: const Text('open'),
      ),
    ),
  ),
);

/// What [goBack] does, on the [PatrolTester] a widget test has.
Future<void> _goBack(PatrolTester $) async {
  await sendBack($.tester);
  await $.pumpAndSettle();
}

void main() {
  patrolWidgetTest('closes the top screen, even without a BackButton', (
    $,
  ) async {
    // A custom leading, which WidgetTester.pageBack cannot find.
    await $.pumpWidget(
      _app(
        Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: false,
            leading: const Icon(Icons.arrow_back),
          ),
          body: const Text('second'),
        ),
      ),
    );
    await $('open').tap();
    expect($('second'), findsOneWidget);

    await _goBack($);

    expect($('second'), findsNothing);
    expect($('open'), findsOneWidget);
  });

  patrolWidgetTest('closes a dialog', ($) async {
    await $.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => const AlertDialog(content: Text('dialog')),
            ),
            child: const Text('show'),
          ),
        ),
      ),
    );
    await $('show').tap();
    expect($('dialog'), findsOneWidget);

    await _goBack($);

    expect($('dialog'), findsNothing);
  });

  patrolWidgetTest('lets a PopScope keep the screen open', ($) async {
    await $.pumpWidget(
      _app(const PopScope(canPop: false, child: Text('second'))),
    );
    await $('open').tap();

    await _goBack($);

    expect($('second'), findsOneWidget);
  });

  patrolWidgetTest('goes back in a nested navigator', ($) async {
    final nested = GlobalKey<NavigatorState>();
    await $.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NavigatorPopHandler(
            onPopWithResult: (_) => nested.currentState!.maybePop(),
            child: Navigator(
              key: nested,
              onGenerateRoute: (_) => MaterialPageRoute<void>(
                builder: (context) => TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const Text('inner'),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await $('open').tap();
    expect($('inner'), findsOneWidget);

    await _goBack($);

    expect($('inner'), findsNothing);
    expect($('open'), findsOneWidget);
  });

  patrolWidgetTest(
    'fails when only an inner navigator could go back but nothing asks it',
    ($) async {
      // The OS back goes to the root navigator, which has nothing to pop and
      // does not pass it on, so the OS would close the app here.
      await $.pumpWidget(
        MaterialApp(
          home: Navigator(
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const Text('inner')),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await $('open').tap();

      await expectLater(_goBack($), throwsA(isA<TestFailure>()));
      expect($('inner'), findsOneWidget);
    },
  );

  patrolWidgetTest('fails when the app throws while going back', ($) async {
    final observer = _ThrowingObserver();
    $.tester.binding.addObserver(observer);
    addTearDown(() => $.tester.binding.removeObserver(observer));
    await $.pumpWidget(_app(const Text('second')));
    await $('open').tap();

    // Newer Flutter reports the error itself, which fails the test; older
    // Flutter (3.32) returns it as an error reply, which goBack throws.
    Object? error;
    try {
      await _goBack($);
    } on PlatformException catch (e) {
      error = e;
    }
    error ??= $.tester.takeException();
    expect(error.toString(), contains('back failed'));
  });

  patrolWidgetTest('fails on the first screen instead of closing the app', (
    $,
  ) async {
    await $.pumpWidget(const MaterialApp(home: Text('home')));

    await expectLater(
      _goBack($),
      throwsA(
        isA<TestFailure>().having(
          (e) => e.message,
          'message',
          contains('no screen to go back to'),
        ),
      ),
    );
    expect($('home'), findsOneWidget);
  });
}

/// Throws while handling the OS back action, before the app's navigator.
class _ThrowingObserver with WidgetsBindingObserver {
  @override
  Future<bool> didPopRoute() async => throw StateError('back failed');
}
