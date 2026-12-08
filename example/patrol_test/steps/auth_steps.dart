import 'package:patrol/patrol.dart';
import 'package:scenario_patrol/scenario_patrol.dart';
import 'package:scenario_patrol_example/test_ids.g.dart';

/// Logs in from the login screen with the given credentials.
@ScenarioStep('log_in', description: 'ログイン画面でメールアドレスとパスワードを入力してログインする')
Future<void> logIn(
  PatrolIntegrationTester $, {
  required String email,
  required String password,
}) async {
  await $(TestIds.loginEmail).enterText(email);
  await $(TestIds.loginPassword).enterText(password);
  await $(TestIds.loginSubmit).tap();
}
