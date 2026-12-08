import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scenario_patrol/runtime.dart';

void main() {
  test('presets wrap the app through the launch context, in order', () {
    final launch = LaunchContext(locale: 'ja');
    final preset = PresetContext(launch);
    expect(preset.locale, const Locale('ja'));
    preset
      ..wrapApp((app) => KeyedSubtree(key: const Key('first'), child: app))
      ..wrapApp((app) => KeyedSubtree(key: const Key('second'), child: app));

    final wrapped = launch.wrap(const SizedBox()) as KeyedSubtree;
    expect(wrapped.key, const Key('second'));
    expect((wrapped.child as KeyedSubtree).key, const Key('first'));
    launch.expectWrapped();
  });

  test('the locale is read from the language tag of app.locale', () {
    expect(LaunchContext().locale, isNull);
    expect(LaunchContext(locale: 'ja').locale, const Locale('ja'));
    expect(LaunchContext(locale: 'en-US').locale, const Locale('en', 'US'));
    expect(LaunchContext(locale: 'en_US').locale, const Locale('en', 'US'));
    expect(
      LaunchContext(locale: 'zh-Hant-TW').locale,
      const Locale.fromSubtags(
        languageCode: 'zh',
        scriptCode: 'Hant',
        countryCode: 'TW',
      ),
    );
    expect(LaunchContext(locale: 'es-419').locale, const Locale('es', '419'));
    // The case is normalized, so EN and en are the same Locale.
    expect(LaunchContext(locale: 'EN').locale, const Locale('en'));
    expect(LaunchContext(locale: 'en-us').locale, const Locale('en', 'US'));
    expect(
      LaunchContext(locale: 'ZH_hant_tw').locale,
      const Locale.fromSubtags(
        languageCode: 'zh',
        scriptCode: 'Hant',
        countryCode: 'TW',
      ),
    );
  });

  test('presets see the scenario\'s launch arguments', () {
    final launch = LaunchContext(args: {'flavor': 'staging', 'retries': 3});
    expect(PresetContext(launch).args, {'flavor': 'staging', 'retries': 3});
    expect(LaunchContext().args, isEmpty);
  });

  test('fails when a wrapper was registered but the app was not wrapped', () {
    final launch = LaunchContext();
    PresetContext(launch).wrapApp((app) => app);
    expect(
      launch.expectWrapped,
      throwsA(
        isA<TestFailure>().having(
          (e) => e.message,
          'message',
          contains('ctx.wrap'),
        ),
      ),
    );
  });

  test('does not fail without wrappers', () {
    LaunchContext().expectWrapped();
  });

  test('checks every launch, not only the first', () {
    final launch = LaunchContext();
    PresetContext(launch).wrapApp((app) => app);
    launch
      ..wrap(const SizedBox())
      ..expectWrapped();
    // A second launch that does not wrap.
    expect(launch.expectWrapped, throwsA(isA<TestFailure>()));
  });

  test('ignores wrappers the launch function registers itself', () {
    final launch = LaunchContext()..wrapApp((app) => app);
    launch.expectWrapped();
  });
}
