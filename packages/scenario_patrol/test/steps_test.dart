import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol_finders/patrol_finders.dart';
import 'package:scenario_patrol/runtime.dart';

// Each card has its own parent: sibling widgets cannot share a key.
Widget _card(String label, int sales) => SizedBox(
  child: Column(
    key: const Key('item_card'),
    children: [Text(label), for (var i = 0; i < sales; i++) const Text('Sale')],
  ),
);

void main() {
  // { id: item_card, containing: Sale, index: 1 } must pick the second card,
  // even when the first card holds two matches.
  patrolWidgetTest('distinctMatches counts each card once', ($) async {
    await $.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Column(children: [_card('A', 2), _card('B', 1)]),
      ),
    );

    final cards = $(#item_card).containing($('Sale'));
    // Without it, the first card takes two places.
    expect(cards.at(1).$('A'), findsOneWidget);
    expect(distinctMatches(cards).at(1).$('B'), findsOneWidget);
    expect(distinctMatches(cards), findsNWidgets(2));
  });
}
