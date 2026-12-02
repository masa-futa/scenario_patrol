// Checks that `platforms:` skips follow the target device during Patrol's
// build-time test discovery, which registers tests on the host first.
//
// Run as patrol_cli's discovery does, once per target platform:
//   flutter test test/platform_test.dart \
//     --dart-define=PATROL_TEST_DISCOVERY=true \
//     --dart-define=PATROL_TEST_DISCOVERY_PLATFORM=ios
import 'package:flutter_test/flutter_test.dart';
import 'package:scenario_patrol/runtime.dart';

const _discoveryPlatform = String.fromEnvironment(
  'PATROL_TEST_DISCOVERY_PLATFORM',
);
const _skip = _discoveryPlatform == ''
    ? 'Run with --dart-define=PATROL_TEST_DISCOVERY=true '
          '--dart-define=PATROL_TEST_DISCOVERY_PLATFORM=<platform>'
    : false;

void main() {
  test('reports the discovery target, not the host', () {
    expect(currentScenarioPlatform().name, _discoveryPlatform.toLowerCase());
  }, skip: _skip);

  test('permission dialogs only on Android and iOS', () {
    expect(
      hasPermissionDialogs(),
      _discoveryPlatform == 'android' || _discoveryPlatform == 'ios',
    );
  }, skip: _skip);

  test('isOnPlatform matches only the target', () {
    final target = currentScenarioPlatform();
    expect(isOnPlatform({target}), isTrue);
    expect(
      isOnPlatform({
        for (final p in ScenarioPlatform.values)
          if (p != target) p,
      }),
      isFalse,
    );
  }, skip: _skip);
}
