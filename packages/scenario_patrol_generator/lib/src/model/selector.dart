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

/// `$(shownText('Log in'))`: exact visible text.
///
/// `shownText` is Patrol's `$('Log in')` without the text fields the user
/// can edit, so that text typed into a field is not found (#25).
class TextSelector extends SelectorBase {
  TextSelector(this.text);
  final DartText text;

  // A text with a `--dart-define` value goes through `secretText`, which
  // leaves the value out of the finder's description in Patrol's step log.
  @override
  String toDart(EmitContext ctx) => text.env.isEmpty
      ? '\$(shownText(${text.toDart(ctx)}))'
      : '\$(secretText(${text.toDart(ctx)}))';
}

/// `$(shownText('Log', contains: true))`: visible text containing a string,
/// like Patrol's `$(RegExp(RegExp.escape('Log')))` without editable fields.
class TextContainsSelector extends SelectorBase {
  TextContainsSelector(this.text);
  final DartText text;

  @override
  String toDart(EmitContext ctx) => text.env.isEmpty
      ? '\$(shownText(${text.toDart(ctx)}, contains: true))'
      : '\$(secretText(${text.toDart(ctx)}, contains: true))';
}

/// `$(ElevatedButton)`: a widget type, for engineers.
///
/// Flutter's widgets are imported from [library] without a prefix, as
/// Flutter code is written. A class of the app is imported from the file
/// that declares it with a prefix (`$(product_card.ProductCard)`), so that
/// its other names cannot clash with the generated code's.
class TypeSelector extends SelectorBase {
  TypeSelector(this.name, this.library, {required this.fromFlutter});
  final String name;
  final String library;
  final bool fromFlutter;

  @override
  String toDart(EmitContext ctx) {
    if (fromFlutter) {
      ctx.addImport(library);
      return '\$($name)';
    }
    return '\$(${ctx.importLibrary(library)}.$name)';
  }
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
