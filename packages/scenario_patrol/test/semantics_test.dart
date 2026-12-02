import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scenario_patrol/runtime.dart';

void main() {
  // As in generated tests: set up before testWidgets counts the handles.
  setUp(ignoreSemanticsEnabledChanges);

  testWidgets('the OS turning on semantics leaves no handle behind', (
    tester,
  ) async {
    await tester.pumpWidget(const SizedBox());
    // What Android does when Patrol's native side connects. Without the
    // setUp, Flutter creates a SemanticsHandle here and the test fails with
    // "A SemanticsHandle was active at the end of the test".
    tester.binding.platformDispatcher.semanticsEnabledTestValue = true;
    await tester.pump();
    // Left on until the end of the test, as on a device.
    addTearDown(
      tester.binding.platformDispatcher.clearSemanticsEnabledTestValue,
    );
  });
}
