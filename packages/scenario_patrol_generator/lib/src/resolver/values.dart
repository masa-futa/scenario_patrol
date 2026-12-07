import 'package:source_span/source_span.dart';
import 'package:yaml/yaml.dart';

import '../model/values.dart';
import '../validator/diagnostic.dart';
import '../validator/messages.dart';

/// Reads typed values from YAML nodes, reporting what is wrong with them.
///
/// Every method returns null after reporting an error, so callers can keep
/// going and report the next mistake too.
class ValueReader {
  ValueReader(
    this.diags,
    this.msg, {
    this.vars = const {},
    this.params = const {},
    this.flow,
    this.example,
  });

  final Diagnostics diags;
  final Messages msg;

  /// File variables (`vars`), expanded at generation time.
  final Map<String, String> vars;

  /// Inside a flow, its parameters, each with whether some caller passes it
  /// a `--dart-define` value. They are run-time values, and a parameter
  /// wins over a file variable of the same name.
  final Map<String, bool> params;

  /// The flow being read, if any.
  final String? flow;

  /// The `examples` row being read, for `${example.column}`; null outside a
  /// scenario with examples.
  final ExampleRow? example;

  /// This reader, reading `${example.column}` from [row].
  ValueReader withExample(ExampleRow? row) => ValueReader(
    diags,
    msg,
    vars: vars,
    params: params,
    flow: flow,
    example: row,
  );

  YamlMap? map(YamlNode node, String what) {
    if (node is YamlMap) return node;
    diags.error(msg.expectedMap(what), span: _span(node));
    return null;
  }

  YamlList? list(YamlNode node, String what) {
    if (node is YamlList) return node;
    diags.error(msg.expectedList(what), span: _span(node));
    return null;
  }

  /// A plain string. Numbers and booleans are read as written (`0123` stays
  /// `0123`), because YAML users rarely mean them as numbers here.
  String? string(YamlNode node, String what) {
    if (node is YamlScalar && node.value != null) {
      final v = node.value;
      // In a flow map (`{ pin: 123 }`) the span can end with spaces.
      return v is String ? v : node.span.text.trim();
    }
    diags.error(msg.expectedString(what), span: _span(node));
    return null;
  }

  List<String>? stringList(YamlNode node, String what) {
    final l = list(node, what);
    if (l == null) return null;
    final result = <String>[];
    for (final item in l.nodes) {
      final s = string(item, what);
      if (s != null) result.add(s);
    }
    return result;
  }

  bool? boolean(YamlNode node, String what) {
    if (node is YamlScalar && node.value is bool) return node.value as bool;
    diags.error(msg.expectedBool(what), span: _span(node));
    return null;
  }

  int? nonNegativeInt(YamlNode node, String what) {
    if (node is YamlScalar && node.value is int && (node.value as int) >= 0) {
      return node.value as int;
    }
    diags.error(msg.expectedInt(what), span: _span(node));
    return null;
  }

  /// A finite number. YAML reads `.inf` and `.nan` as numbers, but Dart has
  /// no literal for them.
  num? number(YamlNode node, String what) {
    if (node is YamlScalar && node.value is num) {
      final n = node.value as num;
      if (n.isFinite) return n;
      diags.error(msg.expectedFiniteNumber(what), span: _span(node));
      return null;
    }
    diags.error(msg.expectedNumber(what), span: _span(node));
    return null;
  }

  /// A finite number above zero.
  num? positiveNumber(YamlNode node, String what) {
    if (node is YamlScalar && node.value is num) {
      final n = node.value as num;
      if (n.isFinite && n > 0) return n;
      if (!n.isFinite) {
        diags.error(msg.expectedFiniteNumber(what), span: _span(node));
        return null;
      }
    }
    diags.error(msg.expectedPositiveNumber(what), span: _span(node));
    return null;
  }

  static final _duration = RegExp(r'^(\d+(?:\.\d+)?)\s*(ms|s|m)$');

  DurationValue? duration(YamlNode node) {
    final raw = node is YamlScalar ? node.span.text.trim() : '';
    final text = node is YamlScalar && node.value is String
        ? (node.value as String).trim()
        : raw;
    final m = _duration.firstMatch(text);
    if (m == null) {
      diags.error(msg.invalidDuration(text), span: _span(node));
      return null;
    }
    final amount = double.parse(m.group(1)!);
    final factor = switch (m.group(2)) {
      'ms' => 1,
      's' => 1000,
      _ => 60000,
    };
    return DurationValue((amount * factor).round());
  }

  /// One of [options], written as is.
  String? choice(YamlNode node, List<String> options) {
    final value = node is YamlScalar ? node.value : null;
    if (value is String && options.contains(value)) return value;
    final text = value?.toString() ?? (node is YamlScalar ? '' : '');
    diags.error(
      msg.invalidChoice(text, options),
      span: _span(node),
      suggestions: value is String ? suggest(value, options) : const [],
    );
    return null;
  }

  static final _variable = RegExp(r'\$\{([^}]*)\}');
  static final _envName = RegExp(r'^env\.([A-Za-z_][A-Za-z0-9_]*)$');
  static final _varName = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');
  // Any column name a row can have, such as `${example.ケース}`.
  static final _exampleName = RegExp(r'^example\.(.+)$');

  /// A scenario name: `${example.column}` is expanded, and anything else is
  /// kept as written.
  String? name(YamlNode node, String what) {
    final raw = string(node, what);
    if (raw == null) return null;
    var ok = true;
    final name = raw.replaceAllMapped(_variable, (m) {
      final column = _exampleName.firstMatch(m.group(1)!.trim())?.group(1);
      if (column == null) return m.group(0)!;
      final value = _exampleValue(node, m.group(0)!, column);
      if (value == null) ok = false;
      return value ?? '';
    });
    return ok ? name : null;
  }

  /// The value of [column] in the current `examples` row, or null after
  /// reporting why there is none. [written] is the `${...}` in [node].
  String? _exampleValue(YamlNode node, String written, String column) {
    final row = example;
    if (row == null) {
      diags.error(
        msg.exampleOutsideExamples(column),
        span: _subSpan(node, written),
      );
      return null;
    }
    // The rows could not be read; that is reported already.
    if (row.unread) return '';
    final value = row.values[column];
    // A value that could not be read is reported already.
    if (value == null && row.unreadColumns.contains(column)) return '';
    if (value == null) {
      diags.error(
        msg.exampleColumnMissing(column, row.number, row.line),
        span: _subSpan(node, written),
        suggestions: suggest(column, row.values.keys),
      );
    }
    return value;
  }

  /// Text that may contain `${name}` (file variables), `${env.NAME}` and
  /// `${example.column}`.
  DartText? text(YamlNode node, String what) {
    final raw = string(node, what);
    if (raw == null) return null;
    final parts = <TextPart>[];
    var ok = true;
    var last = 0;
    void literal(String s) {
      if (s.isEmpty) return;
      if (parts.isNotEmpty && parts.last is LiteralPart) {
        parts.add(LiteralPart((parts.removeLast() as LiteralPart).text + s));
      } else {
        parts.add(LiteralPart(s));
      }
    }

    for (final m in _variable.allMatches(raw)) {
      literal(raw.substring(last, m.start));
      last = m.end;
      final expression = m.group(1)!.trim();
      final env = _envName.firstMatch(expression);
      final column = _exampleName.firstMatch(expression)?.group(1);
      if (env != null) {
        parts.add(EnvPart(env.group(1)!));
      } else if (column != null) {
        final value = _exampleValue(node, m.group(0)!, column);
        if (value == null) {
          ok = false;
        } else {
          literal(value);
        }
      } else if (params[expression] case final secret?) {
        parts.add(ParamPart(expression, secret: secret));
      } else if (_varName.hasMatch(expression)) {
        final value = vars[expression];
        if (value == null) {
          ok = false;
          diags.error(
            flow == null
                ? msg.undefinedVariable(expression)
                : msg.undefinedInFlow(expression, flow!),
            span: _subSpan(node, m.group(0)!),
            suggestions: suggest(expression, {...params.keys, ...vars.keys}),
          );
        } else {
          literal(value);
        }
      } else {
        ok = false;
        diags.error(
          msg.invalidVariable(expression),
          span: _subSpan(node, m.group(0)!),
        );
      }
    }
    final rest = raw.substring(last);
    if (rest.contains(r'${')) {
      ok = false;
      diags.error(msg.unclosedVariable, span: _subSpan(node, r'${'));
    }
    literal(rest);
    if (!ok) return null;
    if (parts.isEmpty) parts.add(LiteralPart(''));
    return DartText(parts);
  }

  FileSpan? _span(YamlNode node) =>
      node.span is FileSpan ? node.span as FileSpan : null;

  /// The span of [needle] inside [node], or the whole node if not found.
  FileSpan? _subSpan(YamlNode node, String needle) {
    final span = _span(node);
    if (span == null) return null;
    final at = span.text.indexOf(needle);
    if (at < 0) return span;
    return span.file.span(
      span.start.offset + at,
      span.start.offset + at + needle.length,
    );
  }
}

/// One row of a scenario's `examples`: column names and their values.
class ExampleRow {
  ExampleRow(
    this.values, {
    required this.number,
    required this.line,
    this.unreadColumns = const {},
  }) : unread = false;

  /// Stands in for rows that could not be read, so that the scenario's
  /// steps are still checked; any column is accepted.
  ExampleRow.unread()
    : values = const {},
      unreadColumns = const {},
      number = 0,
      line = 0,
      unread = true;

  final Map<String, String> values;

  /// Columns the row has, but whose values could not be read.
  final Set<String> unreadColumns;

  /// 1-based position in `examples`.
  final int number;

  /// 1-based line in the YAML file.
  final int line;

  final bool unread;
}

/// The span of [node], for diagnostics.
FileSpan? spanOf(YamlNode node) =>
    node.span is FileSpan ? node.span as FileSpan : null;

/// Checks a map's keys: reports unknown keys (with close matches), keys that
/// arrive in a later version, and missing required keys.
///
/// Returns false if anything was reported.
bool checkKeys(
  YamlMap map,
  Diagnostics diags,
  Messages msg, {
  required String where,
  required Iterable<String> allowed,
  Iterable<String> required = const [],
  Map<String, String> planned = const {},
}) {
  var ok = true;
  for (final keyNode in map.nodes.keys) {
    final key = (keyNode as YamlNode).value?.toString() ?? '';
    if (allowed.contains(key)) continue;
    ok = false;
    final stage = planned[key];
    if (stage != null) {
      diags.error(msg.notYetSupported('"$key"', stage), span: spanOf(keyNode));
    } else {
      diags.error(
        msg.unknownKey(key, where),
        span: spanOf(keyNode),
        suggestions: suggest(key, allowed),
      );
    }
  }
  for (final key in required) {
    if (!map.containsKey(key)) {
      ok = false;
      diags.error(msg.missingKey(key, where), span: _keySpan(map));
    }
  }
  return ok;
}

/// The node for [key] in [map], if present.
YamlNode? nodeFor(YamlMap map, String key) => map.nodes[key];

FileSpan? _keySpan(YamlMap map) {
  final span = spanOf(map);
  if (span == null) return null;
  // Point at the first line of the map rather than the whole block.
  final line = span.start.line;
  final end = line + 1 < span.file.lines
      ? span.file.getOffset(line + 1) - 1
      : span.file.length;
  return span.file.span(
    span.start.offset,
    end.clamp(span.start.offset, span.end.offset),
  );
}
