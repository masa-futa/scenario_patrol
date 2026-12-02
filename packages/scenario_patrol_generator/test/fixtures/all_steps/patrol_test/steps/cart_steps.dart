import 'package:patrol/patrol.dart';
import 'package:scenario_patrol/annotations.dart';

@ScenarioStep(
  'add_to_cart',
  description: 'Adds the given product to the cart from the product list',
)
Future<void> addToCart(
  PatrolIntegrationTester $, {
  required String product,
  int quantity = 1,
  double? price,
  bool gift = false,
  Duration wait = const Duration(seconds: 1),
  List<String> sizes = const [],
}) async {}

/// Empties the cart.
@ScenarioStep('clear_cart')
Future<void> clearCart(PatrolIntegrationTester $) async {}

/// A Dart function named like the generated `background` function.
@ScenarioStep('refresh_background')
Future<void> background(PatrolIntegrationTester $) async {}
