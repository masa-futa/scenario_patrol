import 'package:flutter/widgets.dart';
import 'package:scenario_patrol/annotations.dart';
import 'package:scenario_patrol/runtime.dart';

@ScenarioPreset('with_banner')
Future<void> withBanner(PresetContext ctx) async {
  ctx.wrapApp((app) => KeyedSubtree(key: const Key('banner'), child: app));
}
