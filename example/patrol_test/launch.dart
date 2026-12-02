import 'package:flutter/widgets.dart';
import 'package:patrol/patrol.dart';
import 'package:scenario_patrol/annotations.dart';
import 'package:scenario_patrol/runtime.dart';
import 'package:scenario_patrol_example/main.dart';

/// Called by the first `launch` step of every scenario.
@ScenarioLaunch()
Future<void> launchApp(PatrolIntegrationTester $, LaunchContext ctx) async {
  await bootstrap();
  final locale = ctx.locale == null ? null : Locale(ctx.locale!);
  await $.pumpWidgetAndSettle(ctx.wrap(ExampleApp(locale: locale)));
}
