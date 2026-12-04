import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Finds widgets showing [text], like Patrol's `$('...')`, but not the
/// contents of a text field the user can edit.
///
/// Generated for the `text` selector (`tap: Log in`), and with [contains]
/// for `textContains`, like `$(RegExp(...))`. Flutter's text finders also
/// match an `EditableText` whose contents equal the text, so after typing
/// "Padding" into a search field, `$('Padding')` could find the field
/// instead of the search result. Read-only text, such as `SelectableText`,
/// is still found: it is text the screen shows.
Finder shownText(String text, {bool contains = false}) =>
    withoutTypedText(textFinder(text, contains: contains));

/// Patrol's finder for [text]: `find.text`, or `find.textContaining` with
/// the escaped [text] when [contains] is set.
Finder textFinder(String text, {bool contains = false}) => contains
    ? find.textContaining(RegExp(RegExp.escape(text)), findRichText: true)
    : find.text(text, findRichText: true);

/// [finder] without the text fields the user can edit.
Finder withoutTypedText(Finder finder) => _WithoutTypedText(finder);

class _WithoutTypedText extends Finder {
  _WithoutTypedText(this._parent) : super(skipOffstage: _parent.skipOffstage);

  final Finder _parent;

  @override
  String describeMatch(Plurality plurality) => _parent.describeMatch(plurality);

  // Required by Flutter's legacy Finder API; delegates to the parent.
  @override
  // ignore: deprecated_member_use
  String get description => _parent.description;

  @override
  Iterable<Element> get allCandidates => _parent.allCandidates;

  @override
  Iterable<Element> findInCandidates(Iterable<Element> candidates) => _parent
      .findInCandidates(candidates)
      .where(
        (element) => switch (element.widget) {
          EditableText(:final readOnly) => readOnly,
          _ => true,
        },
      );
}
