import '../model/values.dart';
import 'emit_context.dart';

/// Dart code for a new `LaunchContext` with the configured locale and [args]
/// (`app.args`).
String newLaunchContext(
  EmitContext ctx, [
  Map<String, DartValue> args = const {},
]) {
  final locale = ctx.locale;
  final named = [
    if (locale != null) 'locale: ${dartString(locale)}',
    if (args.isNotEmpty)
      'args: {${[for (final MapEntry(:key, :value) in args.entries) '${dartString(key)}: ${value.toDart(ctx)}'].join(', ')}}',
  ];
  return 'LaunchContext(${named.join(', ')})';
}
