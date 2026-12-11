import 'messages.dart';

/// English messages (`messages.locale: en`).
class EnMessages implements Messages {
  const EnMessages();

  @override
  String get didYouMean => 'Did you mean';

  @override
  String yamlSyntax(String detail) => 'Invalid YAML: $detail';
  @override
  String get fullWidthSpace =>
      'This line has a full-width space. Use ASCII spaces for indentation and around keys.';
  @override
  String get fullWidthColon =>
      'This line has a full-width colon "：". Replace it with ":".';
  @override
  String get unquotedVariable =>
      'Quote \${...} inside { }.\nExample: { target: login_email, text: "\${env.EMAIL}" }';
  @override
  String get emptyFile => 'The file is empty.';

  @override
  String expectedMap(String what) => 'Write $what as "key: value" pairs.';
  @override
  String expectedList(String what) =>
      'Write $what as a list (lines starting with "- ").';
  @override
  String expectedString(String what) => 'Write $what as a string.';
  @override
  String expectedBool(String what) => 'Write $what as true or false.';
  @override
  String expectedInt(String what) => 'Write $what as an integer of 0 or more.';
  @override
  String expectedNumber(String what) => 'Write $what as a number.';
  @override
  String expectedPositiveNumber(String what) =>
      'Write $what as a number greater than 0.';
  @override
  String expectedPositiveInt(String what) =>
      'Write $what as a whole number of 1 or more.';
  @override
  String expectedFiniteNumber(String what) =>
      'Write $what as a finite number; .inf and .nan cannot be used.';
  @override
  String missingKey(String key, String where) =>
      '$where is missing the required key "$key".';
  @override
  String unknownKey(String key, String where) =>
      '$where has no key named "$key".';
  @override
  String notYetSupported(String what, String stage) =>
      '$what is planned for $stage and is not available in this version.';
  @override
  String testNameTooLong(int bytes, int limit) =>
      'The test name is too long ($bytes bytes; Android allows $limit). On Android the test run stops partway and the remaining scenarios are not run. Shorten the feature or the scenario name.';
  @override
  String get testNameTooLongHint =>
      'The test name joins the generated file\'s path, the feature and the scenario name. Non-English text takes 2 to 4 bytes per character (3 for Japanese).';
  @override
  String duplicateScenario(String name) =>
      'The scenario name "$name" is used twice. Duplicate names cannot be told apart in --name filters or reports.';
  @override
  String invalidPlatform(String value) =>
      '"$value" is not a platform. Use one of android / ios / web / macos.';
  @override
  String invalidChoice(String value, List<String> options) =>
      '"$value" is not allowed. Use one of ${options.join(' / ')}.';
  @override
  String get skipValue =>
      'Write skip as true, or as the reason for skipping (a string).';

  @override
  String get stepShape =>
      'Write each step as "name: value", one step per list item.';
  @override
  String get stepShapeHint =>
      'Check that the value lines are indented correctly and that no "- " is missing.';
  @override
  String unknownStep(String name) => 'There is no step named "$name".';
  @override
  String renamedStep(String name, String renamed) =>
      '"$name" was renamed to "$renamed" in 1.0. Write "$renamed" instead; its arguments are the same.';
  @override
  String get renamedStepHint =>
      'See "Upgrading" in the documentation: https://masa-futa.github.io/scenario_patrol/migration';
  @override
  String plannedStep(String name, String stage) =>
      '"$name" is planned for $stage and is not available in this version.';
  @override
  String stepNeedsValue(String step, String example) =>
      '"$step" needs a value. Example: $example';
  @override
  String stepTakesNoValue(String step) => '"$step" takes no value.';
  @override
  String exampleHint(String example) => 'Example: $example';
  @override
  String get fileWhere => 'The top of the file';
  @override
  String get scenarioWhere => 'The scenario';
  @override
  String missingTarget(String step) =>
      'Write the element for "$step" under target.';
  @override
  String permissionNotOnPlatform(String platforms) =>
      'permission only works on android / ios; it does nothing on $platforms in platforms.';
  @override
  String screenshotNotOnPlatform(String platforms) =>
      'With patrol 4.x, screenshot only works on android and web; it does nothing on $platforms in platforms (iOS is supported from patrol 5.0).';

  @override
  String screenshotWebNeedsPatrol412(String version) =>
      'screenshot works on web from patrol 4.12; with this project\'s patrol $version it does nothing there.';

  @override
  String envValueWritten(String step, String names) =>
      '$step writes its value to logs or artifacts as is, so the --dart-define value ($names) becomes readable there (CI logs, ...). Make sure it is not a secret.';

  @override
  String emptyNestedSteps(String what) =>
      'Write at least one step under $what.';
  @override
  String get onPlatformEmpty =>
      'Write one or more of android / ios / web / macos under onPlatform, each with its steps.';
  @override
  String onPlatformExcluded(String platform) =>
      'The $platform steps never run: the scenario\'s (or file\'s) platforms, or an enclosing onPlatform, keep this step from running on $platform.';

  @override
  String nativeShortLooksLikeId(String raw) =>
      'The short form of an OS UI element is always visible text. If "$raw" is visible text, write { text: $raw }; if it is an Android resource ID or an iOS identifier, write { id: $raw }.';
  @override
  String get nativeSelectorMixed =>
      'text / textContains / id / index cannot be combined with android / ios. Use the former when both platforms match, or android / ios when they differ.';
  @override
  String get nativeSelectorNeedsOne =>
      'Write one of text / textContains / id, or android / ios, to specify the element.';
  @override
  String webSelectorNeedsOne(String fields) =>
      'Write one of $fields to specify the web element.';
  @override
  String nativeSelectorMissingPlatform(String platform) =>
      'There is no selector for $platform. Add $platform: { ... }, or remove $platform from the scenario\'s platforms.';
  @override
  String unknownSelectorField(String field, String platform) =>
      'The $platform selector has no field "$field".';
  @override
  String get patrolNotFound =>
      'The patrol package was not found. Run flutter pub get in the project and try again.';
  @override
  String unknownPlatformMethod(String name, String? version) =>
      '\$.platform has no method "$name"${version == null ? '' : ' (patrol $version)'}.';
  @override
  String unknownPlatformArgument(String method, String arg) =>
      '"$method" has no argument "$arg".';
  @override
  String missingPlatformArgument(String method, String arg) =>
      '"$method" needs the argument "$arg".';
  @override
  String nativeNotOnPlatform(String step, String platforms) =>
      '"$step" drives Android / iOS UI, so it cannot be used on $platforms in platforms.';
  @override
  String fieldByText(String step) =>
      '"$step" finds a text field by its identifier. Visible text does not find a field: it finds a label or other text, which has no field inside, and text typed into a field is not searched.';
  @override
  String get fieldByTextHint =>
      'Give the field an identifier (in e2e/test_ids.yaml and as the Key in the app) and use it as target.';
  @override
  String seeEnabledOption(String key) =>
      '"see" does not take "$key". Check whether an element can be used with seeEnabled (enabled) or seeDisabled (disabled, greyed out). Example: seeDisabled: reset_button';
  @override
  String platformOnlyStep(String step, String platform) =>
      '"$step" is only available on $platform. Set the scenario\'s (or file\'s) platforms to [$platform].';
  @override
  String pressBackUseGoBack() =>
      'To go back a screen inside the app, use goBack, which also works on iOS.';
  @override
  String platformMethodPerPlatform(String name) =>
      '"$name" takes different arguments on android and ios, so it can only be used in a scenario for one of them. Set platforms to [android] or [ios].';
  @override
  String platformMethodWebOrMacos(String name) =>
      '"$name" is a different method on web and macos, so it can only be used in a scenario for one of them. Set platforms to [web] or [macos], or split it with onPlatform.';

  static const _stepDescriptions = {
    'launch': 'Start the app. Write it first in a scenario',
    'tap': 'Tap an element (waits until it is visible)',
    'longPress': 'Long-press an element (waits until it is visible)',
    'enterText': 'Type into a text field. Write target and text',
    'clear': 'Empty a text field',
    'scrollTo': 'Scroll until an element is visible',
    'swipe':
        'Swipe on an element. direction is the way the finger moves (up / down / left / right)',
    'pullToRefresh': 'Pull a list down to refresh it',
    'see': 'Check that an element is visible (waits until it is)',
    'notSee': 'Check that an element is not there (waits until it is gone)',
    'seeCount': 'Check that exactly count elements exist (does not wait)',
    'seeText': 'Check that the text an element shows equals text',
    'seeEnabled': 'Check that a button or field is enabled (waits until it is)',
    'seeDisabled':
        'Check that a button or field is disabled, greyed out (waits until it is)',
    'waitUntilVisible':
        'Wait until an element is visible (for engineers; use see otherwise)',
    'waitUntilExists':
        'Wait until an element exists, even off screen (for engineers)',
    'waitUntilGone':
        'Wait until an element is gone (for engineers; use notSee otherwise)',
    'goBack':
        'Go back one screen (iOS and Android). Like the OS back action, it also closes a dialog',
    'pumpAndSettle': 'Wait until the screen settles (for engineers)',
    'pump':
        'Advance a fixed time, for animations that never settle (for engineers)',
    'permission':
        'Answer an OS permission dialog (allow / allowOnce / deny, or { location: fine | coarse }). Does nothing if no dialog is shown',
    'screenshot': 'Take a screenshot. The value is added to the file name',
    'log': 'Write a line to the Patrol log',
    'repeat': 'Run the steps under steps the given number of times',
    'ifVisible':
        'Run the then steps if the element is visible now, else the else steps (does not wait)',
    'onPlatform':
        'Run different steps on each platform the test runs on (android / ios / web / macos)',
    'optional': 'Run the steps; if one fails, log it and go on',
    'nativeTap':
        'Tap an element of OS UI (a WebView, another app, system settings, ...). The short form is visible text',
    'nativeEnterText': 'Type into a text field of OS UI. Write target and text',
    'openUrl': 'Open a URL (deep link)',
    'pressHome': 'Go to the home screen',
    'pressBack':
        'Press the OS back button (Android only; set platforms to [android]; to go back inside the app, use goBack)',
    'platform': "Call a method of Patrol's \$.platform (enableWifi, ...)",
    'step': 'Call a custom step that an engineer wrote in Dart',
    'include': 'Run the steps of a flow file. { flow: name, parameter: value }',
  };
  @override
  String? stepDescription(String step) => _stepDescriptions[step];
  @override
  String get schemaFeature =>
      'The feature name, used as the group name of the generated tests';
  @override
  String get schemaTags => 'Tags, for filtering with patrol test --tags';
  @override
  String get schemaPlatforms => 'Target platforms. All when omitted';
  @override
  String get schemaVars => r'Values used as ${name} in this file';
  @override
  String get schemaConfig =>
      'Patrol timeouts and settling (the same names as PatrolTesterConfig)';
  @override
  String get schemaBackground => 'Steps run at the start of every scenario';
  @override
  String get schemaTeardown =>
      'Steps run at the end of every scenario, even when a step fails';
  @override
  String get schemaScenarios => 'The scenarios. Each one becomes one test';
  @override
  String get schemaScenarioName =>
      'The scenario name. Keep it unique in the file';
  @override
  String get schemaSkip =>
      'true, or a reason as a string, to skip the scenario';
  @override
  String get schemaDuration => 'A duration with a unit: 500ms / 10s / 2m';
  @override
  String get schemaSettlePolicy =>
      'Whether to wait for the screen to settle after the action (settle / trySettle / noSettle)';
  @override
  String get schemaVisibleText =>
      'Visible text. Strings of only lowercase letters, digits and _ are identifiers, so write such visible text as { text: ... }';
  @override
  String get schemaText => 'Visible text (exact match)';
  @override
  String get schemaTextContains => 'Visible text (partial match)';
  @override
  String get schemaType =>
      'Widget class name (for engineers: Flutter\'s widgets / material / cupertino, or a class in the app\'s lib/)';
  @override
  String get schemaNativeText =>
      'Visible text of OS UI (the short form is always visible text)';
  @override
  String get schemaWebText =>
      'Visible text of an element of the web page (the short form is always visible text)';
  @override
  String get schemaNativeId => 'Android resource ID / iOS identifier';
  @override
  String schemaPlatformOnly(String platform) => '($platform only)';
  @override
  String schemaWritten(String path) => 'Wrote the JSON Schema to $path.';
  @override
  String get patrolNotFoundForSchema =>
      'The patrol package was not found, so the schema has no list of platform: methods. Run it again after flutter pub get.';
  @override
  String get stepsBuiltIn => 'Built-in steps';
  @override
  String get stepsCustom => 'Custom steps (step:)';
  @override
  String stepsPlatform(String? version) =>
      'Methods for platform:${version == null ? '' : ' (patrol $version)'}';

  // ids
  @override
  String idsEmpty(String catalog) => 'There are no identifiers in $catalog.';
  @override
  String get idsNoScenario => '(no scenario uses it)';
  @override
  String get idsUnknownHeader =>
      'Could not check (a key built at run time might be one of these):';
  @override
  String idsChecked(
    int total,
    String dirs, {
    required int used,
    required int unused,
    required int unknown,
  }) =>
      'Checked $total identifiers against the keys in $dirs: $used used, $unused unused, $unknown could not be checked.';
  @override
  String idUnused(String id, String constant, String dirs) =>
      'No widget in $dirs has the identifier "$id" as its key (neither $constant nor Key(\'$id\') was found).';
  @override
  String idUnusedInScenarios(
    String id,
    String constant,
    String dirs,
    String scenarios,
  ) =>
      'No widget in $dirs has the identifier "$id" as its key (neither $constant nor Key(\'$id\') was found). It is used by $scenarios: unless a widget outside $dirs (in a package not given with --dir) has this key, their tests will not find the element and fail.';
  @override
  String idUnusedHint(String constant, String catalog) =>
      'Give the widget key: $constant (an engineer\'s job). If the identifier is no longer needed, remove it from $catalog.';
  @override
  String idsDirMissing(String dir) =>
      'The directory $dir does not exist, so the app\'s keys could not be looked for.';
  @override
  String get idsDirHint =>
      'Pass the directory with the app\'s Dart code with --dir (lib by default).';
  @override
  String idsDartUnreadable(String file, String reason) =>
      'Could not read $file ($reason), so the keys in it were not checked.';
  @override
  String idsScenariosUnreadable(String path, String reason) =>
      'Could not read $path ($reason), so which scenarios use each identifier is not known. The catalog is still listed and checked.';

  @override
  String unknownIdentifier(String id, String catalog) =>
      'The identifier "$id" is not in $catalog.';
  @override
  String newIdentifierHint(String id, String catalog, {required bool orText}) =>
      'If it is a new identifier, have it added to $catalog and given to the element in the app as its Key (usually an engineer\'s job).'
      '${orText ? ' If you meant visible text, write { text: $id }.' : ''}';
  @override
  String textLooksLikeIdentifier(String id) =>
      'Strings of only lowercase letters, digits and _ are identifiers. To use "$id" as visible text, write { text: $id }.';
  @override
  String get selectorNeedsOne =>
      'Write exactly one of id / text / textContains / type to specify the element.';
  @override
  String selectorConflict(List<String> keys) =>
      '${keys.join(' and ')} cannot be used together. Keep one of them.';
  @override
  String invalidTypeName(String name) =>
      '"$name" cannot be used as a class name. Write the name of a widget class, such as ElevatedButton (type arguments and private classes starting with _ cannot be used).';
  @override
  String get flutterNotFound =>
      'The flutter package was not found, so the class of type cannot be checked. Run flutter pub get in the project and try again.';
  @override
  String flutterUnreadable(String path, String reason) =>
      'Could not read $path while looking for the class of type ($reason). Run flutter pub get again, then retry.';
  @override
  String unknownWidgetType(String name) =>
      'The class "$name" is neither in Flutter\'s widgets / material / cupertino libraries nor in the app\'s lib/.';
  @override
  String get unknownWidgetTypeHint =>
      'type can name Flutter\'s widgets / material / cupertino widgets and classes declared in the app\'s lib/. Use id for widgets from other packages.';
  @override
  String ambiguousWidgetType(String name, List<String> locations) =>
      'The class "$name" is declared in more than one place, so it cannot be told which one is meant: ${locations.join(', ')}';
  @override
  String abstractWidgetType(String name, String location) =>
      '"$name" is an abstract class ($location). Finding by type only matches a widget whose class is exactly the one named, so write a concrete class (for example ElevatedButton, not ButtonStyleButton).';
  @override
  String genericWidgetType(String name, String location) =>
      '"$name" has type parameters ($location). Finding by type only matches the exact type, type arguments included, and type cannot write type arguments.';
  @override
  String widgetTypeNoPackage(String name, String location) =>
      '"$name" is declared in the app ($location), but the package name could not be read from pubspec.yaml, so generated code cannot import it.';
  @override
  String get typeUseIdHint => 'Use id for this element.';
  @override
  String undefinedVariable(String name) =>
      'The variable "$name" is not defined. Add it to vars, or check its name.';
  @override
  String get unclosedVariable => '"\${" is not closed with "}".';
  @override
  String invalidVariable(String expression) =>
      '"\${$expression}" is not a variable. Write \${name} or \${env.NAME}.';
  @override
  String invalidDuration(String value) =>
      '"$value" is not a duration. Write it with a unit, such as 500ms / 10s / 2m.';
  @override
  String get varValue => 'Write the values of vars as strings or numbers.';
  @override
  String exampleOutsideExamples(String column) =>
      '"\${example.$column}" can only be used in the name, steps and app.args of a scenario with examples. Add examples to the scenario, or use \${name} (vars).';
  @override
  String exampleColumnMissing(String column, int row, int line) =>
      'Row $row of examples (line $line) has no column "$column". Add $column to that row, or check the column name.';
  @override
  String get examplesEmpty =>
      'examples has no rows. Write at least one row, or remove examples.';
  @override
  String exampleRowShape(int row) =>
      'Row $row of examples is not a map of columns to values. Write it like { email: abc, message: Enter a valid email }.';
  @override
  String exampleValue(String column) =>
      'Write the value of the examples column "$column" as a string or a number. Write an empty value as "".';
  @override
  String exampleValueVariable(String column) =>
      'The value of the examples column "$column" cannot contain \${...}: values are used as plain text. Write \${env.NAME} in the steps instead.';
  @override
  String duplicateExampleName(String name) =>
      'The test name "$name", made from an examples row, is used twice. Duplicate names cannot be told apart in --name filters or reports.';
  @override
  String get duplicateExampleNameHint =>
      r'Put a column that differs per row in the scenario name (for example, name: "shows an error for ${example.case}").';

  @override
  String unknownCustomStep(String name, String dirs) =>
      'The custom step "$name" was not found. Check that a function annotated with @ScenarioStep(\'$name\') is in $dirs.';
  @override
  String missingStepArgument(String step, String arg) =>
      'The custom step "$step" needs the argument "$arg".';
  @override
  String unknownStepArgument(String step, String arg) =>
      'The custom step "$step" has no argument "$arg".';
  @override
  String wrongArgumentType(String arg, String type) =>
      'Write ${typeName(type)} for the argument "$arg".';
  @override
  String typeName(String dartType) {
    final list = RegExp(r'^List<(.+)>$').firstMatch(dartType);
    if (list != null) return 'a list of ${_plural(list.group(1)!)}';
    return switch (dartType) {
      'String' => 'a string',
      'int' => 'an integer',
      'double' => 'a number',
      'bool' => 'true or false',
      'Duration' => 'a duration (500ms, 10s, ...)',
      _ => dartType,
    };
  }

  static String _plural(String dartType) => switch (dartType) {
    'String' => 'strings',
    'int' => 'integers',
    'double' => 'numbers',
    'bool' => 'booleans',
    'Duration' => 'durations (500ms, 10s, ...)',
    _ => dartType,
  };

  @override
  String catalogMissing(String path) =>
      'The identifier catalog $path does not exist. Create it, even if empty.';
  @override
  String get catalogCategory =>
      'List "identifier: description" under each category.\nExample:\nauth:\n  login_submit: Log in button';
  @override
  String invalidIdentifierName(String name) =>
      'Write the identifier "$name" in lowercase snake_case (for example login_submit).';
  @override
  String duplicateIdentifier(String name, String other) =>
      'The identifier "$name" is already defined at $other. Identifiers must be unique across the catalog.';

  @override
  String duplicateIdConstName(
    String name,
    String other,
    String location,
    String constName,
  ) =>
      'The identifiers "$name" and "$other" ($location) would both become the constant TestIds.$constName. Rename one of them.';
  @override
  String duplicateOutput(String output, String other) =>
      'This file and $other would both be written to $output. Rename one of them.';
  @override
  String pathOutsideProject(String key, String value) =>
      '"$value" in $key points outside the project. Use a relative path inside the project.';
  @override
  String notGeneratedFile(String path) =>
      '$path was not generated by scenario_patrol, so it is not overwritten. Configure another output path, or move this file.';
  @override
  String scenariosDirMissing(String dir) =>
      'The scenario directory $dir does not exist. Check paths.scenarios in scenario_patrol.yaml.';
  @override
  String idsDartCollides(String idsDart, String scenario) =>
      'paths.ids_dart ($idsDart) is the same file as the test generated from $scenario. Use another path.';
  @override
  String privateFunction(String name) =>
      'The function $name starts with _, so generated tests cannot call it. Remove the leading _.';

  @override
  String configMissing(String path) => 'The config file $path does not exist.';
  @override
  String get configMissingHint =>
      'Create it with dart run scenario_patrol init.';
  @override
  String invalidAppLocale(String value) =>
      '"$value" in app.locale is not a language tag.';
  @override
  String get invalidAppLocaleHint =>
      'Write a language, then optionally a script (4 letters) and a region (2 letters or 3 digits), joined by - or _ (ja, en-US, zh-Hant-TW, es-419). The launch function gets it as a Locale.';
  @override
  String widgetLaunchNeeds(String key) =>
      'app.$key is required when app.launch is widget / main.';

  @override
  String dartParseError(String detail) => 'Cannot parse the Dart file: $detail';
  @override
  String get stepFirstParam =>
      'The first parameter of a custom step must be PatrolIntegrationTester \$.';
  @override
  String get stepParamsNamed =>
      'Every parameter of a custom step after the first must be named (inside { }).';
  @override
  String stepParamType(String name, String type) =>
      'The type $type of the parameter "$name" cannot be passed from YAML. Use String / int / double / bool / Duration, or a List of them.';
  @override
  String get stepReturnType => 'A custom step must return Future<void>.';
  @override
  String stepNameFormat(String name) =>
      'Write the step name "$name" in lowercase snake_case (for example add_to_cart).';
  @override
  String stepNameClash(String name) =>
      'The step name "$name" is the same as a built-in step. Use another name.';
  @override
  String duplicateStepName(String name, String other) =>
      'The step name "$name" is also used at $other.';
  @override
  String get annotationNeedsName =>
      'Pass the step name to @ScenarioStep as a string. Example: @ScenarioStep(\'add_to_cart\')';
  @override
  String launchMissing(String dirs) =>
      'No launch function annotated with @ScenarioLaunch was found in $dirs.';
  @override
  String get launchMissingHint =>
      'dart run scenario_patrol init creates a patrol_test/launch.dart template.';
  @override
  String launchMultiple(String others) =>
      'More than one function is annotated with @ScenarioLaunch ($others). Keep one.';
  @override
  String get launchSignature =>
      'The launch function must have the form Future<void> name(PatrolIntegrationTester \$, LaunchContext ctx).';

  @override
  String presetNameFormat(String name) =>
      'The preset name "$name" must be lowercase snake_case (for example, logged_in_user).';
  @override
  String duplicatePresetName(String name, String other) =>
      'The preset name "$name" is also used at $other.';
  @override
  String get presetSignature =>
      'A preset must have the form Future<void> name(PresetContext ctx).';
  @override
  String unknownPreset(String name) =>
      'There is no preset "$name". Ask an engineer for a function annotated with @ScenarioPreset(\'$name\').';
  @override
  String presetWrapsAppWithMain(String name) =>
      'The preset "$name" wraps the app with wrapApp, which app.launch: main cannot apply. Use a launch function (app.launch: function).';
  @override
  String get givenValue =>
      'Write a preset name or a list of them for given ([logged_in_user, cart_has_items]).';
  @override
  String get schemaGiven =>
      'Presets that an engineer wrote in Dart, applied before the app is launched: the file\'s given first, then the scenario\'s';
  @override
  String get stepsPresets => 'Presets (given:)';
  @override
  String get schemaExamples =>
      r'Rows of values; each row runs as its own test. A row maps columns to values, used as ${example.column} in name, steps and app.args';
  @override
  String appProjectKey(String key) =>
      'app.$key applies to the whole project; set it under app in scenario_patrol.yaml. To start the app differently in one scenario, pass values to the launch function with app.args.';
  @override
  String get appArgName =>
      'Write each name in app.args as text (for example flavor).';
  @override
  String appArgValue(String name) =>
      'Write app.args.$name as text, a number or true / false.';
  @override
  String appArgsNeedFunction(String mode) =>
      'app.args are values for the launch function, but app.launch: $mode calls none. Set app.launch: function in scenario_patrol.yaml.';
  @override
  String get schemaApp =>
      'Changes how the app starts, for this file or scenario only';
  @override
  String get schemaAppArgs =>
      r"Values passed to the launch function as LaunchContext.args (text, numbers or true / false; ${env.NAME} works too). A scenario's values win over the file's";

  @override
  String get flowWhere => 'The top of the flow file';
  @override
  String flowNameFormat(String name) =>
      'The flow name "$name" must be lowercase snake_case (for example login).';
  @override
  String duplicateFlow(String name, String other) =>
      'The flow name "$name" is also used in $other. Give one of them another name.';
  @override
  String get flowParamsValue =>
      'Write params as a list of parameter names ([email, password]).';
  @override
  String flowParamFormat(String name) =>
      'The parameter name "$name" must be letters, digits and _, not starting with a digit (for example email).';
  @override
  String duplicateFlowParam(String name) =>
      'The parameter "$name" is written twice.';
  @override
  String flowParamReserved(String name) =>
      '"$name" is the key that names the flow in include, so it cannot be a parameter name. Choose another name.';
  @override
  String flowUnreadable(String path, String reason) =>
      'Cannot read the flow file $path ($reason).';
  @override
  String scenarioUnreadable(String path, String reason) =>
      'Cannot read the scenario file $path ($reason).';
  @override
  String catalogUnreadable(String path, String reason) =>
      'Cannot read the identifier catalog $path ($reason).';
  @override
  String get unreadableFileHint =>
      'Save the file as UTF-8 and check that it can be read.';
  @override
  String circularInclude(String chain) =>
      'The flow includes itself ($chain), so it would never end. Remove one of these includes.';
  @override
  String unknownFlow(String name, String dir) =>
      'There is no flow "$name". Create a file in $dir with flow: $name, or check the name.';
  @override
  String get includeValue =>
      'Write include as a flow name, or as { flow: name, parameter: value }.';
  @override
  String unknownFlowArg(String arg, String flow) =>
      'The flow "$flow" has no parameter "$arg".';
  @override
  String flowTakesNoArgs(String flow) =>
      'The flow "$flow" takes no parameters.';
  @override
  String flowParamsHint(String flow, String params) =>
      'Parameters of the flow "$flow": $params';
  @override
  String missingFlowArgs(String flow, String params) =>
      'Give a value for the parameters $params of the flow "$flow".';
  @override
  String flowParamShadowsVar(String param, String flow, String path) =>
      'The variable "$param" has the same name as a parameter of the flow "$flow" ($path). Inside the flow, \${$param} is the parameter, and this variable is not used.';
  @override
  String flowParamShadowsVarHint(String param) =>
      'To pass this variable to the flow, write $param: ... in the include. If they are different values, rename one of them.';
  @override
  String undefinedInFlow(String name, String flow) =>
      'The variable "$name" is neither a parameter of the flow "$flow" nor in vars of the file that includes it. Add it to params, or check its name.';
  @override
  String flowInScenarios(String scenarios, String flows) =>
      'This is a flow file. Files in $scenarios are read as scenarios, so move it to $flows.';
  @override
  String flowsDirIsScenarios(String dir) =>
      'paths.flows and paths.scenarios are the same directory, $dir. Put flows in a directory of their own (for example e2e/flows).';
  @override
  String flowNotIncluded(String name) =>
      'No scenario includes the flow "$name", so its steps are not checked.';
  @override
  String get stepsFlows => 'Flows (include:)';
  @override
  String get schemaFlowName =>
      'The flow\'s name. Scenarios run it with include: { flow: name }';
  @override
  String get schemaFlowDescription =>
      'What the flow does, shown in completion and by the steps command';
  @override
  String get schemaFlowParams =>
      'Parameter names. Inside the flow, \${name} is the value the include passes';
  @override
  String get schemaFlowSteps => 'The steps the flow runs';

  @override
  String noScenarios(String dir) => 'There are no scenarios (.yaml) in $dir.';
  @override
  String leftoverTests(int count, String dir) =>
      'There are no scenarios, so the $count generated ${count == 1 ? 'test' : 'tests'} left in $dir ${count == 1 ? 'is' : 'are'} not deleted. Delete them by hand if they are no longer needed.';
  @override
  String checkOutdated(String path) =>
      '$path does not match what the YAML generates.';
  @override
  String checkMissing(String path) => '$path has not been generated yet.';
  @override
  String checkUnreadable(String path) =>
      '$path cannot be read, so it is not known whether it matches the generated test.';
  @override
  String get checkUnreadableHint => 'Make the file readable and run again.';
  @override
  String leftoverCopy(String path) =>
      'A stale test that generate moved aside is still there: $path';
  @override
  String leftoverCopyHint(String original) =>
      'No command reads the copy. It is also left when generate succeeded but could not delete it, so it can usually be deleted. Rename it back only when you know generate was stopped and you need the contents of $original; then make sure no generate is running, and if $original exists, compare the two instead of overwriting it.';
  @override
  String outputUnreadable(String path) =>
      '$path cannot be read, so it is not known whether it holds stale generated tests; it was left as it is.';
  @override
  String get outputUnreadableHint =>
      'A stale test in it is not deleted and still runs. Make it readable and run again.';
  @override
  String asideNotDeleted(String path) =>
      'The stale test moved aside to $path could not be deleted. Delete it by hand.';
  @override
  String checkStale(String path) => '$path has no YAML.';
  @override
  String get checkHint =>
      'Run dart run scenario_patrol generate and commit the generated files.';
  @override
  String summary(int errors, int warnings) =>
      '$errors ${errors == 1 ? 'error' : 'errors'}, $warnings ${warnings == 1 ? 'warning' : 'warnings'}';
  @override
  String generated(int tests, String idsPath) =>
      'Generated $tests test ${tests == 1 ? 'file' : 'files'} and $idsPath.';
  @override
  String get watchStarted => 'Watching for changes (Ctrl+C to stop).';
  @override
  String watchChanged(List<String> paths) =>
      'Changed: ${_changedList(paths)}. Generating again.';
  @override
  String get watchKept =>
      'There are errors, so the files generated last time were kept. Fix them and save to generate again.';
  @override
  String watchRunFailed(String reason) => 'Could not generate ($reason).';
  @override
  String watchWatcherFailed(String dir, String reason) =>
      'Watching $dir stopped ($reason); watching it again and generating again.';
  @override
  String get watchStopped => 'Stopped watching.';
  @override
  String builderNoScenarioSources(String dir) =>
      'No test was generated: the scenarios in $dir are not in build_runner\'s sources.';
  @override
  String get builderNoScenarioSourcesHint =>
      'Add the scenarios, flows, identifier catalog, scenario_patrol.yaml and custom step paths to targets.\$default.sources in build.yaml (see "build_runner" in the README).';
  @override
  String validated(int files, {int warnings = 0}) => warnings == 0
      ? 'No problems in $files scenario ${files == 1 ? 'file' : 'files'}.'
      : 'No errors in $files scenario ${files == 1 ? 'file' : 'files'} ($warnings ${warnings == 1 ? 'warning' : 'warnings'}).';
  @override
  String get checkPassed => 'Generated files match the YAML.';
  @override
  String testRunning(String command) => 'Running: $command';
  @override
  String testPatrolNotFound(String executable) =>
      'The $executable command was not found. Install patrol_cli (dart pub global activate patrol_cli), '
      "add pub's executables directory (~/.pub-cache/bin on macOS and Linux) to PATH, and run again. "
      'Setup: https://patrol.leancode.co/documentation';
  @override
  String testPatrolNotStarted(String executable, String reason) =>
      'The $executable command could not be started: $reason';
  @override
  String testTargetComma(String test) =>
      '$test cannot be passed to patrol test because its path has a comma (patrol splits targets at commas). '
      'Remove the comma from the name of the scenario file or folder.';
  @override
  String testNothingToRun(String dir) =>
      'There are no scenarios to run. Add a scenario file (.yaml) to $dir.';
  @override
  String testPathNotFound(String path) =>
      '$path was not found. Give the path of a scenario file or folder, relative to the current folder.';
  @override
  String testNotInScenarios(String path, String dir) =>
      '$path is outside the scenario folder ($dir). Give a scenario file or folder in $dir.';
  @override
  String testNotScenario(String path) =>
      '$path is not a scenario file. Give a scenario file (.yaml) or folder. '
      'Arguments for patrol test go from the first one that starts with -, or after --.';
  @override
  String testNoScenariosIn(String path) =>
      'There is no scenario file in $path.';
  @override
  String initCreated(String path) => 'Created: $path';
  @override
  String initSkipped(String path) => 'Skipped (already exists): $path';
  @override
  String initGitignore(String entry) => 'Added to .gitignore: $entry';
  @override
  String get initNext =>
      'Next, write the app launch in patrol_test/launch.dart and run dart run scenario_patrol generate. '
      'generate also writes the JSON Schema for completion in VS Code (needs the YAML extension by Red Hat).\n'
      'How to write scenarios: https://github.com/masa-futa/scenario_patrol/blob/main/docs/writing-scenarios.md';
  @override
  String initVscodeExists(String path, String snippet) =>
      '$path already exists, so it was left unchanged. For completion, add these settings:\n$snippet';
  @override
  String pathReserved(String key, String value) =>
      '"$value" in $key is where scenario_patrol writes the JSON Schema for completion. Use another path.';
  @override
  String outputOutsideProject(String path) =>
      '$path is outside the project once symbolic links are followed, so it is neither written nor deleted. Remove the link, or configure another path inside the project.';
  @override
  String outputFailed(String path, String reason) =>
      'Could not change $path ($reason).';
  @override
  String get outputRestored => 'The changes this run made were undone.';
  @override
  String outputNotRestored(String paths) =>
      'These files were not restored, because restoring failed or something else changed them meanwhile; check them with git: $paths';
  @override
  String outputSameFile(String path, String other) =>
      '$path and $other are the same file once symbolic links are followed, so the later write would replace the earlier one. Use another path.';
  @override
  String configUnreadable(String path, String reason) =>
      'Could not read the config file $path ($reason).';
  @override
  String patrolUnreadable(String path, String reason) =>
      'Could not read $path in the patrol package ($reason). Run flutter pub get again, then retry.';
  @override
  String patrolUnreadableForSchema(String path, String reason) =>
      'Could not read $path in the patrol package ($reason), so the schema has no list of platform: methods. Run flutter pub get again, then retry.';
  @override
  String initVscodeSkipped(String config) =>
      '$config cannot be read, so .vscode/settings.json was not created. Fix the errors above, then run init again.';

  // doctor
  @override
  String doctorTitle(String version) => 'scenario_patrol doctor ($version)';
  @override
  String get doctorError => 'error';
  @override
  String get doctorWarning => 'warning';
  @override
  String get doctorInfo => 'info';
  @override
  String get doctorFile => 'file';
  @override
  String get doctorFix => 'fix';
  @override
  String doctorSummary(int errors, int warnings) =>
      '$errors error(s), $warnings warning(s) in the checked items. doctor checks the setup only; the launch function and scenarios still have to work when the tests run.';
  @override
  String get doctorSectionConfig => 'Configuration';
  @override
  String get doctorSectionPackages => 'Packages';
  @override
  String get doctorSectionPatrolCli => 'patrol_cli';
  @override
  String get doctorSectionPubspec => 'patrol: in pubspec.yaml';
  @override
  String get doctorSectionAndroid => 'Android';
  @override
  String get doctorSectionIos => 'iOS';
  @override
  String get doctorSectionLaunch => 'Launch function and custom steps';
  @override
  String get doctorSectionEditor => 'Editor (VS Code)';
  @override
  String get doctorSectionGitignore => '.gitignore';
  @override
  String doctorConfigOk(String path) => '$path is valid';
  @override
  String doctorFileUnreadable(String path, String reason) =>
      'Could not read $path ($reason).';
  @override
  String get doctorPubspecMissing =>
      'There is no pubspec.yaml. Run doctor in the root of the Flutter project.';
  @override
  String get doctorPubspecMissingHint =>
      'Change to the project root (where pubspec.yaml is) and run it again.';
  @override
  String doctorPubspecInvalid(String detail) =>
      'pubspec.yaml is not valid YAML ($detail).';
  @override
  String get doctorPubspecSkipped =>
      'Not checked, because pubspec.yaml could not be read.';
  @override
  String get doctorPackageConfigMissing =>
      'Dependencies are not resolved (there is no .dart_tool/package_config.json).';
  @override
  String get doctorPubGetHint => 'Run flutter pub get.';
  @override
  String doctorPackageMissing(String package) =>
      '$package is not a dependency.';
  @override
  String doctorAddPackageHint(String package) =>
      'Run flutter pub add --dev $package.';
  @override
  String doctorVersionsOk(String runtime, String generator) =>
      'scenario_patrol $runtime / scenario_patrol_generator $generator';
  @override
  String doctorVersionsDiffer(String runtime, String generator) =>
      'scenario_patrol ($runtime) and scenario_patrol_generator ($generator) are different versions. They are made to be used at the same version.';
  @override
  String get doctorVersionsDifferHint =>
      'Remove scenario_patrol_generator from dependency_overrides in pubspec.yaml, if it is there, and run flutter pub get again.';
  @override
  String doctorRunningVersionDiffers(String running, String resolved) =>
      'The running scenario_patrol_generator is $running, but the project resolves $resolved.';
  @override
  String get doctorRunningVersionDiffersHint =>
      'Run it with dart run scenario_patrol, not a globally activated copy.';
  @override
  String doctorPatrolOk(String version, String range) =>
      'patrol $version (supported: $range)';
  @override
  String doctorPatrolUnsupported(String version, String range) =>
      'patrol $version is not supported (supported: $range).';
  @override
  String doctorPatrolUnsupportedHint(String range) =>
      'Set patrol: "$range" under dev_dependencies in pubspec.yaml and run flutter pub get.';
  @override
  String get doctorPatrolVersionUnknown => 'Could not read the patrol version.';
  @override
  String get doctorPatrolCliMissing =>
      'The patrol command (patrol_cli) was not found. Tests run with patrol test.';
  @override
  String get doctorPatrolCliMissingHint =>
      'Run flutter pub global activate patrol_cli and add ~/.pub-cache/bin (%LOCALAPPDATA%\\Pub\\Cache\\bin on Windows) to PATH.';
  @override
  String doctorPatrolCliFailed(String detail) =>
      'Could not read the patrol_cli version from patrol --version ($detail).';
  @override
  String doctorPatrolCliOk(String version) => 'patrol_cli $version';
  @override
  String doctorPatrolCliTooOld(String version, String minimum) =>
      'patrol_cli $version is too old. $minimum or later is needed (for the test discovery patrol 4.10 and later use).';
  @override
  String get doctorPatrolCliUpgradeHint =>
      'Run flutter pub global activate patrol_cli to update it.';
  @override
  String doctorPatrolCliCheckTable(String patrol, String cli) =>
      'Check that patrol $patrol works with patrol_cli $cli in Patrol\'s compatibility table.';
  @override
  String get doctorPatrolSectionMissing =>
      'pubspec.yaml has no patrol: section. patrol test reads the app name and package names from it.';
  @override
  String doctorPatrolSectionHint(
    String appName,
    String packageName,
    String bundleId,
  ) =>
      'Add this to pubspec.yaml (https://patrol.leancode.co/documentation):\npatrol:\n  app_name: $appName\n  android:\n    package_name: $packageName\n  ios:\n    bundle_id: $bundleId';
  @override
  String get doctorPatrolSectionNotMap =>
      'Write patrol: in pubspec.yaml as "key: value" pairs.';
  @override
  String get doctorAppNameMissing => 'patrol: has no app_name.';
  @override
  String get doctorAppNameHint =>
      'Add app_name: <the app name shown on the home screen> under patrol:. Patrol uses it to find the app in native interactions.';
  @override
  String doctorAppNameOk(String name) => 'app_name: $name';
  @override
  String get doctorPackageNameMissing =>
      'patrol: has no android.package_name. Tests cannot run on Android.';
  @override
  String doctorPackageNameHint(String applicationId, {required bool hasMap}) =>
      hasMap
      ? 'Add this to android: under patrol::\n    package_name: $applicationId'
      : 'Add this under patrol::\n  android:\n    package_name: $applicationId';
  @override
  String doctorPackageNameDiffers(String pubspec, String gradle) =>
      'android.package_name ($pubspec) differs from the applicationId in Gradle ($gradle).';
  @override
  String get doctorPackageNameDiffersHint =>
      'Use the ID of the app under test. If a flavor changes the ID, use that flavor\'s value.';
  @override
  String doctorPackageNameOk(String name) => 'android.package_name: $name';
  @override
  String get doctorBundleIdMissing =>
      'patrol: has no ios.bundle_id. Tests cannot run on iOS.';
  @override
  String doctorBundleIdHint(String bundleId, {required bool hasMap}) => hasMap
      ? 'Add this to ios: under patrol::\n    bundle_id: $bundleId'
      : 'Add this under patrol::\n  ios:\n    bundle_id: $bundleId';
  @override
  String doctorBundleIdDiffers(String pubspec, String found) =>
      'ios.bundle_id ($pubspec) matches none of the PRODUCT_BUNDLE_IDENTIFIER values in the Xcode project ($found).';
  @override
  String doctorBundleIdOk(String id) => 'ios.bundle_id: $id';
  @override
  String doctorPackageVersionUnknown(String package) =>
      'Could not read the version of $package.';
  @override
  String doctorPackageConfigFromParent(String path) =>
      'This project\'s packages do not seem to be resolved. $path in a folder above was used, but it does not list this project (it is not a member of that pub workspace).';
  @override
  String doctorExecutable(String name, String path) =>
      '$name: first on PATH is $path';
  @override
  String doctorExecutableNotOnPath(String name) =>
      '$name was not found on PATH.';
  @override
  String doctorGitNotUsed(String gitignore) =>
      'git could not be used, so $gitignore was read instead.';
  @override
  String doctorLockUnreadable(String path, String reason) =>
      'Could not read $path ($reason). Package versions were read from each package\'s pubspec.yaml instead.';
  @override
  String doctorScenariosUnlisted(String dir, String reason) =>
      'Could not list the scenario folder $dir ($reason), so the generated test files are not known: test_file_suffix is not compared with them, and .gitignore is checked for the output folder only.';
  @override
  String doctorUiTestRunnerIncludeFirst(String path) =>
      '$path has #include "PatrolGeneratedTests.inc" before PATROL_INTEGRATION_TEST_IOS_RUNNER_STATIC_BASE(RunnerUITests). The included test classes use the class the macro declares, so put the #include after the macro.';
  @override
  String doctorTestSuffixOk(String suffix) =>
      'test_file_suffix: $suffix (matches the generated test names)';
  @override
  String doctorTestSuffixMissed(String suffix, String files) =>
      'Some generated tests do not end with test_file_suffix under patrol: ($suffix): $files. patrol test will not find them.';
  @override
  String doctorTestSuffixUnchecked(String suffix) =>
      'Whether test_file_suffix ($suffix) matches the generated test names is checked once there are scenarios.';
  @override
  String doctorTestSuffixMismatch(String suffix) =>
      'test_file_suffix under patrol: ($suffix) does not match the generated test names (..._test.dart). patrol test will not find them.';
  @override
  String get doctorTestSuffixHint =>
      'Remove test_file_suffix from patrol: in pubspec.yaml, or set it to _test.dart.';
  @override
  String doctorManifestIntegrationTest(String output) =>
      'emit_test_manifest: true (build-time test discovery) is set, but the generated tests ($output) are under integration_test/. Build-time discovery cannot run there.';
  @override
  String get doctorManifestIntegrationTestHint =>
      'Move paths.output in scenario_patrol.yaml and test_directory in pubspec.yaml under patrol_test (https://patrol.leancode.co/documentation/ci/build-time-test-discovery).';
  @override
  String get doctorTestDirInvalid =>
      'Write test_directory under patrol: as a string.';
  @override
  String doctorTestDirOk(String testDir, String output) =>
      'Generated tests ($output) are inside Patrol\'s test_directory ($testDir)';
  @override
  String doctorTestDirMismatch(String testDir, String output) =>
      'Generated tests ($output) are outside Patrol\'s test_directory ($testDir). patrol test will not find them.';
  @override
  String doctorTestDirHint(String dir) =>
      'Set test_directory: $dir under patrol: in pubspec.yaml, or move paths.output in scenario_patrol.yaml inside test_directory.';
  @override
  String doctorPlatformSkipped(String dir) =>
      'Skipped: there is no $dir/ directory.';
  @override
  String doctorPlatformNotListed(String platform, String config) =>
      'Skipped: doctor.platforms in $config does not list $platform.';
  @override
  String doctorPlatformListedNoDir(String platform, String config) =>
      'doctor.platforms in $config lists $platform, but there is no $platform/ directory.';
  @override
  String doctorPlatformListedNoDirHint(String platform) =>
      'Remove $platform from doctor.platforms, or add the $platform/ project (flutter create --platforms $platform .).';
  @override
  String doctorPlatformNoScenarios(String platform) =>
      'Skipped: no scenario runs on $platform (every scenario\'s platforms leaves it out).';
  @override
  String doctorPlatformNoScenariosHint(String platform, String config) =>
      'To check $platform anyway, list it in doctor.platforms in $config:\ndoctor:\n  platforms: [android, ios]';
  @override
  String doctorPlatformOptOut(String platform) =>
      'If this project never runs its Patrol tests on $platform, these checks can be skipped.';
  @override
  String doctorPlatformOptOutHint(String other, String config) =>
      'Add this to $config:\ndoctor:\n  platforms: [$other]';
  @override
  String get doctorGradleMissing =>
      'There is no android/app/build.gradle.kts (or build.gradle).';
  @override
  String get doctorRunnerOk => 'testInstrumentationRunner is PatrolJUnitRunner';
  @override
  String get doctorRunnerMissing =>
      'testInstrumentationRunner is not set. Tests cannot run on Android.';
  @override
  String doctorRunnerWrong(String runner) =>
      'testInstrumentationRunner is $runner. Patrol tests need pl.leancode.patrol.PatrolJUnitRunner.';
  @override
  String doctorFlavorRunnerOk(String flavor) =>
      'testInstrumentationRunner of flavor $flavor is PatrolJUnitRunner';
  @override
  String doctorFlavorRunnerWrong(String flavor, String runner) =>
      'testInstrumentationRunner of flavor $flavor, which patrol: selects, is $runner. Patrol tests need pl.leancode.patrol.PatrolJUnitRunner.';
  @override
  String doctorFlavorRunnerHint(String file, String flavor) =>
      'In productFlavors of $file, set testInstrumentationRunner of flavor $flavor to pl.leancode.patrol.PatrolJUnitRunner, or remove it so that the one in defaultConfig applies.';
  @override
  String doctorRunnerElsewhere(String runner) =>
      'testInstrumentationRunner in defaultConfig is $runner; PatrolJUnitRunner is set only somewhere else (such as a flavor). Runs that do not select that flavor cannot run tests on Android.';
  @override
  String doctorRunnerHint(String file) =>
      'Add this to defaultConfig in $file (https://patrol.leancode.co/documentation):\n${_groovy(file) ? 'testInstrumentationRunner "pl.leancode.patrol.PatrolJUnitRunner"' : 'testInstrumentationRunner = "pl.leancode.patrol.PatrolJUnitRunner"'}';
  @override
  String get doctorClearPackageDataOk =>
      'clearPackageData clears app data between tests';
  @override
  String get doctorClearPackageDataMissing =>
      'clearPackageData is not set. Data from the previous test (such as a signed-in user) stays, which breaks what presets (given) expect.';
  @override
  String doctorClearPackageDataHint(String file) =>
      'Add this to defaultConfig in $file:\n${_groovy(file) ? 'testInstrumentationRunnerArguments clearPackageData: "true"' : 'testInstrumentationRunnerArguments["clearPackageData"] = "true"'}';
  @override
  String get doctorOrchestratorOk => 'Android Test Orchestrator is used';
  @override
  String get doctorOrchestratorMissing =>
      'Android Test Orchestrator is not set up. clearPackageData has no effect without it.';
  @override
  String get doctorOrchestratorDependencyMissing =>
      'testOptions execution is ANDROIDX_TEST_ORCHESTRATOR, but androidx.test:orchestrator is not a dependency.';
  @override
  String doctorOrchestratorHint(String file) =>
      'Add this to $file:\n${_groovy(file) ? 'android { testOptions { execution "ANDROIDX_TEST_ORCHESTRATOR" } }\ndependencies { androidTestUtil "androidx.test:orchestrator:1.5.1" }' : 'android { testOptions { execution = "ANDROIDX_TEST_ORCHESTRATOR" } }\ndependencies { androidTestUtil("androidx.test:orchestrator:1.5.1") }'}';
  @override
  String doctorMainActivityTestOk(String path) => path;
  @override
  String get doctorMainActivityTestMissing =>
      'There is no MainActivityTest.java. It is the entry point that runs the Dart tests on Android.';
  @override
  String doctorMainActivityTestNotPatrol(String path) =>
      '$path does not hand the Dart tests to PatrolJUnitRunner (listDartTests and runDartTest).';
  @override
  String get doctorMainActivityTestHint =>
      'Copy MainActivityTest.java from Patrol\'s setup guide into android/app/src/androidTest/java/<package path>/: https://patrol.leancode.co/documentation';
  @override
  String get doctorXcodeProjectMissing =>
      'There is no ios/Runner.xcodeproj/project.pbxproj.';
  @override
  String get doctorUiTestTargetOk =>
      'The Xcode project has a RunnerUITests target';
  @override
  String get doctorUiTestTargetMissing =>
      'The Xcode project has no RunnerUITests target. Tests cannot run on iOS.';
  @override
  String get doctorUiTestTargetHint =>
      'Open ios/Runner.xcworkspace in Xcode and add File > New > Target > UI Testing Bundle named RunnerUITests (Objective-C, target to be tested: Runner): https://patrol.leancode.co/documentation';
  @override
  String doctorUiTestRunnerOk(String path) =>
      '$path uses Patrol\'s test runner';
  @override
  String doctorUiTestRunnerMissing(String path) =>
      '$path does not use PATROL_INTEGRATION_TEST_IOS_RUNNER (or does not exist).';
  @override
  String doctorUiTestRunnerStaticMissing(String path) =>
      'emit_test_manifest: true (build-time test discovery) is set in pubspec.yaml, but $path does not have both PATROL_INTEGRATION_TEST_IOS_RUNNER_STATIC_BASE(RunnerUITests) and #include "PatrolGeneratedTests.inc". patrol test stops before building.';
  @override
  String doctorUiTestRunnerStaticIncomplete(String path) =>
      '$path uses PATROL_INTEGRATION_TEST_IOS_RUNNER_STATIC_BASE(RunnerUITests) without #include "PatrolGeneratedTests.inc". The generated tests never reach the iOS runner, with or without --emit-test-manifest.';
  @override
  String get doctorUiTestRunnerStaticHint =>
      'Make RunnerUITests.m contain (https://patrol.leancode.co/documentation/ci/build-time-test-discovery):\n@import XCTest;\n@import patrol;\n@import ObjectiveC.runtime;\n\nPATROL_INTEGRATION_TEST_IOS_RUNNER_STATIC_BASE(RunnerUITests)\n#include "PatrolGeneratedTests.inc"';
  @override
  String doctorUiTestRunnerStaticWithoutManifest(String path) =>
      '$path uses the runner for build-time test discovery (STATIC_BASE), but patrol: in pubspec.yaml does not set emit_test_manifest: true. Unless every run passes --emit-test-manifest, the iOS build fails.';
  @override
  String get doctorUiTestRunnerStaticWithoutManifestHint =>
      'Add emit_test_manifest: true under patrol: in pubspec.yaml. If every run passes --emit-test-manifest, this can be ignored.';
  @override
  String get doctorUiTestRunnerHint =>
      'Make RunnerUITests.m contain:\n@import XCTest;\n@import patrol;\n@import ObjectiveC.runtime;\n\nPATROL_INTEGRATION_TEST_IOS_RUNNER(RunnerUITests)';
  @override
  String get doctorPodfileOk => 'The Podfile has a RunnerUITests target';
  @override
  String get doctorPodfileMissing =>
      'The Podfile has no RunnerUITests target. With CocoaPods, RunnerUITests cannot load patrol.';
  @override
  String get doctorPodfileHint =>
      'Add this inside target \'Runner\' do in ios/Podfile, then run pod install:\n  target \'RunnerUITests\' do\n    inherit! :complete\n  end';
  @override
  String doctorLaunchOk(String function, String location) =>
      'Launch function $function ($location)';
  @override
  String doctorLaunchNotUsed(String mode) =>
      'app.launch is $mode, so no launch function is used.';
  @override
  String doctorLaunchNoWrap(String function, String presets) =>
      'There are presets ($presets), but the launch function $function does not call ctx.wrap(...). What presets register never reaches the app.';
  @override
  String get doctorLaunchNoWrapHint =>
      'Wrap the app widget with ctx.wrap, for example: await \$.pumpWidgetAndSettle(ctx.wrap(const MyApp()));\nIf it is called in another function, this warning can be ignored (it is checked at run time).';
  @override
  String doctorVscodeOk(String path) =>
      '$path maps scenarios to the JSON Schema';
  @override
  String get doctorVscodeMissing =>
      'There are no VS Code settings (.vscode/settings.json). Completion will not work while writing scenarios in VS Code. If the project does not use VS Code, this can be ignored.';
  @override
  String doctorVscodeNotMapped(String dirs) =>
      'yaml.schemas in .vscode/settings.json does not map the YAML in $dirs to .scenario_patrol/schema.json, so completion does not work there.';
  @override
  String get doctorVscodeInvalid => '.vscode/settings.json is not valid JSON.';
  @override
  String get doctorVscodeNoSchema =>
      '.vscode/settings.json does not map scenarios to the JSON Schema. Completion will not work.';
  @override
  String doctorVscodeHint(String snippet) =>
      'Add this to .vscode/settings.json and install the YAML extension (redhat.vscode-yaml):\n$snippet';
  @override
  String doctorSchemaMissing(String path) => '$path has not been written yet.';
  @override
  String get doctorSchemaMissingHint =>
      'Run dart run scenario_patrol generate (or schema).';
  @override
  String doctorIgnoredOk(String path) => '$path is ignored by .gitignore';
  @override
  String doctorNotIgnoredOk(String path) => '$path is committed';
  @override
  String doctorNotIgnored(String path) =>
      '$path is not in .gitignore, so generated files get committed.';
  @override
  String doctorNotIgnoredHint(String entry) =>
      'Add $entry to .gitignore (or, to commit them, set it to true under commit: in scenario_patrol.yaml).';
  @override
  String doctorIgnoredButCommitted(String path) =>
      'commit: in scenario_patrol.yaml says to commit $path, but .gitignore ignores it. generate --check fails in CI.';
  @override
  String get doctorIgnoredButCommittedHint =>
      'Remove it from .gitignore, or set the value under commit: to false.';
  @override
  String doctorSchemaNotIgnored(String path) =>
      '$path is not in .gitignore. The JSON Schema is built from the local patrol version and custom steps, so it is usually not committed.';
  @override
  String doctorSchemaNotIgnoredHint(String entry) =>
      'Add $entry to .gitignore.';
  @override
  String deviceSettingNotRestored(String method, String setting) =>
      '$method changes the device, and the change stays for later tests on it, even after a failure. Call enable$setting or disable$setting in teardown to set it back to the state other tests expect.';
  @override
  String dartFileUnreadable(String path, String reason) =>
      'Could not read $path ($reason). Custom steps and launch functions in it are not available.';

  static bool _groovy(String file) => file.endsWith('.gradle');
}

/// The changed files `generate --watch` names: the first three.
String _changedList(List<String> paths) => paths.length <= 3
    ? paths.join(', ')
    : '${paths.take(3).join(', ')} and ${paths.length - 3} more';
