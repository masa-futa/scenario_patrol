import 'package:flutter/widgets.dart';

/// Passed to the launch function (`@ScenarioLaunch`) by generated tests.
class LaunchContext {
  /// Creates a context. Generated code fills it from `scenario_patrol.yaml`.
  LaunchContext({this.locale, this.args = const {}});

  /// The app locale configured with `app.locale`, or null when not set.
  ///
  /// The launch function decides how to apply it, for example by passing it
  /// to `MaterialApp.locale`.
  final String? locale;

  /// Arguments for the launch function. Always empty in v0.1.
  final Map<String, Object?> args;

  final List<Widget Function(Widget app)> _wrappers = [];

  /// Registers a wrapper that [wrap] applies to the app widget.
  ///
  /// Presets use this to inject fakes. Presets arrive in v0.3; in v0.1 no
  /// wrapper is registered unless you add one yourself.
  void wrapApp(Widget Function(Widget app) wrapper) => _wrappers.add(wrapper);

  /// Applies every registered wrapper to [app], in registration order.
  Widget wrap(Widget app) {
    var result = app;
    for (final wrapper in _wrappers) {
      result = wrapper(result);
    }
    return result;
  }
}
