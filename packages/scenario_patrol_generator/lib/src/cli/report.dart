import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';

import '../validator/diagnostic.dart';
import '../validator/messages.dart';

/// Version of the `--format json` document. Raised only when a change could
/// break a reader: a key removed or renamed, or a value of another type.
/// New keys may be added without raising it.
const jsonFormatVersion = 1;

/// How a command prints what it found.
enum OutputFormat { text, json }

/// Adds `--format` to a command that reports diagnostics.
void addFormatOption(ArgParser parser) {
  parser.addOption(
    'format',
    allowed: [for (final f in OutputFormat.values) f.name],
    defaultsTo: OutputFormat.text.name,
    help:
        'How to print diagnostics and the result: text for people, or one '
        'JSON document on stdout for CI and other tools.',
  );
}

/// The `--format` a command was run with.
OutputFormat formatOf(ArgResults args) =>
    OutputFormat.values.byName(args.option('format')!);

/// What one run of a command reports, printed as it comes in text, or kept
/// and printed by [finish] as one JSON document.
///
/// In JSON mode nothing but that document goes to stdout, so it can be
/// piped. Notes that are not diagnostics still go to stderr in both modes.
class Reporter {
  Reporter(this.format, this.out, this.err);

  final OutputFormat format;
  final IOSink out;
  final IOSink err;

  bool get json => format == OutputFormat.json;

  /// Every diagnostic reported, in the order reported.
  final List<Diagnostic> diagnostics = [];

  /// Number of scenario files read, for commands that read them.
  int? files;

  /// What the command did, for the JSON document's `result`.
  Map<String, Object?>? result;

  /// Reports [sorted] diagnostics. In text mode they are printed to stderr,
  /// followed by a count of errors and warnings if [summary] is true and
  /// there are any.
  void diagnosticsFound(
    Iterable<Diagnostic> sorted,
    Messages msg, {
    bool summary = true,
  }) {
    final list = sorted.toList();
    diagnostics.addAll(list);
    if (json) return;
    for (final d in list) {
      err.writeln(formatDiagnostic(d, didYouMean: msg.didYouMean));
    }
    if (summary && list.isNotEmpty) {
      final errors = list.where((d) => d.severity == Severity.error).length;
      err.writeln(msg.summary(errors, list.length - errors));
    }
  }

  /// A line for people on stdout, such as "Generated 3 test files". Not
  /// printed in JSON mode, where [result] says the same.
  void say(String line) {
    if (!json) out.writeln(line);
  }

  /// A note on stderr that is not a diagnostic, in both modes.
  void note(String line) => err.writeln(line);

  /// Prints the JSON document in JSON mode; does nothing in text mode.
  void finish(String command, int exitCode) {
    if (!json) return;
    out.writeln(
      const JsonEncoder.withIndent('  ').convert(document(command, exitCode)),
    );
  }

  /// The JSON document (see docs/design.md, "JSON output").
  Map<String, Object?> document(String command, int exitCode) {
    final errors = diagnostics
        .where((d) => d.severity == Severity.error)
        .length;
    return {
      'version': jsonFormatVersion,
      'command': command,
      'ok': exitCode == 0,
      'summary': {
        'errors': errors,
        'warnings': diagnostics.length - errors,
        'files': files,
      },
      'diagnostics': [for (final d in diagnostics) diagnosticToJson(d)],
      'result': result,
    };
  }
}
