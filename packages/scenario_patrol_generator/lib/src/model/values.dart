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

/// A piece of text: literal parts and `--dart-define` values.
///
/// File variables (`${name}`) are expanded at generation time, so only
/// `${env.NAME}` remains as a run-time value.
class DartText implements DartValue {
  DartText(this.parts);
  final List<TextPart> parts;

  Set<String> get env => {
    for (final p in parts)
      if (p is EnvPart) p.name,
  };

  @override
  String toDart(EmitContext ctx) {
    if (parts.length == 1 && parts.single is EnvPart) {
      return envConstName((parts.single as EnvPart).name);
    }
    final buffer = StringBuffer("'");
    for (final p in parts) {
      switch (p) {
        case LiteralPart(:final text):
          buffer.write(escapeDartString(text));
        case EnvPart(:final name):
          buffer.write('\${${envConstName(name)}}');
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
