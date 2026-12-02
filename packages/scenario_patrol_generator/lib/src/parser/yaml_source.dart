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

final _fullWidthColon = RegExp(r'^\s*(?:-\s*)?[^\s:#"]+：');
final _unquotedVariable = RegExp(r'[{,]\s*[A-Za-z_]\w*\s*:\s*(\$\{)');

void _preflight(SourceFile file, Diagnostics diags, Messages msg) {
  for (var line = 0; line < file.lines; line++) {
    final start = file.getOffset(line);
    final end = line + 1 < file.lines ? file.getOffset(line + 1) : file.length;
    final text = file.getText(start, end);
    if (text.trimLeft().startsWith('#')) continue;

    // A full-width space in the indentation or right after "-" / ":".
    final structural = RegExp(r'^[ 　]*　|^\s*-　|:　');
    final m = structural.firstMatch(text);
    if (m != null) {
      final at = start + text.indexOf('　', m.start);
      diags.error(msg.fullWidthSpace, span: file.span(at, at + 1));
      continue;
    }

    final colon = _fullWidthColon.firstMatch(text);
    if (colon != null) {
      final at = start + colon.end - 1;
      diags.error(msg.fullWidthColon, span: file.span(at, at + 1));
      continue;
    }

    final variable = _unquotedVariable.firstMatch(text);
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
