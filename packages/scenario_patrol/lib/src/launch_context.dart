import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Passed to the launch function (`@ScenarioLaunch`) by generated tests.
class LaunchContext {
  /// Creates a context. Generated code fills it from `scenario_patrol.yaml`
  /// and the scenario's `app.args`.
  LaunchContext({this.locale, this.args = const {}});

  /// The app locale configured with `app.locale`, or null when not set.
  ///
  /// The launch function decides how to apply it, for example by passing it
  /// to `MaterialApp.locale`.
  final String? locale;

  /// Arguments for the launch function, from `app.args` in the scenario
  /// file: the file's values, then the scenario's, which win key by key.
  /// Empty when neither sets any.
  ///
  /// Values are `String`, `int`, `double` or `bool`, as written in YAML. The
  /// launch function decides what they mean, for example
  /// `ctx.args['flavor'] as String? ?? 'production'`.
  final Map<String, Object?> args;

  final List<Widget Function(Widget app)> _wrappers = [];
  var _fromPresets = false;
  var _wrapped = false;

  /// Registers a wrapper that [wrap] applies to the app widget.
  ///
  /// Presets (`given:`) register theirs through [PresetContext.wrapApp], to
  /// inject fakes.
  void wrapApp(Widget Function(Widget app) wrapper) => _wrappers.add(wrapper);

  /// Applies every registered wrapper to [app], in registration order.
  ///
  /// The launch function calls this on the app widget, so that presets can
  /// wrap it: `await $.pumpWidgetAndSettle(ctx.wrap(const MyApp()));`.
  Widget wrap(Widget app) {
    _wrapped = true;
    var result = app;
    for (final wrapper in _wrappers) {
      result = wrapper(result);
    }
    return result;
  }

  /// Fails if a preset registered a wrapper but the app was launched without
  /// [wrap], which would leave the preset's fakes out without a word.
  ///
  /// Generated tests call this right after each launch in a file that uses
  /// presets. Each call checks the launch since the previous one, so a
  /// second launch that skips [wrap] fails too. Wrappers the launch
  /// function registers itself are not checked.
  void expectWrapped() {
    final missed = _fromPresets && !_wrapped;
    _wrapped = false;
    if (missed) {
      fail(
        'A preset (given:) registered a wrapper with wrapApp, but the launch '
        'function did not pass the app through ctx.wrap(...), so the '
        'wrapper was not applied.',
      );
    }
  }
}

/// Passed to a preset (`@ScenarioPreset`) by generated tests, before the app
/// is launched.
class PresetContext {
  /// Creates a context whose wrappers go to [launch].
  PresetContext(this._launch);

  final LaunchContext _launch;

  /// The app locale configured with `app.locale`, or null when not set.
  String? get locale => _launch.locale;

  /// The scenario's launch arguments (`app.args`), the same values the
  /// launch function receives as [LaunchContext.args].
  Map<String, Object?> get args => _launch.args;

  /// Registers a wrapper for the app widget, applied when the launch
  /// function calls `ctx.wrap(...)` (or by generated code with
  /// `app.launch: widget`). Presets use it to inject fakes:
  /// `ctx.wrapApp((app) => ProviderScope(overrides: [...], child: app))`.
  void wrapApp(Widget Function(Widget app) wrapper) {
    _launch
      .._fromPresets = true
      ..wrapApp(wrapper);
  }
}
