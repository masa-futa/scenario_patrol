/// What the Dart code you write for scenario_patrol uses: the annotations
/// for custom steps, presets and the launch function, and the contexts
/// those functions receive.
///
/// ```dart
/// import 'package:scenario_patrol/scenario_patrol.dart';
///
/// @ScenarioLaunch()
/// Future<void> launchApp(PatrolIntegrationTester $, LaunchContext ctx) async {
///   await $.pumpWidgetAndSettle(ctx.wrap(MyApp(locale: ctx.locale)));
/// }
/// ```
///
/// This is the API that semantic versioning covers from 1.0.
/// `package:scenario_patrol/runtime.dart` is for generated tests.
library;

export 'annotations.dart';
export 'src/launch_context.dart';
