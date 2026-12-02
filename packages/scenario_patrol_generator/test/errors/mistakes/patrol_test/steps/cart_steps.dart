import 'package:patrol/patrol.dart';
import 'package:scenario_patrol/annotations.dart';

/// Adds the given product to the cart from the product list.
@ScenarioStep('add_to_cart')
Future<void> addToCart(
  PatrolIntegrationTester $, {
  required String product,
  int quantity = 1,
}) async {}

@ScenarioStep('BadName')
Future<void> badName(PatrolIntegrationTester $, {Object? anything}) async {}
