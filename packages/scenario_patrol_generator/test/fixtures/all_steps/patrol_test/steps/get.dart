import 'package:patrol/patrol.dart';
import 'package:scenario_patrol/annotations.dart';

/// Lives in get.dart: `get` cannot be an import prefix, so it becomes get_2.
@ScenarioStep('get_coupon')
Future<void> getCoupon(PatrolIntegrationTester $) async {}
