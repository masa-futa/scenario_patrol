import '../emitter/emit_context.dart';

/// A value from YAML that becomes a Dart expression.
abstract class DartValue {
  String toDart(EmitContext ctx);
}

/// Dart code written as is: numbers, booleans, enum values.
class DartLiteral implements DartValue {
  DartLiteral(this.code);
  final String code;

  @override
  String toDart(EmitContext ctx) => code;
}

/// A [Duration], from YAML such as `500ms`, `10s` or `2m`.
class DurationValue implements DartValue {
  DurationValue(this.milliseconds);
  final int milliseconds;

  @override
  String toDart(EmitContext ctx) {
    if (milliseconds % 60000 == 0 && milliseconds != 0) {
      return 'Duration(minutes: ${milliseconds ~/ 60000})';
    }
    if (milliseconds % 1000 == 0) {
      return 'Duration(seconds: ${milliseconds ~/ 1000})';
    }
    return 'Duration(milliseconds: $milliseconds)';
  }
}

/// A list literal.
class DartList implements DartValue {
  DartList(this.items);
  final List<DartValue> items;

  @override
  String toDart(EmitContext ctx) =>
      '[${items.map((i) => i.toDart(ctx)).join(', ')}]';
}

/// A piece of text: literal parts, `--dart-define` values and, inside a
/// flow, the flow's parameters.
///
/// File variables (`${name}`) are expanded at generation time, so only
/// `${env.NAME}` and flow parameters remain as run-time values.
class DartText implements DartValue {
  DartText(this.parts);
  final List<TextPart> parts;

  /// Where run-time values that may be secret come from: `NAME` for each
  /// `${env.NAME}`, and [secretParamMarker] for each flow parameter that a
  /// caller passes such a value to. Steps decide from it whether to keep
  /// the value out of logs and failure messages; [dartDefines] keeps only
  /// the `--dart-define` names.
  Set<String> get env => {
    for (final p in parts)
      if (p is EnvPart)
        p.name
      else if (p is ParamPart && p.secret)
        secretParamMarker(p.name),
  };

  @override
  String toDart(EmitContext ctx) {
    if (parts.length == 1) {
      switch (parts.single) {
        case EnvPart(:final name):
          return envConstName(name);
        case ParamPart(:final name):
          return flowParamName(name);
        case LiteralPart():
      }
    }
    final buffer = StringBuffer("'");
    for (final p in parts) {
      switch (p) {
        case LiteralPart(:final text):
          buffer.write(escapeDartString(text));
        case EnvPart(:final name):
          buffer.write('\${${envConstName(name)}}');
        case ParamPart(:final name):
          buffer.write('\${${flowParamName(name)}}');
      }
    }
    buffer.write("'");
    return buffer.toString();
  }
}

sealed class TextPart {}

class LiteralPart extends TextPart {
  LiteralPart(this.text);
  final String text;
}

class EnvPart extends TextPart {
  EnvPart(this.name);
  final String name;
}

/// `${name}` inside a flow, where `name` is one of the flow's parameters.
class ParamPart extends TextPart {
  ParamPart(this.name, {required this.secret});
  final String name;

  /// Whether some caller passes a `--dart-define` value to it.
  final bool secret;
}

/// How a secret flow parameter appears in [DartText.env]. It cannot be
/// mistaken for a `--dart-define` name, which has no `$`.
String secretParamMarker(String param) => '\${$param}';

/// The `--dart-define` names in [env], without [secretParamMarker]s.
Set<String> dartDefines(Iterable<String> env) => {
  for (final name in env)
    if (!name.startsWith(r'${')) name,
};

/// The Dart parameter that holds the flow parameter [name]. The prefix
/// keeps it from hiding anything the flow's code uses (import prefixes,
/// `$`, the `_env_` constants).
String flowParamName(String name) => '_p_$name';

/// The generated function for the flow [name].
String flowFunctionName(String name) => '_flow_$name';

/// The name of the generated constant that holds `--dart-define=NAME`.
String envConstName(String name) => '_env_$name';

/// [text] as a single-quoted Dart string literal.
String dartString(String text) => "'${escapeDartString(text)}'";

String escapeDartString(String text) => text
    .replaceAll(r'\', r'\\')
    .replaceAll("'", r"\'")
    .replaceAll(r'$', r'\$')
    .replaceAll('\n', r'\n')
    .replaceAll('\r', r'\r')
    .replaceAll('\t', r'\t');
