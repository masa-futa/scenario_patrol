import 'dart:math' as math;

import 'package:source_span/source_span.dart';

/// How serious a [Diagnostic] is. Any error stops generation.
enum Severity { error, warning }

/// One problem found in the inputs, with where it is and how to fix it.
class Diagnostic {
  Diagnostic(
    this.severity,
    this.message, {
    this.span,
    this.path,
    this.hint,
    this.suggestions = const [],
  });

  final Severity severity;
  final String message;

  /// Where the problem is. Null for problems that have no position, such as
  /// a missing file; [path] names the file then.
  final FileSpan? span;
  final String? path;

  /// How to fix the problem, when the message alone does not say.
  final String? hint;

  /// Close matches for a misspelled name.
  final List<String> suggestions;

  /// The file the problem is in, relative to the project root with `/`
  /// separators, as the pipeline names files (not URI-encoded: a span's
  /// URL writes `bad name.yaml` as `bad%20name.yaml`). Null when unknown.
  String? get file {
    final url = span?.sourceUrl;
    if (url == null) return path;
    return url.scheme == 'file' || url.scheme.isEmpty
        ? url.toFilePath(windows: false)
        : url.path;
  }

  String get location {
    final s = span;
    if (s == null) return path ?? '';
    return '${s.sourceUrl?.path ?? path}:${s.start.line + 1}:${s.start.column + 1}';
  }
}

/// Collects every [Diagnostic]; validation never stops at the first one.
///
/// The same problem at the same place is kept once: the steps of a scenario
/// with `examples` are checked once per row.
class Diagnostics {
  final List<Diagnostic> all = [];

  bool get hasErrors => all.any((d) => d.severity == Severity.error);
  int get errorCount => all.where((d) => d.severity == Severity.error).length;
  int get warningCount =>
      all.where((d) => d.severity == Severity.warning).length;

  void error(
    String message, {
    FileSpan? span,
    String? path,
    String? hint,
    List<String> suggestions = const [],
  }) => _add(
    Diagnostic(
      Severity.error,
      message,
      span: span,
      path: path,
      hint: hint,
      suggestions: suggestions,
    ),
  );

  void warning(
    String message, {
    FileSpan? span,
    String? path,
    String? hint,
    List<String> suggestions = const [],
  }) => _add(
    Diagnostic(
      Severity.warning,
      message,
      span: span,
      path: path,
      hint: hint,
      suggestions: suggestions,
    ),
  );

  void addAll(Diagnostics other) => all.addAll(other.all);

  /// Adds the diagnostics in [other] that are not here yet. A flow is
  /// checked once for each file that includes it, and its problems are
  /// reported once.
  void addAllNew(Diagnostics other) => other.all.forEach(_add);

  void _add(Diagnostic d) {
    final repeated = all.any(
      (o) =>
          o.severity == d.severity &&
          o.message == d.message &&
          o.path == d.path &&
          o.span?.sourceUrl == d.span?.sourceUrl &&
          o.span?.start.offset == d.span?.start.offset &&
          o.span?.end.offset == d.span?.end.offset,
    );
    if (!repeated) all.add(d);
  }

  /// Diagnostics ordered by file, line and column, so output is stable.
  List<Diagnostic> get sorted {
    final list = [...all];
    list.sort((a, b) {
      final byPath = a.location
          .split(':')
          .first
          .compareTo(b.location.split(':').first);
      if (byPath != 0) return byPath;
      final la = a.span?.start.offset ?? -1;
      final lb = b.span?.start.offset ?? -1;
      return la.compareTo(lb);
    });
    return list;
  }
}

/// Formats a diagnostic for the terminal:
///
/// ```
/// e2e/scenarios/login.yaml:18:14 error
///   Identifier "login_sumbit" is not in test_ids.yaml.
///   Did you mean: login_submit
///
///   17 |       - enterText: ...
///   18 |       - tap: login_sumbit
///      |              ^^^^^^^^^^^^
/// ```
String formatDiagnostic(Diagnostic d, {required String didYouMean}) {
  final out = StringBuffer();
  out.writeln('${d.location} ${d.severity.name}');
  for (final line in d.message.split('\n')) {
    out.writeln('  $line');
  }
  if (d.suggestions.isNotEmpty) {
    out.writeln('  $didYouMean: ${d.suggestions.join(', ')}');
  }
  if (d.hint != null) {
    for (final line in d.hint!.split('\n')) {
      out.writeln('  $line');
    }
  }
  final span = d.span;
  if (span != null) {
    out.writeln();
    out.write(_codeFrame(span));
  }
  return out.toString();
}

/// The file a diagnostic is about, relative to the project root with `/`
/// separators, or null if it has none.
String? diagnosticFile(Diagnostic d) {
  final url = d.span?.sourceUrl;
  if (url == null) return d.path;
  return Uri.decodeComponent(url.path);
}

/// A diagnostic as it appears in `--format json` (see docs/design.md, "JSON
/// output"). Every key is always present; lines and columns count from 1,
/// and the end is the position just after the last character.
Map<String, Object?> diagnosticToJson(Diagnostic d) {
  final span = d.span;
  return {
    'severity': d.severity.name,
    'message': d.message,
    'hint': d.hint,
    'suggestions': d.suggestions,
    'file': diagnosticFile(d),
    'line': span == null ? null : span.start.line + 1,
    'column': span == null ? null : span.start.column + 1,
    'endLine': span == null ? null : span.end.line + 1,
    'endColumn': span == null ? null : span.end.column + 1,
    'source': span == null ? null : _lineText(span.file, span.start.line),
  };
}

String _codeFrame(FileSpan span) {
  final file = span.file;
  final line = span.start.line;
  final first = math.max(0, line - 1);
  final width = '${line + 1}'.length;
  final out = StringBuffer();
  for (var i = first; i <= line; i++) {
    out.writeln('  ${'${i + 1}'.padLeft(width)} | ${_lineText(file, i)}');
  }
  final text = _lineText(file, line);
  final start = math.min(span.start.column, text.length);
  final end = span.end.line == line
      ? math.min(span.end.column, text.length)
      : text.length;
  // Wide characters (Japanese and others) take two terminal columns.
  final pad = displayWidth(text.substring(0, start));
  final length = math.max(1, displayWidth(text.substring(start, end)));
  out.writeln('  ${' ' * width} | ${' ' * pad}${'^' * length}');
  return out.toString();
}

/// Terminal columns [text] takes, counting East Asian wide characters as 2.
int displayWidth(String text) {
  var width = 0;
  for (final rune in text.runes) {
    final wide =
        (rune >= 0x1100 && rune <= 0x115F) ||
        (rune >= 0x2E80 && rune <= 0xA4CF) ||
        (rune >= 0xAC00 && rune <= 0xD7A3) ||
        (rune >= 0xF900 && rune <= 0xFAFF) ||
        (rune >= 0xFE30 && rune <= 0xFE4F) ||
        (rune >= 0xFF00 && rune <= 0xFF60) ||
        (rune >= 0xFFE0 && rune <= 0xFFE6) ||
        (rune >= 0x1F300 && rune <= 0x1FAFF) ||
        (rune >= 0x20000 && rune <= 0x3FFFD);
    width += wide ? 2 : 1;
  }
  return width;
}

String _lineText(SourceFile file, int line) {
  final start = file.getOffset(line);
  final end = line + 1 < file.lines ? file.getOffset(line + 1) : file.length;
  return file.getText(start, end).replaceAll(RegExp(r'[\r\n]+$'), '');
}

/// Close matches for [input] among [candidates], by edit distance.
List<String> suggest(String input, Iterable<String> candidates) {
  final lower = input.toLowerCase();
  final threshold = math.max(1, (input.length / 4).ceil());
  final scored = <(String, int)>[];
  for (final c in candidates) {
    if (c == input) continue;
    final d = _distance(lower, c.toLowerCase());
    if (d <= threshold || c.toLowerCase() == lower) scored.add((c, d));
  }
  scored.sort((a, b) {
    final byDistance = a.$2.compareTo(b.$2);
    return byDistance != 0 ? byDistance : a.$1.compareTo(b.$1);
  });
  return [for (final s in scored.take(3)) s.$1];
}

int _distance(String a, String b) {
  var previous = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final current = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      current[j] = math.min(
        math.min(current[j - 1] + 1, previous[j] + 1),
        previous[j - 1] + cost,
      );
    }
    previous = current;
  }
  return previous[b.length];
}
