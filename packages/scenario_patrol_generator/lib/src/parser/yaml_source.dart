import 'package:source_span/source_span.dart';
import 'package:yaml/yaml.dart';

import '../validator/diagnostic.dart';
import '../validator/messages.dart';

/// A YAML file parsed into a syntax tree whose nodes keep their source spans.
class YamlSource {
  YamlSource(this.path, this.content, this.file, this.root);

  /// Path relative to the project root, with `/` separators.
  final String path;
  final String content;
  final SourceFile file;

  /// Null when the file could not be parsed.
  final YamlNode? root;

  /// The text of the 0-based [line], without the line break.
  String lineText(int line) {
    final start = file.getOffset(line);
    final end = line + 1 < file.lines ? file.getOffset(line + 1) : file.length;
    return file.getText(start, end).replaceAll(RegExp(r'[\r\n]+$'), '');
  }
}

/// Parses [content]. Mistakes that YAML itself accepts but that are almost
/// always typos (full-width spaces and colons, unquoted `${...}` in flow
/// maps) are reported first, with a clearer message than YAML would give.
YamlSource parseYaml(
  String path,
  String content,
  Diagnostics diags,
  Messages msg, {
  bool allowEmpty = false,
}) {
  final file = SourceFile.fromString(content, url: Uri.file(path));
  final before = diags.errorCount;
  _preflight(file, diags, msg);
  if (diags.errorCount > before) return YamlSource(path, content, file, null);

  try {
    final root = loadYamlNode(content, sourceUrl: Uri.file(path));
    if (root is YamlScalar && root.value == null) {
      if (allowEmpty) return YamlSource(path, content, file, null);
      diags.error(msg.emptyFile, path: path);
      return YamlSource(path, content, file, null);
    }
    return YamlSource(path, content, file, root);
  } on YamlException catch (e) {
    final span = e.span;
    diags.error(
      msg.yamlSyntax(e.message),
      span: span == null ? null : file.span(span.start.offset, span.end.offset),
      path: path,
    );
    return YamlSource(path, content, file, null);
  }
}

/// `key：` written with a full-width colon where `key:` was meant: only at
/// key position (followed by a space or the end of the line), so text such as
/// `案内：確認` is left alone.
final _fullWidthColon = RegExp(r'^\s*(?:-\s*)?[^\s:#"]+：(?:\s|$)');
final _unquotedVariable = RegExp(r'[{,]\s*[A-Za-z_]\w*\s*:\s*(\$\{)');

/// A key line that starts a block scalar (`text: |`, `text: >-`).
final _blockScalarStart = RegExp(r'(?:^|[\s:-])[|>][-+0-9]*\s*(?:#.*)?$');

void _preflight(SourceFile file, Diagnostics diags, Messages msg) {
  int? blockIndent;
  // The quote of a string that continues onto the next line, if any.
  String? openQuote;
  for (var line = 0; line < file.lines; line++) {
    final start = file.getOffset(line);
    final end = line + 1 < file.lines ? file.getOffset(line + 1) : file.length;
    final text = file.getText(start, end).replaceAll(RegExp(r'[\r\n]+$'), '');
    final indent = text.length - text.trimLeft().length;

    // Lines inside a block scalar are text, not structure.
    if (blockIndent != null) {
      if (text.trim().isEmpty || indent > blockIndent) continue;
      blockIndent = null;
    }
    if (openQuote == null && text.trimLeft().startsWith('#')) continue;

    // Quoted strings and comments are text: blank them out, keeping offsets.
    final (masked, quoteAtEnd) = _maskTextParts(text, openQuote);
    openQuote = quoteAtEnd;
    if (_blockScalarStart.hasMatch(masked.trimRight())) blockIndent = indent;

    // A full-width space in the indentation, right after "-", or right after
    // the colon of a key (`name:　value` would be read as one string).
    final structural = RegExp(r'^[ 　]*　|^\s*-　|^\s*(?:-\s*)?[^\s:#]+:　');
    final m = structural.firstMatch(masked);
    if (m != null) {
      final at = start + masked.indexOf('　', m.start);
      diags.error(msg.fullWidthSpace, span: file.span(at, at + 1));
      continue;
    }

    final colon = _fullWidthColon.firstMatch(masked);
    if (colon != null) {
      final at = start + masked.indexOf('：', colon.start);
      diags.error(msg.fullWidthColon, span: file.span(at, at + 1));
      continue;
    }

    final variable = _unquotedVariable.firstMatch(masked);
    if (variable != null) {
      final at = start + variable.start + variable.group(0)!.length - 2;
      final close = text.indexOf('}', at - start);
      diags.error(
        msg.unquotedVariable,
        span: file.span(at, close < 0 ? at + 2 : start + close + 1),
      );
    }
  }
}

/// [line] with quoted strings and a trailing comment replaced by spaces.
///
/// A quote only opens a string where a YAML scalar can start (line start,
/// after whitespace or `[ { , :`), so the apostrophe in `it's` is not one.
///
/// [openQuote] is the quote of a string that started on an earlier line; the
/// quote still open at the end of [line] is returned with the result.
(String, String?) _maskTextParts(String line, String? openQuote) {
  final out = StringBuffer();
  var quote = openQuote;
  for (var i = 0; i < line.length; i++) {
    final c = line[i];
    final prev = i == 0 ? '' : line[i - 1];
    if (quote != null) {
      out.write(' ');
      if (quote == '"' && c == r'\' && i + 1 < line.length) {
        out.write(' ');
        i++;
      } else if (c == quote) {
        if (quote == "'" && i + 1 < line.length && line[i + 1] == "'") {
          out.write(' ');
          i++;
        } else {
          quote = null;
        }
      }
      continue;
    }
    if ((c == '"' || c == "'") && _startsScalar(line, i)) {
      quote = c;
      out.write(' ');
    } else if (c == '#' && (prev.isEmpty || RegExp(r'\s').hasMatch(prev))) {
      out.write(' ' * (line.length - i));
      break;
    } else {
      out.write(c);
    }
  }
  return (out.toString(), quote);
}

/// Whether a scalar can start at [i]: at the start of the line, after
/// `[` `{` `,`, or after a key's `:` or a list's `-` followed by a space.
/// A quote anywhere else is part of a plain scalar (`Press " to continue`).
bool _startsScalar(String line, int i) {
  var j = i - 1;
  while (j >= 0 && (line[j] == ' ' || line[j] == '\t')) {
    j--;
  }
  if (j < 0) return true;
  final c = line[j];
  if (c == '[' || c == '{' || c == ',') return true;
  final spaced = j < i - 1;
  if (c == ':' && spaced) return true;
  if (c == '-' && spaced) {
    // A list marker: only indentation or other markers before it.
    return line.substring(0, j).trim().replaceAll('-', '').trim().isEmpty;
  }
  return false;
}
