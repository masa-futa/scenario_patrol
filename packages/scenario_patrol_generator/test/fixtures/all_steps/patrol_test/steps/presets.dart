import 'package:flutter/widgets.dart';
import 'package:scenario_patrol/annotations.dart';
import 'package:scenario_patrol/runtime.dart';

/// Signed in with a test account.
@ScenarioPreset('signed_in', description: 'Signed in with a test account')
Future<void> signedIn(PresetContext ctx) async {
  ctx.wrapApp((app) => KeyedSubtree(key: const Key('signed_in'), child: app));
}

@ScenarioPreset('cart_has_items')
Future<void> cartHasItems(PresetContext ctx) async {}
