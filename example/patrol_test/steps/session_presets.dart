import 'package:scenario_patrol/scenario_patrol.dart';
import 'package:scenario_patrol_example/main.dart';

/// Starts signed in, on the home screen.
@ScenarioPreset('signed_in', description: 'サインインした状態（ホーム画面）から始める')
Future<void> signedIn(PresetContext ctx) async {
  ctx.wrapApp((app) => Session(email: 'demo@example.com', child: app));
}
