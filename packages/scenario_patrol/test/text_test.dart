// The package supports Flutter 3.32 and later, so the tests keep the
// Material library that ships with Flutter.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol_finders/patrol_finders.dart';
import 'package:scenario_patrol/runtime.dart';

/// A search field above a result that shows the same word, as in #25.
Widget _search({VoidCallback? onTap}) => MaterialApp(
  home: Scaffold(
    body: Column(
      children: [
        const TextField(key: Key('search')),
        TextButton(onPressed: onTap, child: const Text('Padding')),
        const SelectableText('Selectable'),
        TextField(
          readOnly: true,
          controller: TextEditingController(text: 'Fixed value'),
        ),
      ],
    ),
  ),
);

void main() {
  patrolWidgetTest('tapping the searched text taps the result (#25)', (
    $,
  ) async {
    var tapped = false;
    await $.pumpWidget(_search(onTap: () => tapped = true));
    await $(#search).enterText('Padding');
    // Patrol's own finder also finds the field, first.
    expect($('Padding'), findsNWidgets(2));

    await $(shownText('Padding')).tap();

    expect(tapped, isTrue);
    expect($(shownText('Padding')), findsOneWidget);
  });

  patrolWidgetTest('textContains leaves typed text out too', ($) async {
    await $.pumpWidget(_search());
    await $(#search).enterText('Padd');

    expect($(shownText('Padd', contains: true)), findsOneWidget);
    expect($(secretText('Padd', contains: true)), findsOneWidget);
    expect($(secretText('Padding')), findsOneWidget);
  });

  patrolWidgetTest('does not find text that is only typed', ($) async {
    await $.pumpWidget(_search());
    await $(#search).enterText('typed only');

    expect($(shownText('typed only')), findsNothing);
    expect($(secretText('typed only')), findsNothing);
  });

  patrolWidgetTest('still finds read-only text', ($) async {
    await $.pumpWidget(_search());

    expect($(shownText('Selectable')), findsOneWidget);
    expect($(shownText('Fixed value')), findsOneWidget);
  });

  patrolWidgetTest('describes itself as Patrol does', ($) async {
    await $.pumpWidget(_search());

    expect(
      shownText('Padding').describeMatch(Plurality.one),
      find.text('Padding', findRichText: true).describeMatch(Plurality.one),
    );
  });
}
