import '../emitter/emit_context.dart';
import 'values.dart';

/// How a Flutter element is found; becomes a `PatrolFinder` expression.
sealed class SelectorBase {
  String toDart(EmitContext ctx);
}

/// `$(#login_submit)`: an identifier from the catalog (a `Key`).
class IdSelector extends SelectorBase {
  IdSelector(this.id);
  final String id;

  @override
  String toDart(EmitContext ctx) {
    if (!reservedWords.contains(id)) return '\$(#$id)';
    // A reserved word cannot be a symbol literal (`#switch`).
    ctx.addImport('package:flutter/widgets.dart');
    return "\$(Key('$id'))";
  }
}

/// Dart's reserved words, which cannot be used as identifiers or symbols.
const reservedWords = {
  'assert',
  'break',
  'case',
  'catch',
  'class',
  'const',
  'continue',
  'default',
  'do',
  'else',
  'enum',
  'extends',
  'false',
  'final',
  'finally',
  'for',
  'if',
  'in',
  'is',
  'new',
  'null',
  'rethrow',
  'return',
  'super',
  'switch',
  'this',
  'throw',
  'true',
  'try',
  'var',
  'void',
  'while',
  'with',
};

/// `$('Log in')`: exact visible text.
class TextSelector extends SelectorBase {
  TextSelector(this.text);
  final DartText text;

  // A text with a `--dart-define` value goes through `secretText`, which
  // leaves the value out of the finder's description in Patrol's step log.
  @override
  String toDart(EmitContext ctx) => text.env.isEmpty
      ? '\$(${text.toDart(ctx)})'
      : '\$(secretText(${text.toDart(ctx)}))';
}

/// `$(RegExp(RegExp.escape('Log')))`: visible text containing a string.
///
/// Patrol treats a `Pattern` as `find.textContaining`; the string is escaped
/// so that characters such as `.` or `(` match themselves.
class TextContainsSelector extends SelectorBase {
  TextContainsSelector(this.text);
  final DartText text;

  @override
  String toDart(EmitContext ctx) => text.env.isEmpty
      ? '\$(RegExp(RegExp.escape(${text.toDart(ctx)})))'
      : '\$(secretText(${text.toDart(ctx)}, contains: true))';
}

/// A selector with its modifiers: `within`, `containing` and `index`.
class FlutterSelector {
  FlutterSelector(this.base, {this.within, this.containing, this.index});

  final SelectorBase base;
  final FlutterSelector? within;
  final FlutterSelector? containing;
  final int? index;

  Set<String> get env => {
    if (base case TextSelector(:final text)) ...text.env,
    if (base case TextContainsSelector(:final text)) ...text.env,
    ...?within?.env,
    ...?containing?.env,
  };

  String toDart(EmitContext ctx) {
    var code = base.toDart(ctx);
    if (within != null) {
      // $(#cart_list).$('Limited set')
      code = '${within!.toDart(ctx)}.$code';
    }
    if (containing != null) {
      code = '$code.containing(${containing!.toDart(ctx)})';
      // The ancestor finder behind `containing` repeats an element once per
      // matching descendant; count each element once before `index`.
      if (index != null) code = 'distinctMatches($code)';
    }
    if (index != null) code = '$code.at($index)';
    return code;
  }
}
