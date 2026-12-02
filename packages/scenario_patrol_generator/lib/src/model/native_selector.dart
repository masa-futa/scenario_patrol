import '../emitter/emit_context.dart';
import 'values.dart';

/// Which Patrol selector type a native call takes.
enum NativeTarget {
  /// `MobileSelector` (Android and iOS), for `$.platform.mobile`.
  mobile,

  /// `AndroidSelector`, for `$.platform.android`.
  android,

  /// `IOSSelector`, for `$.platform.ios`.
  ios,
}

/// A selector for OS UI, passed to `$.platform` methods.
///
/// Either [common] keys that work on both platforms (`text`, `textContains`,
/// `id`, `index`), or separate [android] / [ios] fields written with the
/// field names of Patrol's `AndroidSelector` / `IOSSelector`.
class NativeSelector {
  NativeSelector.common(Map<String, DartValue> this.common, this.env)
    : android = null,
      ios = null;

  NativeSelector.perPlatform(this.android, this.ios, this.env) : common = null;

  final Map<String, DartValue>? common;
  final Map<String, DartValue>? android;
  final Map<String, DartValue>? ios;

  /// `--dart-define` values used in the selector.
  final Set<String> env;

  static const _androidNames = {
    'text': 'text',
    'textContains': 'textContains',
    'id': 'resourceName',
    'index': 'instance',
  };
  static const _iosNames = {
    'text': 'text',
    'textContains': 'textContains',
    'id': 'identifier',
    'index': 'instance',
  };

  /// The `AndroidSelector` fields, or null if none were given.
  Map<String, DartValue>? get androidFields => common == null
      ? android
      : {for (final e in common!.entries) _androidNames[e.key]!: e.value};

  /// The `IOSSelector` fields, or null if none were given.
  Map<String, DartValue>? get iosFields => common == null
      ? ios
      : {for (final e in common!.entries) _iosNames[e.key]!: e.value};

  String toDart(NativeTarget target, EmitContext ctx) {
    String build(String type, Map<String, DartValue> fields) =>
        '$type(${fields.entries.map((e) => '${e.key}: ${e.value.toDart(ctx)}').join(', ')})';
    final a = androidFields;
    final i = iosFields;
    switch (target) {
      case NativeTarget.android:
        return build('AndroidSelector', a!);
      case NativeTarget.ios:
        return build('IOSSelector', i!);
      case NativeTarget.mobile:
        return 'MobileSelector(${[if (a != null) 'android: ${build('AndroidSelector', a)}', if (i != null) 'ios: ${build('IOSSelector', i)}'].join(', ')})';
    }
  }
}
