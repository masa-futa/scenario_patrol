import 'package:patrol/patrol.dart';
import 'package:scenario_patrol/scenario_patrol.dart';
import 'package:scenario_patrol_example/main.dart';

/// Called by the first `launch` step of every scenario.
@ScenarioLaunch()
Future<void> launchApp(PatrolIntegrationTester $, LaunchContext ctx) async {
  await bootstrap();
  await $.pumpWidgetAndSettle(ctx.wrap(ExampleApp(locale: ctx.locale)));
}
