import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'text.dart';

/// Finds widgets showing [text], like [shownText], but describes itself
/// without [text].
///
/// Generated for a target whose text uses a `--dart-define` value
/// (`tap: "${env.NAME}"`), so that Patrol's step log and failure messages
/// that describe the finder do not print the value. With [contains], finds
/// widgets whose text contains [text]. Like [shownText], it does not find
/// the contents of a text field the user can edit.
Finder secretText(String text, {bool contains = false}) => _SecretTextFinder(
  withoutTypedText(textFinder(text, contains: contains)),
  contains: contains,
);

class _SecretTextFinder extends Finder {
  _SecretTextFinder(this._finder, {required this.contains})
    : super(skipOffstage: _finder.skipOffstage);

  final Finder _finder;
  final bool contains;

  @override
  String get description => contains
      ? 'text containing a --dart-define value'
      : 'text from a --dart-define value';

  @override
  Iterable<Element> findInCandidates(Iterable<Element> candidates) =>
      _finder.findInCandidates(candidates);

  // The default lists the widgets found, and their descriptions show the
  // text.
  @override
  String toString({bool describeSelf = false}) =>
      'A finder that searches for ${describeMatch(Plurality.many)}.';
}

/// Runs [step] and, when it fails, replaces the failure with one that does
/// not quote the original message.
///
/// Generated around a step that uses a `--dart-define` value where a
/// failure message could print it: a target found by such a text, a native
/// selector, or a URL. A finder built from other finders (`within`,
/// `containing`, or Patrol's own `hitTestable`) lists the widgets it found,
/// and their descriptions show the text, so [secretText] alone is not
/// enough. The message keeps the type of the original error, and the stack
/// trace points to the step.
Future<void> hideSecrets(Future<void> Function() step) async {
  try {
    await step();
  } catch (error, stackTrace) {
    Error.throwWithStackTrace(
      TestFailure(
        'The step failed with ${error.runtimeType}. Its message is left '
        'out because the step uses a --dart-define value.',
      ),
      stackTrace,
    );
  }
}
