import 'package:patrol/patrol.dart';
import 'package:scenario_patrol/annotations.dart' as sp;

/// Found although the annotation has an import prefix.
@sp.ScenarioStep('share_cart')
Future<void> shareCart(PatrolIntegrationTester $, {required String to}) async {}
