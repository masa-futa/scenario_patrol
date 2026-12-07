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

  group('runOptional', () {
    test('logs a failure and goes on', () async {
      final log = <String>[];
      final ran = <String>[];
      await runOptional(log.add, 'cart.yaml:12', () async {
        ran.add('first');
        throw StateError('banner not found');
        // ignore: dead_code
        ran.add('second');
      });
      expect(ran, ['first']);
      expect(log, [
        'optional steps at cart.yaml:12 failed, continuing: '
            'Bad state: banner not found',
      ]);
    });

    test('logs a failed expectation', () async {
      final log = <String>[];
      await runOptional(log.add, 'cart.yaml:3', () async => fail('nope'));
      expect(log.single, contains('nope'));
    });

    test('logs nothing when the steps pass', () async {
      final log = <String>[];
      var ran = false;
      await runOptional(log.add, 'cart.yaml:3', () async => ran = true);
      expect(ran, isTrue);
      expect(log, isEmpty);
    });

    test('does not log a secret hidden by hideSecrets', () async {
      final log = <String>[];
      await runOptional(log.add, 'cart.yaml:3', () async {
        await hideSecrets(() async => throw StateError('s3cret'));
      });
      expect(log.single, isNot(contains('s3cret')));
    });
  });
}
