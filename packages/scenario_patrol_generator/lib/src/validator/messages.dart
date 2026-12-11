import 'en_messages.dart';

/// Every user-facing message, so a language can be added in one place.
///
/// Selected by `messages.locale` in scenario_patrol.yaml: [JaMessages]
/// (`ja`, the default) or [EnMessages] (`en`).
abstract class Messages {
  static const locales = ['ja', 'en'];

  static Messages forLocale(String locale) =>
      locale == 'en' ? const EnMessages() : const JaMessages();

  String get didYouMean;

  // YAML syntax
  String yamlSyntax(String detail);
  String get fullWidthSpace;
  String get fullWidthColon;
  String get unquotedVariable;
  String get emptyFile;

  // Structure
  String expectedMap(String what);
  String expectedList(String what);
  String expectedString(String what);
  String expectedBool(String what);
  String expectedInt(String what);
  String expectedNumber(String what);
  String expectedPositiveNumber(String what);
  String expectedPositiveInt(String what);
  String expectedFiniteNumber(String what);
  String missingKey(String key, String where);
  String unknownKey(String key, String where);
  String notYetSupported(String what, String stage);
  String duplicateScenario(String name);
  String testNameTooLong(int bytes, int limit);
  String get testNameTooLongHint;
  String invalidPlatform(String value);
  String invalidChoice(String value, List<String> options);
  String get skipValue;

  // Steps
  String get stepShape;
  String get stepShapeHint;
  String unknownStep(String name);
  String renamedStep(String name, String renamed);
  String get renamedStepHint;
  String plannedStep(String name, String stage);
  String stepNeedsValue(String step, String example);
  String stepTakesNoValue(String step);
  String exampleHint(String example);
  String get fileWhere;
  String get scenarioWhere;
  String missingTarget(String step);
  String permissionNotOnPlatform(String platforms);
  String screenshotNotOnPlatform(String platforms);
  String screenshotWebNeedsPatrol412(String version);
  String envValueWritten(String step, String names);

  // Control flow
  String emptyNestedSteps(String what);
  String get onPlatformEmpty;
  String onPlatformExcluded(String platform);

  // Native steps
  String nativeShortLooksLikeId(String raw);
  String get nativeSelectorMixed;
  String get nativeSelectorNeedsOne;
  String webSelectorNeedsOne(String fields);
  String nativeSelectorMissingPlatform(String platform);
  String unknownSelectorField(String field, String platform);
  String get patrolNotFound;
  String unknownPlatformMethod(String name, String? version);
  String unknownPlatformArgument(String method, String arg);
  String missingPlatformArgument(String method, String arg);
  String nativeNotOnPlatform(String step, String platforms);
  String platformOnlyStep(String step, String platform);
  String fieldByText(String step);
  String get fieldByTextHint;
  String seeEnabledOption(String key);
  String pressBackUseGoBack();
  String platformMethodPerPlatform(String name);
  String platformMethodWebOrMacos(String name);

  // JSON Schema and the steps command
  String? stepDescription(String step);
  String get schemaFeature;
  String get schemaTags;
  String get schemaPlatforms;
  String get schemaVars;
  String get schemaConfig;
  String get schemaBackground;
  String get schemaTeardown;
  String get schemaScenarios;
  String get schemaScenarioName;
  String get schemaSkip;
  String get schemaDuration;
  String get schemaSettlePolicy;
  String get schemaVisibleText;
  String get schemaText;
  String get schemaTextContains;
  String get schemaType;
  String get schemaNativeText;
  String get schemaWebText;
  String get schemaNativeId;
  String schemaPlatformOnly(String platform);
  String schemaWritten(String path);
  String get patrolNotFoundForSchema;
  String get stepsBuiltIn;
  String get stepsCustom;
  String stepsPlatform(String? version);

  // ids
  String idsEmpty(String catalog);
  String get idsNoScenario;
  String get idsUnknownHeader;
  String idsChecked(
    int total,
    String dirs, {
    required int used,
    required int unused,
    required int unknown,
  });
  String idUnused(String id, String constant, String dirs);
  String idUnusedInScenarios(
    String id,
    String constant,
    String dirs,
    String scenarios,
  );
  String idUnusedHint(String constant, String catalog);
  String idsDirMissing(String dir);
  String get idsDirHint;
  String idsDartUnreadable(String file, String reason);
  String idsScenariosUnreadable(String path, String reason);

  // Selectors and values
  String unknownIdentifier(String id, String catalog);
  String newIdentifierHint(String id, String catalog, {required bool orText});
  String textLooksLikeIdentifier(String id);
  String get selectorNeedsOne;
  String selectorConflict(List<String> keys);
  String invalidTypeName(String name);
  String get flutterNotFound;
  String flutterUnreadable(String path, String reason);
  String unknownWidgetType(String name);
  String get unknownWidgetTypeHint;
  String ambiguousWidgetType(String name, List<String> locations);
  String abstractWidgetType(String name, String location);
  String genericWidgetType(String name, String location);
  String widgetTypeNoPackage(String name, String location);
  String get typeUseIdHint;
  String undefinedVariable(String name);
  String get unclosedVariable;
  String invalidVariable(String expression);
  String invalidDuration(String value);
  String get varValue;
  String exampleOutsideExamples(String column);
  String exampleColumnMissing(String column, int row, int line);
  String get examplesEmpty;
  String exampleRowShape(int row);
  String exampleValue(String column);
  String exampleValueVariable(String column);
  String duplicateExampleName(String name);
  String get duplicateExampleNameHint;
  String get schemaExamples;

  // Custom steps
  String unknownCustomStep(String name, String dirs);
  String missingStepArgument(String step, String arg);
  String unknownStepArgument(String step, String arg);
  String wrongArgumentType(String arg, String type);
  String typeName(String dartType);

  // Identifier catalog
  String catalogMissing(String path);
  String get catalogCategory;
  String invalidIdentifierName(String name);
  String duplicateIdentifier(String name, String other);
  String duplicateIdConstName(
    String name,
    String other,
    String location,
    String constName,
  );
  String duplicateOutput(String output, String other);
  String idsDartCollides(String idsDart, String scenario);
  String privateFunction(String name);
  String pathOutsideProject(String key, String value);
  String notGeneratedFile(String path);
  String dartFileUnreadable(String path, String reason);
  String deviceSettingNotRestored(String method, String setting);
  String pathReserved(String key, String value);
  String outputOutsideProject(String path);
  String outputFailed(String path, String reason);
  String get outputRestored;
  String outputNotRestored(String paths);
  String outputSameFile(String path, String other);
  String configUnreadable(String path, String reason);
  String patrolUnreadable(String path, String reason);
  String patrolUnreadableForSchema(String path, String reason);
  String initVscodeSkipped(String config);
  String scenariosDirMissing(String dir);

  // Config
  String configMissing(String path);
  String get configMissingHint;
  String widgetLaunchNeeds(String key);
  String invalidAppLocale(String value);
  String get invalidAppLocaleHint;

  // Dart discovery
  String dartParseError(String detail);
  String get stepFirstParam;
  String get stepParamsNamed;
  String stepParamType(String name, String type);
  String get stepReturnType;
  String stepNameFormat(String name);
  String stepNameClash(String name);
  String duplicateStepName(String name, String other);
  String get annotationNeedsName;
  String launchMissing(String dirs);
  String get launchMissingHint;
  String launchMultiple(String others);
  String get launchSignature;
  String presetNameFormat(String name);
  String duplicatePresetName(String name, String other);
  String get presetSignature;
  String unknownPreset(String name);
  String presetWrapsAppWithMain(String name);
  String get givenValue;
  String get schemaGiven;
  String get stepsPresets;
  String appProjectKey(String key);
  String get appArgName;
  String appArgValue(String name);
  String appArgsNeedFunction(String mode);
  String get schemaApp;
  String get schemaAppArgs;

  // Flows (include)
  String get flowWhere;
  String flowNameFormat(String name);
  String duplicateFlow(String name, String other);
  String get flowParamsValue;
  String flowParamFormat(String name);
  String duplicateFlowParam(String name);
  String flowParamReserved(String name);
  String flowUnreadable(String path, String reason);
  String scenarioUnreadable(String path, String reason);
  String catalogUnreadable(String path, String reason);
  String get unreadableFileHint;
  String circularInclude(String chain);
  String unknownFlow(String name, String dir);
  String get includeValue;
  String unknownFlowArg(String arg, String flow);
  String flowTakesNoArgs(String flow);
  String flowParamsHint(String flow, String params);
  String missingFlowArgs(String flow, String params);
  String flowParamShadowsVar(String param, String flow, String path);
  String flowParamShadowsVarHint(String param);
  String undefinedInFlow(String name, String flow);
  String flowInScenarios(String scenarios, String flows);
  String flowsDirIsScenarios(String dir);
  String flowNotIncluded(String name);
  String get stepsFlows;
  String get schemaFlowName;
  String get schemaFlowDescription;
  String get schemaFlowParams;
  String get schemaFlowSteps;

  // Commands
  String noScenarios(String dir);
  String leftoverTests(int count, String dir);
  String checkOutdated(String path);
  String checkMissing(String path);
  String checkStale(String path);
  String get checkHint;
  String checkUnreadable(String path);
  String get checkUnreadableHint;
  String leftoverCopy(String path);
  String leftoverCopyHint(String original);
  String outputUnreadable(String path);
  String get outputUnreadableHint;
  String asideNotDeleted(String path);
  String summary(int errors, int warnings);
  String generated(int tests, String idsPath);
  String get watchStarted;
  String watchChanged(List<String> paths);
  String get watchKept;
  String watchRunFailed(String reason);
  String watchWatcherFailed(String dir, String reason);
  String get watchStopped;
  String builderNoScenarioSources(String dir);
  String get builderNoScenarioSourcesHint;
  String validated(int files, {int warnings = 0});
  String get checkPassed;
  String testRunning(String command);
  String testPatrolNotFound(String executable);
  String testPatrolNotStarted(String executable, String reason);
  String testTargetComma(String test);
  String testNothingToRun(String dir);
  String testPathNotFound(String path);
  String testNotInScenarios(String path, String dir);
  String testNotScenario(String path);
  String testNoScenariosIn(String path);
  String initCreated(String path);
  String initSkipped(String path);
  String initGitignore(String entry);
  String get initNext;
  String initVscodeExists(String path, String snippet);

  // doctor
  String doctorTitle(String version);
  String get doctorError;
  String get doctorWarning;
  String get doctorInfo;
  String get doctorFile;
  String get doctorFix;
  String doctorSummary(int errors, int warnings);
  String get doctorSectionConfig;
  String get doctorSectionPackages;
  String get doctorSectionPatrolCli;
  String get doctorSectionPubspec;
  String get doctorSectionAndroid;
  String get doctorSectionIos;
  String get doctorSectionLaunch;
  String get doctorSectionEditor;
  String get doctorSectionGitignore;
  String doctorConfigOk(String path);
  String doctorFileUnreadable(String path, String reason);
  String get doctorPubspecMissing;
  String get doctorPubspecMissingHint;
  String doctorPubspecInvalid(String detail);
  String get doctorPubspecSkipped;
  String get doctorPackageConfigMissing;
  String get doctorPubGetHint;
  String doctorPackageMissing(String package);
  String doctorAddPackageHint(String package);
  String doctorVersionsOk(String runtime, String generator);
  String doctorVersionsDiffer(String runtime, String generator);
  String get doctorVersionsDifferHint;
  String doctorRunningVersionDiffers(String running, String resolved);
  String get doctorRunningVersionDiffersHint;
  String doctorPatrolOk(String version, String range);
  String doctorPatrolUnsupported(String version, String range);
  String doctorPatrolUnsupportedHint(String range);
  String get doctorPatrolVersionUnknown;
  String get doctorPatrolCliMissing;
  String get doctorPatrolCliMissingHint;
  String doctorPatrolCliFailed(String detail);
  String doctorPatrolCliOk(String version);
  String doctorPatrolCliTooOld(String version, String minimum);
  String get doctorPatrolCliUpgradeHint;
  String doctorPatrolCliCheckTable(String patrol, String cli);
  String get doctorPatrolSectionMissing;
  String doctorPatrolSectionHint(
    String appName,
    String packageName,
    String bundleId,
  );
  String get doctorPatrolSectionNotMap;
  String get doctorAppNameMissing;
  String get doctorAppNameHint;
  String doctorAppNameOk(String name);
  String get doctorPackageNameMissing;
  String doctorPackageNameHint(String applicationId, {required bool hasMap});
  String doctorPackageNameDiffers(String pubspec, String gradle);
  String get doctorPackageNameDiffersHint;
  String doctorPackageNameOk(String name);
  String get doctorBundleIdMissing;
  String doctorBundleIdHint(String bundleId, {required bool hasMap});
  String doctorBundleIdDiffers(String pubspec, String found);
  String doctorBundleIdOk(String id);
  String doctorPackageVersionUnknown(String package);
  String doctorLockUnreadable(String path, String reason);
  String doctorPackageConfigFromParent(String path);
  String doctorExecutable(String name, String path);
  String doctorExecutableNotOnPath(String name);
  String doctorGitNotUsed(String gitignore);
  String doctorScenariosUnlisted(String dir, String reason);
  String doctorUiTestRunnerIncludeFirst(String path);
  String doctorTestSuffixOk(String suffix);
  String doctorTestSuffixMismatch(String suffix);
  String doctorTestSuffixMissed(String suffix, String files);
  String doctorTestSuffixUnchecked(String suffix);
  String get doctorTestSuffixHint;
  String doctorManifestIntegrationTest(String output);
  String get doctorManifestIntegrationTestHint;
  String get doctorTestDirInvalid;
  String doctorTestDirOk(String testDir, String output);
  String doctorTestDirMismatch(String testDir, String output);
  String doctorTestDirHint(String dir);
  String doctorPlatformSkipped(String dir);
  String doctorPlatformNotListed(String platform, String config);
  String doctorPlatformListedNoDir(String platform, String config);
  String doctorPlatformListedNoDirHint(String platform);
  String doctorPlatformNoScenarios(String platform);
  String doctorPlatformNoScenariosHint(String platform, String config);
  String doctorPlatformOptOut(String platform);
  String doctorPlatformOptOutHint(String other, String config);
  String get doctorGradleMissing;
  String get doctorRunnerOk;
  String get doctorRunnerMissing;
  String doctorRunnerWrong(String runner);
  String doctorFlavorRunnerOk(String flavor);
  String doctorFlavorRunnerWrong(String flavor, String runner);
  String doctorFlavorRunnerHint(String file, String flavor);
  String doctorRunnerElsewhere(String runner);
  String doctorRunnerHint(String file);
  String get doctorClearPackageDataOk;
  String get doctorClearPackageDataMissing;
  String doctorClearPackageDataHint(String file);
  String get doctorOrchestratorOk;
  String get doctorOrchestratorMissing;
  String get doctorOrchestratorDependencyMissing;
  String doctorOrchestratorHint(String file);
  String doctorMainActivityTestOk(String path);
  String get doctorMainActivityTestMissing;
  String doctorMainActivityTestNotPatrol(String path);
  String get doctorMainActivityTestHint;
  String get doctorXcodeProjectMissing;
  String get doctorUiTestTargetOk;
  String get doctorUiTestTargetMissing;
  String get doctorUiTestTargetHint;
  String doctorUiTestRunnerOk(String path);
  String doctorUiTestRunnerMissing(String path);
  String get doctorUiTestRunnerHint;
  String doctorUiTestRunnerStaticMissing(String path);
  String get doctorUiTestRunnerStaticHint;
  String doctorUiTestRunnerStaticIncomplete(String path);
  String doctorUiTestRunnerStaticWithoutManifest(String path);
  String get doctorUiTestRunnerStaticWithoutManifestHint;
  String get doctorPodfileOk;
  String get doctorPodfileMissing;
  String get doctorPodfileHint;
  String doctorLaunchOk(String function, String location);
  String doctorLaunchNotUsed(String mode);
  String doctorLaunchNoWrap(String function, String presets);
  String get doctorLaunchNoWrapHint;
  String doctorVscodeOk(String path);
  String get doctorVscodeMissing;
  String get doctorVscodeNoSchema;
  String doctorVscodeNotMapped(String dirs);
  String get doctorVscodeInvalid;
  String doctorVscodeHint(String snippet);
  String doctorSchemaMissing(String path);
  String get doctorSchemaMissingHint;
  String doctorIgnoredOk(String path);
  String doctorNotIgnoredOk(String path);
  String doctorNotIgnored(String path);
  String doctorNotIgnoredHint(String entry);
  String doctorIgnoredButCommitted(String path);
  String get doctorIgnoredButCommittedHint;
  String doctorSchemaNotIgnored(String path);
  String doctorSchemaNotIgnoredHint(String entry);
}

class JaMessages implements Messages {
  const JaMessages();

  @override
  String get didYouMean => 'もしかして';

  @override
  String yamlSyntax(String detail) => 'YAML の書き方に誤りがあります: $detail';
  @override
  String get fullWidthSpace => '全角スペースが入っています。インデントやキーの前後には半角スペースを使ってください。';
  @override
  String get fullWidthColon => '全角のコロン「：」が使われています。半角の「:」に直してください。';
  @override
  String get unquotedVariable =>
      '{ } の中の \${...} は引用符で囲んでください。\n例: { target: login_email, text: "\${env.EMAIL}" }';
  @override
  String get emptyFile => 'ファイルが空です。';

  @override
  String expectedMap(String what) => '$what は「キー: 値」の形で書いてください。';
  @override
  String expectedList(String what) => '$what はリスト（「- 」で始まる行）で書いてください。';
  @override
  String expectedString(String what) => '$what は文字列で書いてください。';
  @override
  String expectedBool(String what) => '$what は true か false で書いてください。';
  @override
  String expectedInt(String what) => '$what は 0 以上の整数で書いてください。';
  @override
  String expectedNumber(String what) => '$what は数値で書いてください。';
  @override
  String expectedPositiveNumber(String what) => '$what は 0 より大きい数値で書いてください。';
  @override
  String expectedPositiveInt(String what) => '$what は 1 以上の整数で書いてください。';
  @override
  String expectedFiniteNumber(String what) =>
      '$what に .inf や .nan は使えません。有限の数値で書いてください。';
  @override
  String missingKey(String key, String where) => '$where に必須のキー "$key" がありません。';
  @override
  String unknownKey(String key, String where) => '$where に "$key" というキーはありません。';
  @override
  String notYetSupported(String what, String stage) =>
      '$what は $stage で対応予定で、このバージョンではまだ使えません。';
  @override
  String testNameTooLong(int bytes, int limit) =>
      'テスト名が長すぎます（$bytes バイト、Android の上限は $limit バイト）。Android ではテストの実行が途中で止まり、残りのシナリオが実行されません。feature かシナリオ名を短くしてください。';
  @override
  String get testNameTooLongHint =>
      'テスト名は、生成ファイルのパス・feature・シナリオ名をつないだものです。日本語は 1 文字 3 バイトです。';
  @override
  String duplicateScenario(String name) =>
      'シナリオ名 "$name" が重複しています。同じ名前だと --name での絞り込みやレポートで区別できません。';
  @override
  String invalidPlatform(String value) =>
      '"$value" は platforms に書けません。android / ios / web / macos のいずれかを書いてください。';
  @override
  String invalidChoice(String value, List<String> options) =>
      '"$value" は使えません。${options.join(' / ')} のいずれかを書いてください。';
  @override
  String get skipValue => 'skip は true か、スキップする理由（文字列）で書いてください。';

  @override
  String get stepShape => 'ステップは「名前: 値」の形で、1 項目に 1 つずつ書いてください。';
  @override
  String get stepShapeHint => '値の行のインデントがずれていないか、「- 」が抜けていないか確認してください。';
  @override
  String unknownStep(String name) => '"$name" というステップはありません。';
  @override
  String renamedStep(String name, String renamed) =>
      '"$name" は 1.0 で "$renamed" に名前が変わりました。"$renamed" と書いてください。引数は同じです。';
  @override
  String get renamedStepHint =>
      'ドキュメントの「Upgrading」（移行ガイド）を見てください: https://masa-futa.github.io/scenario_patrol/ja/migration';
  @override
  String plannedStep(String name, String stage) =>
      '"$name" は $stage で対応予定のステップで、このバージョンではまだ使えません。';
  @override
  String stepNeedsValue(String step, String example) =>
      '"$step" には値が必要です。例: $example';
  @override
  String stepTakesNoValue(String step) => '"$step" には値を書かないでください。';
  @override
  String exampleHint(String example) => '例: $example';
  @override
  String get fileWhere => 'ファイルの先頭';
  @override
  String get scenarioWhere => 'シナリオ';
  @override
  String missingTarget(String step) => '"$step" の対象の要素を target に書いてください。';
  @override
  String permissionNotOnPlatform(String platforms) =>
      'permission は android / ios でだけ動きます。platforms にある $platforms では何もしません。';
  @override
  String screenshotNotOnPlatform(String platforms) =>
      'screenshot は patrol 4.x では android と web でだけ撮れます。platforms にある $platforms では何もしません（iOS は patrol 5.0 から対応）。';

  @override
  String screenshotWebNeedsPatrol412(String version) =>
      'screenshot は web では patrol 4.12 から撮れます。このプロジェクトの patrol $version では何もしません。';

  @override
  String envValueWritten(String step, String names) =>
      '$step は値をログや成果物にそのまま書き出すので、--dart-define の値（$names）が CI のログなどから読めるようになります。秘密の値でないことを確かめてください。';

  @override
  String emptyNestedSteps(String what) => '$what にステップを 1 つ以上書いてください。';
  @override
  String get onPlatformEmpty =>
      'onPlatform には android / ios / web / macos のどれかを書き、その下にステップを並べてください。';
  @override
  String onPlatformExcluded(String platform) =>
      '$platform のステップは実行されません。シナリオ（またはファイル）の platforms か外側の onPlatform によって、ここは $platform では実行されないためです。';

  @override
  String nativeShortLooksLikeId(String raw) =>
      'OS の画面の要素は、短い書き方だと表示テキストとして探します。"$raw" が表示テキストなら { text: $raw }、Android の resource ID や iOS の identifier なら { id: $raw } と書いてください。';
  @override
  String get nativeSelectorMixed =>
      'text / textContains / id / index と android / ios は一緒に書けません。両方の OS で同じなら前者、OS ごとに違うなら android / ios に分けて書いてください。';
  @override
  String get nativeSelectorNeedsOne =>
      '要素の指定には text / textContains / id のどれか、または android / ios を書いてください。';
  @override
  String webSelectorNeedsOne(String fields) =>
      'web の要素の指定には $fields のどれかを書いてください。';
  @override
  String nativeSelectorMissingPlatform(String platform) =>
      '$platform 用の指定がありません。$platform: { ... } を追加するか、シナリオの platforms から $platform を外してください。';
  @override
  String unknownSelectorField(String field, String platform) =>
      '$platform の要素の指定に "$field" はありません。';
  @override
  String get patrolNotFound =>
      'patrol パッケージが見つかりません。プロジェクトで flutter pub get を実行してから、もう一度試してください。';
  @override
  String unknownPlatformMethod(String name, String? version) =>
      '\$.platform に "$name" はありません${version == null ? '' : '（patrol $version）'}。';
  @override
  String unknownPlatformArgument(String method, String arg) =>
      '"$method" に引数 "$arg" はありません。';
  @override
  String missingPlatformArgument(String method, String arg) =>
      '"$method" には引数 "$arg" が必要です。';
  @override
  String nativeNotOnPlatform(String step, String platforms) =>
      '"$step" は android / ios の OS の画面を操作するステップなので、platforms にある $platforms では使えません。';
  @override
  String fieldByText(String step) =>
      '"$step" はテキスト欄を識別子で探します。表示テキストでは欄は見つかりません（見つかるのはラベルなどの文字で、その中に欄はありません。欄に入力された文字は探しません）。';
  @override
  String get fieldByTextHint =>
      'テキスト欄に識別子を付けて（e2e/test_ids.yaml とアプリの Key）、target に書いてください。';
  @override
  String seeEnabledOption(String key) =>
      '"see" には "$key" を書けません。押せる状態かどうかは、seeEnabled（押せる）か seeDisabled（押せない・グレーアウト）で確かめてください。例: seeDisabled: reset_button';
  @override
  String platformOnlyStep(String step, String platform) =>
      '"$step" は $platform でだけ使えます。シナリオ（またはファイル）の platforms を [$platform] にしてください。';
  @override
  String pressBackUseGoBack() => 'アプリの中で前の画面に戻るだけなら、iOS でも使える goBack を使えます。';
  @override
  String platformMethodPerPlatform(String name) =>
      '"$name" は android と ios で引数が違うため、どちらか一方のシナリオでだけ使えます。platforms を [android] か [ios] にしてください。';
  @override
  String platformMethodWebOrMacos(String name) =>
      '"$name" は web と macos で別のメソッドなので、どちらか一方のシナリオでだけ使えます。platforms を [web] か [macos] にするか、onPlatform で分けてください。';
  static const _stepDescriptions = {
    'launch': 'アプリを起動する。シナリオの最初に書く',
    'tap': '要素をタップする（表示されるまで待つ）',
    'longPress': '要素を長押しする（表示されるまで待つ）',
    'enterText': 'テキスト欄に文字を入力する。target と text を書く',
    'clear': 'テキスト欄を空にする',
    'scrollTo': '要素が見えるまでスクロールする',
    'swipe': '要素の上でスワイプする。direction は指を動かす向き（up / down / left / right）',
    'pullToRefresh': 'リストを下に引っ張って更新する',
    'see': '要素が表示されていることを確かめる（表示されるまで待つ）',
    'notSee': '要素がないことを確かめる（消えるまで待つ）',
    'seeCount': '要素がちょうど count 個あることを確かめる（待たない）',
    'seeText': '要素に表示されている文字が text と一致することを確かめる',
    'seeEnabled': 'ボタンや入力欄が押せる・使える状態であることを確かめる（その状態になるまで待つ）',
    'seeDisabled': 'ボタンや入力欄が押せない（グレーアウトした）状態であることを確かめる（その状態になるまで待つ）',
    'waitUntilVisible': '要素が表示されるまで待つ（エンジニア向け。ふだんは see を使う）',
    'waitUntilExists': '要素が画面外も含めて存在するまで待つ（エンジニア向け）',
    'waitUntilGone': '要素が消えるまで待つ（エンジニア向け。ふだんは notSee を使う）',
    'goBack': '前の画面に戻る（iOS・Android。OS の戻る操作と同じく、ダイアログも閉じる）',
    'pumpAndSettle': '画面の動きが落ち着くまで待つ（エンジニア向け）',
    'pump': '決まった時間だけ進める。終わらないアニメーション向け（エンジニア向け）',
    'permission':
        'OS の許可ダイアログに答える（allow / allowOnce / deny、または { location: fine | coarse }）。ダイアログがなければ何もしない',
    'screenshot': 'スクリーンショットを撮る。値はファイル名に付く名前',
    'log': 'Patrol のログに 1 行書く',
    'repeat': 'steps のステップを times 回くり返す',
    'ifVisible': '要素がいま表示されていれば then、なければ else のステップを実行する（待たない）',
    'onPlatform': 'テストを実行するプラットフォーム（android / ios / web / macos）ごとに違うステップを実行する',
    'optional': 'ステップを実行し、失敗したらログに書いて先へ進む',
    'nativeTap': 'OS の画面の要素をタップする（WebView、ほかのアプリ、設定画面など）。短い書き方は表示テキスト',
    'nativeEnterText': 'OS の画面のテキスト欄に入力する。target と text を書く',
    'openUrl': 'URL（ディープリンク）を開く',
    'pressHome': 'ホーム画面に戻る',
    'pressBack':
        'OS の戻るボタンを押す（Android のみ。platforms を [android] にする。アプリの中で戻るだけなら goBack）',
    'platform': r'Patrol の $.platform のメソッドを呼ぶ（enableWifi など）',
    'step': 'エンジニアが Dart で書いたカスタムステップを呼ぶ',
    'include': 'フローファイルのステップを実行する。{ flow: 名前, パラメーター: 値 }',
  };
  @override
  String? stepDescription(String step) => _stepDescriptions[step];
  @override
  String get schemaFeature => '機能の名前。生成されるテストのグループ名になる';
  @override
  String get schemaTags => 'タグ。patrol test --tags で絞り込める';
  @override
  String get schemaPlatforms => '対象のプラットフォーム。省略するとすべて';
  @override
  String get schemaVars => r'ファイル内で ${名前} として使う値';
  @override
  String get schemaConfig => 'Patrol の待ち時間などの設定（PatrolTesterConfig と同じ名前）';
  @override
  String get schemaBackground => '各シナリオの最初に実行するステップ';
  @override
  String get schemaTeardown => '各シナリオの最後に必ず実行するステップ（途中で失敗しても実行する）';
  @override
  String get schemaScenarios => 'シナリオの一覧。1 つが 1 つのテストになる';
  @override
  String get schemaScenarioName => 'シナリオの名前。ファイル内で重複しないようにする';
  @override
  String get schemaSkip => 'true か理由の文字列で、このシナリオを飛ばす';
  @override
  String get schemaDuration => '時間。500ms / 10s / 2m のように単位を付ける';
  @override
  String get schemaSettlePolicy =>
      '操作のあとに画面が落ち着くのを待つか（settle / trySettle / noSettle）';
  @override
  String get schemaVisibleText =>
      '表示テキスト。小文字・数字・_ だけの文字列は識別子として扱うので、その形の表示テキストは { text: ... } と書く';
  @override
  String get schemaText => '表示テキスト（完全一致）';
  @override
  String get schemaTextContains => '表示テキスト（部分一致）';
  @override
  String get schemaType =>
      'ウィジェットのクラス名（エンジニア向け。Flutter の widgets / material / cupertino か、アプリの lib/ のクラス）';
  @override
  String get schemaNativeText => 'OS の画面の表示テキスト（短い書き方は常に表示テキスト）';
  @override
  String get schemaWebText => 'web ページの要素の表示テキスト（短い書き方は常に表示テキスト）';
  @override
  String get schemaNativeId => 'Android の resource ID / iOS の identifier';
  @override
  String schemaPlatformOnly(String platform) => '（$platform のみ）';
  @override
  String schemaWritten(String path) => 'JSON Schema を $path に書き出しました。';
  @override
  String get patrolNotFoundForSchema =>
      r'patrol パッケージが見つからないため、platform: のメソッド一覧を入れずに書き出しました。flutter pub get のあとでもう一度実行してください。';
  @override
  String get stepsBuiltIn => '組み込みステップ';
  @override
  String get stepsCustom => 'カスタムステップ（step:）';
  @override
  String stepsPlatform(String? version) =>
      'platform: で呼べるメソッド${version == null ? '' : '（patrol $version）'}';

  // ids
  @override
  String idsEmpty(String catalog) => '$catalog に識別子がありません。';
  @override
  String get idsNoScenario => '（どのシナリオも使っていない）';
  @override
  String get idsUnknownHeader => '確かめられなかった識別子（実行時に組み立てる Key がこれかもしれません）:';
  @override
  String idsChecked(
    int total,
    String dirs, {
    required int used,
    required int unused,
    required int unknown,
  }) =>
      '$dirs の Key と識別子 $total 個を照らし合わせました: 使われている $used 個、使われていない $unused 個、確かめられなかった $unknown 個。';
  @override
  String idUnused(String id, String constant, String dirs) =>
      '識別子 "$id" を Key に付けたウィジェットが $dirs にありません（$constant も Key(\'$id\') も見つかりません）。';
  @override
  String idUnusedInScenarios(
    String id,
    String constant,
    String dirs,
    String scenarios,
  ) =>
      '識別子 "$id" を Key に付けたウィジェットが $dirs にありません（$constant も Key(\'$id\') も見つかりません）。$scenarios で使っています。$dirs の外（--dir で渡していないパッケージなど）にもこの Key がなければ、そのテストは要素を見つけられず失敗します。';
  @override
  String idUnusedHint(String constant, String catalog) =>
      '目的のウィジェットに key: $constant を付けてください（エンジニアの作業です）。もう要らない識別子なら $catalog から消してください。';
  @override
  String idsDirMissing(String dir) => 'ディレクトリ $dir がないため、アプリの Key を探せませんでした。';
  @override
  String get idsDirHint => 'アプリの Dart コードがあるディレクトリを --dir で渡してください（既定は lib）。';
  @override
  String idsDartUnreadable(String file, String reason) =>
      '$file を読めなかったため（$reason）、その中の Key は確かめていません。';
  @override
  String idsScenariosUnreadable(String path, String reason) =>
      '$path を読めなかったため（$reason）、どのシナリオが識別子を使っているかは分かりません。カタログの一覧と照らし合わせは続けます。';
  @override
  String unknownIdentifier(String id, String catalog) =>
      '識別子 "$id" は $catalog にありません。';
  @override
  String newIdentifierHint(String id, String catalog, {required bool orText}) =>
      '新しい識別子なら、$catalog に追加し、アプリの要素に同じ Key を付けてもらってください（ふつうはエンジニアの作業です）。'
      '${orText ? '表示テキストのつもりなら { text: $id } と書いてください。' : ''}';
  @override
  String textLooksLikeIdentifier(String id) =>
      '小文字・数字・_ だけの文字列は識別子として扱われます。表示テキスト "$id" を指定する場合は { text: $id } と書いてください。';
  @override
  String get selectorNeedsOne =>
      '要素の指定には id / text / textContains / type のどれか 1 つを書いてください。';
  @override
  String selectorConflict(List<String> keys) =>
      '${keys.join(' と ')} は同時に書けません。どれか 1 つにしてください。';
  @override
  String invalidTypeName(String name) =>
      '"$name" はクラス名として使えません。ElevatedButton のようにウィジェットのクラス名を書いてください（型引数と _ で始まる非公開のクラスは使えません）。';
  @override
  String get flutterNotFound =>
      'flutter パッケージが見つからないため、type のクラスを確かめられません。プロジェクトで flutter pub get を実行してから、もう一度試してください。';
  @override
  String flutterUnreadable(String path, String reason) =>
      'type のクラスを探すためのファイル $path を読めませんでした（$reason）。flutter pub get をやり直してから、もう一度試してください。';
  @override
  String unknownWidgetType(String name) =>
      'クラス "$name" は、Flutter の widgets / material / cupertino にも、アプリの lib/ にもありません。';
  @override
  String get unknownWidgetTypeHint =>
      'type で指定できるのは、Flutter の widgets / material / cupertino のウィジェットと、アプリの lib/ で宣言したクラスです。ほかのパッケージのウィジェットは id で指定してください。';
  @override
  String ambiguousWidgetType(String name, List<String> locations) =>
      'クラス "$name" は複数の場所で宣言されていて、どれか決められません: ${locations.join(', ')}';
  @override
  String abstractWidgetType(String name, String location) =>
      '"$name" は抽象クラスです（$location）。型による指定はウィジェットの実際のクラスと完全に一致するものだけを探すので、具体的なクラス（たとえば ButtonStyleButton ではなく ElevatedButton）を書いてください。';
  @override
  String genericWidgetType(String name, String location) =>
      '"$name" は型引数を持つクラスです（$location）。型による指定は型引数まで一致するものだけを探しますが、type には型引数を書けません。';
  @override
  String widgetTypeNoPackage(String name, String location) =>
      '"$name" はアプリで宣言されています（$location）が、pubspec.yaml からパッケージ名を読めないため、生成するコードで import できません。';
  @override
  String get typeUseIdHint => 'この要素は id で指定してください。';
  @override
  String undefinedVariable(String name) =>
      '変数 "$name" は定義されていません。vars に追加するか、名前を確認してください。';
  @override
  String get unclosedVariable => '"\${" が "}" で閉じられていません。';
  @override
  String invalidVariable(String expression) =>
      '"\${$expression}" は変数として読めません。\${名前} か \${env.名前} の形で書いてください。';
  @override
  String invalidDuration(String value) =>
      '"$value" は時間として読めません。500ms / 10s / 2m のように単位を付けて書いてください。';
  @override
  String get varValue => 'vars の値は文字列か数値で書いてください。';
  @override
  String exampleOutsideExamples(String column) =>
      '"\${example.$column}" は examples のあるシナリオの name・steps・app.args でだけ使えます。シナリオに examples を書くか、\${名前}（vars）を使ってください。';
  @override
  String exampleColumnMissing(String column, int row, int line) =>
      'examples の $row 行目（$line 行）に列 "$column" がありません。その行に $column を書くか、列の名前を確認してください。';
  @override
  String get examplesEmpty => 'examples に行がありません。1 行以上書くか、examples を消してください。';
  @override
  String exampleRowShape(int row) =>
      'examples の $row 行目が「列: 値」の形になっていません。{ email: abc, message: エラー } のように書いてください。';
  @override
  String exampleValue(String column) =>
      'examples の列 "$column" の値は文字列か数値で書いてください。空の値は "" と書きます。';
  @override
  String exampleValueVariable(String column) =>
      'examples の列 "$column" の値に \${...} は書けません。値はそのままの文字として使われます。env の値は steps に直接 \${env.名前} と書いてください。';
  @override
  String duplicateExampleName(String name) =>
      'examples の行から作ったテスト名 "$name" が重複しています。同じ名前だと --name での絞り込みやレポートで区別できません。';
  @override
  String get duplicateExampleNameHint =>
      r'行ごとに違う列をシナリオの name に入れてください（例: name: "${example.case} のときエラーになる"）。';

  @override
  String unknownCustomStep(String name, String dirs) =>
      'カスタムステップ "$name" が見つかりません。@ScenarioStep(\'$name\') を付けた関数が $dirs にあるか確認してください。';
  @override
  String missingStepArgument(String step, String arg) =>
      'カスタムステップ "$step" には引数 "$arg" が必要です。';
  @override
  String unknownStepArgument(String step, String arg) =>
      'カスタムステップ "$step" に引数 "$arg" はありません。';
  @override
  String wrongArgumentType(String arg, String type) =>
      '引数 "$arg" には${typeName(type)}を書いてください。';
  @override
  String typeName(String dartType) {
    final list = RegExp(r'^List<(.+)>$').firstMatch(dartType);
    if (list != null) return '${typeName(list.group(1)!)}のリスト';
    return switch (dartType) {
      'String' => '文字列',
      'int' => '整数',
      'double' => '数値',
      'bool' => ' true か false ',
      'Duration' => '時間（例: 500ms、10s）',
      _ => dartType,
    };
  }

  @override
  String catalogMissing(String path) => '識別子カタログ $path がありません。空でもよいので作成してください。';
  @override
  String get catalogCategory =>
      'カテゴリの下には「識別子: 説明」を並べてください。\n例:\nauth:\n  login_submit: ログインボタン';
  @override
  String invalidIdentifierName(String name) =>
      '識別子 "$name" は小文字の snake_case（例: login_submit）で書いてください。';
  @override
  String duplicateIdentifier(String name, String other) =>
      '識別子 "$name" は $other ですでに定義されています。識別子はカタログ全体で一意にしてください。';

  @override
  String duplicateIdConstName(
    String name,
    String other,
    String location,
    String constName,
  ) =>
      '識別子 "$name" と "$other"（$location）は、どちらも定数 TestIds.$constName になります。どちらかの名前を変えてください。';
  @override
  String duplicateOutput(String output, String other) =>
      'このファイルと $other は、どちらも $output に出力されます。どちらかのファイル名を変えてください。';
  @override
  String pathOutsideProject(String key, String value) =>
      '$key の "$value" はプロジェクトの外を指しています。プロジェクト内の相対パスを書いてください。';
  @override
  String notGeneratedFile(String path) =>
      '$path は scenario_patrol が生成したファイルではないため、上書きしません。別の出力先を設定するか、このファイルを移動してください。';
  @override
  String scenariosDirMissing(String dir) =>
      'シナリオのディレクトリ $dir がありません。scenario_patrol.yaml の paths.scenarios を確認してください。';
  @override
  String idsDartCollides(String idsDart, String scenario) =>
      'paths.ids_dart の $idsDart は、$scenario から生成されるテストと同じファイルです。別のパスにしてください。';
  @override
  String privateFunction(String name) =>
      '関数 $name は _ で始まる非公開の関数なので、生成されたテストから呼べません。_ を外した名前にしてください。';

  @override
  String configMissing(String path) => '設定ファイル $path がありません。';
  @override
  String get configMissingHint => 'dart run scenario_patrol init で作成できます。';
  @override
  String invalidAppLocale(String value) =>
      'app.locale の "$value" は言語タグとして読めません。';
  @override
  String get invalidAppLocaleHint =>
      '言語、必要なら文字（4 文字）と地域（2 文字か 3 桁）を - か _ でつないで書きます（ja、en-US、zh-Hant-TW、es-419）。起動関数には Locale として渡ります。';
  @override
  String widgetLaunchNeeds(String key) =>
      'app.launch が widget / main のときは app.$key が必要です。';

  @override
  String dartParseError(String detail) => 'Dart ファイルを解析できません: $detail';
  @override
  String get stepFirstParam =>
      'カスタムステップの最初の引数は PatrolIntegrationTester \$ にしてください。';
  @override
  String get stepParamsNamed =>
      'カスタムステップの 2 つ目以降の引数は、すべて名前付き引数（{ } の中）にしてください。';
  @override
  String stepParamType(String name, String type) =>
      '引数 "$name" の型 $type は YAML から渡せません。String / int / double / bool / Duration と、それらの List が使えます。';
  @override
  String get stepReturnType => 'カスタムステップの戻り値の型は Future<void> にしてください。';
  @override
  String stepNameFormat(String name) =>
      'ステップ名 "$name" は小文字の snake_case（例: add_to_cart）にしてください。';
  @override
  String stepNameClash(String name) =>
      'ステップ名 "$name" は組み込みのステップと同じです。別の名前にしてください。';
  @override
  String duplicateStepName(String name, String other) =>
      'ステップ名 "$name" は $other でも使われています。';
  @override
  String get annotationNeedsName =>
      '@ScenarioStep にはステップ名を文字列で渡してください。例: @ScenarioStep(\'add_to_cart\')';
  @override
  String launchMissing(String dirs) =>
      '@ScenarioLaunch を付けた起動関数が $dirs に見つかりません。';
  @override
  String get launchMissingHint =>
      'dart run scenario_patrol init で patrol_test/launch.dart のテンプレートを作れます。';
  @override
  String launchMultiple(String others) =>
      '@ScenarioLaunch を付けた関数が複数あります（$others）。1 つにしてください。';
  @override
  String get launchSignature =>
      '起動関数は Future<void> 関数名(PatrolIntegrationTester \$, LaunchContext ctx) の形にしてください。';

  @override
  String presetNameFormat(String name) =>
      'プリセット名 "$name" は小文字の snake_case（例: logged_in_user）にしてください。';
  @override
  String duplicatePresetName(String name, String other) =>
      'プリセット名 "$name" は $other でも使われています。';
  @override
  String get presetSignature =>
      'プリセットは Future<void> 関数名(PresetContext ctx) の形にしてください。';
  @override
  String unknownPreset(String name) =>
      'プリセット "$name" がありません。@ScenarioPreset(\'$name\') を付けた関数をエンジニアに作ってもらってください。';
  @override
  String presetWrapsAppWithMain(String name) =>
      'プリセット "$name" は wrapApp でアプリを包みますが、app.launch: main ではアプリを包めません。起動関数（app.launch: function）を使ってください。';
  @override
  String get givenValue =>
      'given にはプリセット名か、その一覧（[logged_in_user, cart_has_items]）を書いてください。';
  @override
  String get schemaGiven =>
      'アプリの起動前に適用するプリセット（エンジニアが Dart で書いたもの）。ファイルの given、シナリオの given の順に適用される';
  @override
  String get stepsPresets => 'プリセット（given:）';
  @override
  String get schemaExamples =>
      r'行ごとに別のテストとして実行する値の一覧。各行は「列: 値」の形で、name・steps・app.args で ${example.列} として使う';
  @override
  String appProjectKey(String key) =>
      'app.$key はプロジェクト全体の設定なので、scenario_patrol.yaml の app に書いてください。シナリオごとに起動を変えるには、app.args で起動関数に値を渡してください。';
  @override
  String get appArgName => 'app.args の名前は文字列（例: flavor）で書いてください。';
  @override
  String appArgValue(String name) =>
      'app.args.$name は文字列・数値・true / false のどれかで書いてください。';
  @override
  String appArgsNeedFunction(String mode) =>
      'app.args は起動関数に渡す値ですが、app.launch: $mode では起動関数を呼びません。scenario_patrol.yaml で app.launch: function にしてください。';
  @override
  String get schemaApp => 'アプリの起動のしかたをこのファイル・シナリオだけ変える';
  @override
  String get schemaAppArgs =>
      r'起動関数に LaunchContext.args として渡す値（文字列・数値・true / false。${env.名前} も使える）。シナリオの値がファイルの値より優先される';

  @override
  String get flowWhere => 'フローファイルの先頭';
  @override
  String flowNameFormat(String name) =>
      'フロー名 "$name" は小文字の snake_case（例: login）にしてください。';
  @override
  String duplicateFlow(String name, String other) =>
      'フロー名 "$name" は $other でも使われています。別の名前にしてください。';
  @override
  String get flowParamsValue =>
      'params にはパラメーター名の一覧（[email, password]）を書いてください。';
  @override
  String flowParamFormat(String name) =>
      'パラメーター名 "$name" は英字・数字・_ で、数字以外から始めてください（例: email）。';
  @override
  String duplicateFlowParam(String name) => 'パラメーター "$name" が 2 回書かれています。';
  @override
  String flowParamReserved(String name) =>
      '"$name" は include でフロー名を書くキーなので、パラメーター名には使えません。別の名前にしてください。';
  @override
  String flowUnreadable(String path, String reason) =>
      'フローファイル $path を読めません（$reason）。';
  @override
  String scenarioUnreadable(String path, String reason) =>
      'シナリオファイル $path を読めません（$reason）。';
  @override
  String catalogUnreadable(String path, String reason) =>
      '識別子カタログ $path を読めません（$reason）。';
  @override
  String get unreadableFileHint => 'ファイルを UTF-8 で保存し直し、読み取りの権限があるか確かめてください。';
  @override
  String circularInclude(String chain) =>
      'フローが自分自身を include しています（$chain）。このままでは終わらないので、どこかの include を外してください。';
  @override
  String unknownFlow(String name, String dir) =>
      'フロー "$name" がありません。$dir に flow: $name と書いたファイルを作るか、名前を確認してください。';
  @override
  String get includeValue =>
      'include にはフロー名か、{ flow: フロー名, パラメーター: 値 } を書いてください。';
  @override
  String unknownFlowArg(String arg, String flow) =>
      'フロー "$flow" には "$arg" というパラメーターがありません。';
  @override
  String flowTakesNoArgs(String flow) => 'フロー "$flow" はパラメーターを取りません。';
  @override
  String flowParamsHint(String flow, String params) =>
      'フロー "$flow" のパラメーター: $params';
  @override
  String missingFlowArgs(String flow, String params) =>
      'フロー "$flow" のパラメーター $params の値を書いてください。';
  @override
  String flowParamShadowsVar(String param, String flow, String path) =>
      '変数 "$param" はフロー "$flow"（$path）のパラメーターと同じ名前です。フローの中の \${$param} はパラメーターの値になり、この変数は使われません。';
  @override
  String flowParamShadowsVarHint(String param) =>
      'フローにこの変数の値を渡すなら include に $param: ... と書いてください。別の値なら、どちらかの名前を変えてください。';
  @override
  String undefinedInFlow(String name, String flow) =>
      '変数 "$name" は、フロー "$flow" のパラメーターにも、このフローを include するファイルの vars にもありません。params に追加するか、名前を確認してください。';
  @override
  String flowInScenarios(String scenarios, String flows) =>
      'これはフローファイルです。$scenarios の中のファイルはシナリオとして読まれるので、$flows に移してください。';
  @override
  String flowsDirIsScenarios(String dir) =>
      'paths.flows と paths.scenarios が同じ $dir です。フローは別のディレクトリ（例: e2e/flows）に置いてください。';
  @override
  String flowNotIncluded(String name) =>
      'フロー "$name" はどのシナリオからも include されていないので、ステップを確かめていません。';
  @override
  String get stepsFlows => 'フロー（include:）';
  @override
  String get schemaFlowName => 'フローの名前。include: { flow: 名前 } で呼び出す';
  @override
  String get schemaFlowDescription => 'フローの説明。補完と steps コマンドに表示される';
  @override
  String get schemaFlowParams =>
      'パラメーター名の一覧。フローの中で \${名前} と書くと、include で渡された値になる';
  @override
  String get schemaFlowSteps => 'フローが実行するステップ';

  @override
  String noScenarios(String dir) => '$dir にシナリオ（.yaml）がありません。';
  @override
  String leftoverTests(int count, String dir) =>
      'シナリオが無いため、$dir に残っている生成済みのテスト $count 件は削除しません。不要なら手で削除してください。';
  @override
  String checkOutdated(String path) => '$path が YAML から生成される内容と一致しません。';
  @override
  String checkMissing(String path) => '$path がまだ生成されていません。';
  @override
  String checkUnreadable(String path) =>
      '$path を読めないため、生成されるテストと一致するか確かめられません。';
  @override
  String get checkUnreadableHint => 'ファイルを読めるようにしてから、もう一度実行してください。';
  @override
  String leftoverCopy(String path) =>
      'generate が古いテストを一時的に移したコピーが残っています: $path';
  @override
  String leftoverCopyHint(String original) =>
      'どのコマンドもこのコピーは読みません。generate が成功したあとに消せなかった場合も残るので、ふつうは消してかまいません。名前を戻すのは、generate が途中で止まったと分かっていて、$original の中身が必要なときだけにしてください。そのときも、ほかに generate を実行していないことを確かめ、$original がすでにあれば上書きせずに中身を比べてください。';
  @override
  String outputUnreadable(String path) =>
      '$path を読めないため、古い生成テストかどうか確かめられず、そのままにしました。';
  @override
  String get outputUnreadableHint =>
      '中に古いテストがあると、消されずに実行され続けます。読めるようにしてから、もう一度実行してください。';
  @override
  String asideNotDeleted(String path) =>
      '一時的に移しておいた古いテスト $path を消せませんでした。手で消してください。';
  @override
  String checkStale(String path) => '$path に対応する YAML がありません。';
  @override
  String get checkHint =>
      'dart run scenario_patrol generate を実行して、生成されたファイルをコミットしてください。';
  @override
  String summary(int errors, int warnings) => 'エラー $errors 件、警告 $warnings 件';
  @override
  String generated(int tests, String idsPath) =>
      'テストファイルを $tests 個と $idsPath を生成しました。';
  @override
  String get watchStarted => '変更を監視しています（Ctrl+C で終了）。';
  @override
  String watchChanged(List<String> paths) =>
      '変更: ${_changedList(paths)}。生成し直します。';
  @override
  String get watchKept => 'エラーがあるため、前回生成したファイルをそのまま残しました。直して保存すると、もう一度生成します。';
  @override
  String watchRunFailed(String reason) => '生成できませんでした（$reason）。';
  @override
  String watchWatcherFailed(String dir, String reason) =>
      '$dir の監視が止まったため（$reason）、監視を張り直して生成し直します。';
  @override
  String get watchStopped => '監視を終了しました。';
  @override
  String builderNoScenarioSources(String dir) =>
      '$dir のシナリオが build_runner の sources に入っていないため、テストを生成していません。';
  @override
  String get builderNoScenarioSourcesHint =>
      'build.yaml の targets.\$default.sources に、シナリオ・フロー・識別子カタログ・scenario_patrol.yaml・カスタムステップのパスを足してください（README の「build_runner」を参照）。';
  @override
  String validated(int files, {int warnings = 0}) => warnings == 0
      ? '$files 個のシナリオファイルに問題はありません。'
      : '$files 個のシナリオファイルにエラーはありません（警告 $warnings 件）。';
  @override
  String get checkPassed => '生成済みファイルは YAML と一致しています。';
  @override
  String testRunning(String command) => '実行: $command';
  @override
  String testPatrolNotFound(String executable) =>
      '$executable コマンドが見つかりません。patrol_cli を入れて（dart pub global activate patrol_cli）、'
      'pub のコマンドの置き場（macOS・Linux では ~/.pub-cache/bin）を PATH に加えてから、もう一度実行してください。'
      '手順: https://patrol.leancode.co/documentation';
  @override
  String testPatrolNotStarted(String executable, String reason) =>
      '$executable コマンドを起動できませんでした: $reason';
  @override
  String testTargetComma(String test) =>
      '$test はパスにカンマ（,）が入っているため、patrol test に渡せません（patrol はカンマで区切って読みます）。'
      'シナリオファイルかフォルダーの名前からカンマを除いてください。';
  @override
  String testNothingToRun(String dir) =>
      '実行するシナリオがありません。$dir にシナリオファイル（.yaml）を置いてください。';
  @override
  String testPathNotFound(String path) =>
      '$path が見つかりません。シナリオファイルかフォルダーのパスを、今いるフォルダーからの相対パスで書いてください。';
  @override
  String testNotInScenarios(String path, String dir) =>
      '$path はシナリオのフォルダー（$dir）の外にあります。$dir の中のシナリオファイルかフォルダーを指定してください。';
  @override
  String testNotScenario(String path) =>
      '$path はシナリオファイルではありません。シナリオファイル（.yaml）かフォルダーを指定してください。'
      'patrol test に渡す引数は、- で始まる引数から後ろか、-- の後ろに書いてください。';
  @override
  String testNoScenariosIn(String path) => '$path の中にシナリオファイルがありません。';
  @override
  String initCreated(String path) => '作成: $path';
  @override
  String initSkipped(String path) => 'スキップ（既にあります）: $path';
  @override
  String initGitignore(String entry) => '.gitignore に追加: $entry';
  @override
  String get initNext =>
      '次に patrol_test/launch.dart でアプリの起動処理を書き、dart run scenario_patrol generate を実行してください。'
      'generate は VS Code での入力補完に使う JSON Schema も書き出します（拡張機能 YAML by Red Hat が必要です）。\n'
      'シナリオの書き方（英語）: https://github.com/masa-futa/scenario_patrol/blob/main/docs/writing-scenarios.md';
  @override
  String initVscodeExists(String path, String snippet) =>
      '$path は既にあるので変更していません。入力補完を使うには、次の設定を追加してください:\n$snippet';
  @override
  String pathReserved(String key, String value) =>
      '$key の "$value" には、scenario_patrol が入力補完用の JSON Schema を書き出します。別のパスにしてください。';
  @override
  String outputOutsideProject(String path) =>
      '$path は、シンボリックリンクをたどるとプロジェクトの外にあるため、書き込みも削除もしません。リンクを外すか、プロジェクト内の別のパスを設定してください。';
  @override
  String outputFailed(String path, String reason) =>
      '$path を変更できませんでした（$reason）。';
  @override
  String get outputRestored => 'この実行での変更は元に戻しました。';
  @override
  String outputNotRestored(String paths) =>
      '次のファイルは元に戻していません。戻せなかったか、途中でほかから変更されていたためです。git などで確認してください: $paths';
  @override
  String outputSameFile(String path, String other) =>
      '$path と $other は、シンボリックリンクをたどると同じファイルです。あとから書くほうが先の内容を消すので、別のパスにしてください。';
  @override
  String configUnreadable(String path, String reason) =>
      '設定ファイル $path を読めませんでした（$reason）。';
  @override
  String patrolUnreadable(String path, String reason) =>
      'patrol パッケージのファイル $path を読めませんでした（$reason）。flutter pub get をやり直してから、もう一度試してください。';
  @override
  String patrolUnreadableForSchema(String path, String reason) =>
      'patrol パッケージのファイル $path を読めなかったため（$reason）、platform: のメソッド一覧を入れずに書き出しました。flutter pub get をやり直してから、もう一度実行してください。';
  @override
  String initVscodeSkipped(String config) =>
      '$config を読めないため、.vscode/settings.json は作りませんでした。上のエラーを直してから、もう一度 init を実行してください。';

  // doctor
  @override
  String doctorTitle(String version) => 'scenario_patrol doctor（$version）';
  @override
  String get doctorError => 'エラー';
  @override
  String get doctorWarning => '警告';
  @override
  String get doctorInfo => '情報';
  @override
  String get doctorFile => 'ファイル';
  @override
  String get doctorFix => '直し方';
  @override
  String doctorSummary(int errors, int warnings) =>
      '確認した項目でエラー $errors 件、警告 $warnings 件。doctor が見るのは準備だけです。起動関数やシナリオが実際に動くかは、テストを動かして確かめてください。';
  @override
  String get doctorSectionConfig => '設定ファイル';
  @override
  String get doctorSectionPackages => 'パッケージ';
  @override
  String get doctorSectionPatrolCli => 'patrol_cli';
  @override
  String get doctorSectionPubspec => 'pubspec.yaml の patrol:';
  @override
  String get doctorSectionAndroid => 'Android';
  @override
  String get doctorSectionIos => 'iOS';
  @override
  String get doctorSectionLaunch => '起動関数とカスタムステップ';
  @override
  String get doctorSectionEditor => 'エディタ（VS Code）';
  @override
  String get doctorSectionGitignore => '.gitignore';
  @override
  String doctorConfigOk(String path) => '$path を読めました';
  @override
  String doctorFileUnreadable(String path, String reason) =>
      '$path を読めませんでした（$reason）。';
  @override
  String get doctorPubspecMissing =>
      'pubspec.yaml がありません。Flutter プロジェクトのルートで実行してください。';
  @override
  String get doctorPubspecMissingHint =>
      'プロジェクトのルート（pubspec.yaml がある場所）に移動してから実行してください。';
  @override
  String doctorPubspecInvalid(String detail) =>
      'pubspec.yaml を YAML として読めません（$detail）。';
  @override
  String get doctorPubspecSkipped => 'pubspec.yaml を読めないため、確かめませんでした。';
  @override
  String get doctorPackageConfigMissing =>
      '依存パッケージが解決されていません（.dart_tool/package_config.json がありません）。';
  @override
  String get doctorPubGetHint => 'flutter pub get を実行してください。';
  @override
  String doctorPackageMissing(String package) => '$package が依存に入っていません。';
  @override
  String doctorAddPackageHint(String package) =>
      'flutter pub add --dev $package を実行してください。';
  @override
  String doctorVersionsOk(String runtime, String generator) =>
      'scenario_patrol $runtime / scenario_patrol_generator $generator';
  @override
  String doctorVersionsDiffer(String runtime, String generator) =>
      'scenario_patrol（$runtime）と scenario_patrol_generator（$generator）の版が違います。2 つは同じ版で使う前提で作られています。';
  @override
  String get doctorVersionsDifferHint =>
      'pubspec.yaml の dependency_overrides で scenario_patrol_generator を指定していれば外し、flutter pub get をやり直してください。';
  @override
  String doctorRunningVersionDiffers(String running, String resolved) =>
      '動いている scenario_patrol_generator は $running ですが、プロジェクトで解決されているのは $resolved です。';
  @override
  String get doctorRunningVersionDiffersHint =>
      'グローバルに入れたものではなく、dart run scenario_patrol で実行してください。';
  @override
  String doctorPatrolOk(String version, String range) =>
      'patrol $version（対応: $range）';
  @override
  String doctorPatrolUnsupported(String version, String range) =>
      'patrol $version には対応していません（対応: $range）。';
  @override
  String doctorPatrolUnsupportedHint(String range) =>
      'pubspec.yaml の dev_dependencies で patrol: "$range" として、flutter pub get を実行してください。';
  @override
  String get doctorPatrolVersionUnknown => 'patrol の版を読めませんでした。';
  @override
  String get doctorPatrolCliMissing =>
      'patrol コマンド（patrol_cli）が見つかりません。テストは patrol test で動かします。';
  @override
  String get doctorPatrolCliMissingHint =>
      'flutter pub global activate patrol_cli を実行し、~/.pub-cache/bin（Windows では %LOCALAPPDATA%\\Pub\\Cache\\bin）を PATH に入れてください。';
  @override
  String doctorPatrolCliFailed(String detail) =>
      'patrol --version で patrol_cli の版を読めませんでした（$detail）。';
  @override
  String doctorPatrolCliOk(String version) => 'patrol_cli $version';
  @override
  String doctorPatrolCliTooOld(String version, String minimum) =>
      'patrol_cli $version は古すぎます。$minimum 以上が必要です（patrol 4.10 以降のテストの見つけ方に必要）。';
  @override
  String get doctorPatrolCliUpgradeHint =>
      'flutter pub global activate patrol_cli を実行して更新してください。';
  @override
  String doctorPatrolCliCheckTable(String patrol, String cli) =>
      'patrol $patrol と patrol_cli $cli の組み合わせは、Patrol の互換表で確かめてください。';
  @override
  String get doctorPatrolSectionMissing =>
      'pubspec.yaml に patrol: がありません。patrol test はここからアプリ名とパッケージ名を読みます。';
  @override
  String doctorPatrolSectionHint(
    String appName,
    String packageName,
    String bundleId,
  ) =>
      'pubspec.yaml に次を追加してください（https://patrol.leancode.co/documentation）:\npatrol:\n  app_name: $appName\n  android:\n    package_name: $packageName\n  ios:\n    bundle_id: $bundleId';
  @override
  String get doctorPatrolSectionNotMap =>
      'pubspec.yaml の patrol: は「キー: 値」の形で書いてください。';
  @override
  String get doctorAppNameMissing => 'patrol: に app_name がありません。';
  @override
  String get doctorAppNameHint =>
      'patrol: の下に app_name: <ホーム画面に出るアプリ名> を書いてください。Patrol はネイティブの操作でアプリを見つけるのに使います。';
  @override
  String doctorAppNameOk(String name) => 'app_name: $name';
  @override
  String get doctorPackageNameMissing =>
      'patrol: に android.package_name がありません。Android でテストを動かせません。';
  @override
  String doctorPackageNameHint(String applicationId, {required bool hasMap}) =>
      hasMap
      ? 'patrol: の android: に次を書き足してください:\n    package_name: $applicationId'
      : 'patrol: の下に次を書いてください:\n  android:\n    package_name: $applicationId';
  @override
  String doctorPackageNameDiffers(String pubspec, String gradle) =>
      'android.package_name（$pubspec）が Gradle の applicationId（$gradle）と違います。';
  @override
  String get doctorPackageNameDiffersHint =>
      'テストするアプリの ID に合わせてください。flavor で ID が変わるなら、その flavor の値にします。';
  @override
  String doctorPackageNameOk(String name) => 'android.package_name: $name';
  @override
  String get doctorBundleIdMissing =>
      'patrol: に ios.bundle_id がありません。iOS でテストを動かせません。';
  @override
  String doctorBundleIdHint(String bundleId, {required bool hasMap}) => hasMap
      ? 'patrol: の ios: に次を書き足してください:\n    bundle_id: $bundleId'
      : 'patrol: の下に次を書いてください:\n  ios:\n    bundle_id: $bundleId';
  @override
  String doctorBundleIdDiffers(String pubspec, String found) =>
      'ios.bundle_id（$pubspec）が Xcode プロジェクトの PRODUCT_BUNDLE_IDENTIFIER（$found）のどれとも違います。';
  @override
  String doctorBundleIdOk(String id) => 'ios.bundle_id: $id';
  @override
  String doctorPackageVersionUnknown(String package) => '$package の版を読めませんでした。';
  @override
  String doctorPackageConfigFromParent(String path) =>
      'このプロジェクトのパッケージは解決されていないようです。上のフォルダの $path を使いましたが、そこにこのプロジェクトは入っていません（pub workspace のメンバーではありません）。';
  @override
  String doctorExecutable(String name, String path) =>
      '$name: PATH で最初に見つかったのは $path';
  @override
  String doctorExecutableNotOnPath(String name) => '$name は PATH に見つかりませんでした。';
  @override
  String doctorGitNotUsed(String gitignore) =>
      'git を使えなかったため、$gitignore を読みました。';
  @override
  String doctorLockUnreadable(String path, String reason) =>
      '$path を読めませんでした（$reason）。パッケージの版は、それぞれの pubspec.yaml から読みました。';
  @override
  String doctorScenariosUnlisted(String dir, String reason) =>
      'シナリオのフォルダ $dir の中を一覧できませんでした（$reason）。生成されるテストのファイルが分からないため、test_file_suffix とは比べず、.gitignore は出力先のフォルダだけを確かめます。';
  @override
  String doctorUiTestRunnerIncludeFirst(String path) =>
      '$path で #include "PatrolGeneratedTests.inc" が PATROL_INTEGRATION_TEST_IOS_RUNNER_STATIC_BASE(RunnerUITests) より前にあります。読み込まれるテストのクラスはこのマクロが宣言するクラスを使うため、#include はマクロの後に書いてください。';
  @override
  String doctorTestSuffixOk(String suffix) =>
      'test_file_suffix: $suffix（生成されたテストの名前に合います）';
  @override
  String doctorTestSuffixMissed(String suffix, String files) =>
      'patrol: の test_file_suffix（$suffix）で終わらない生成テストがあります（$files）。patrol test はこれらのテストを見つけません。';
  @override
  String doctorTestSuffixUnchecked(String suffix) =>
      'test_file_suffix（$suffix）が生成されたテストの名前に合うかは、シナリオができてから確かめます。';
  @override
  String doctorTestSuffixMismatch(String suffix) =>
      'patrol: の test_file_suffix（$suffix）が、生成されたテストの名前（…_test.dart）に合いません。patrol test はこれらのテストを見つけません。';
  @override
  String get doctorTestSuffixHint =>
      'pubspec.yaml の patrol: から test_file_suffix を消すか、_test.dart にしてください。';
  @override
  String doctorManifestIntegrationTest(String output) =>
      'emit_test_manifest: true（ビルド時のテスト検出）ですが、生成されたテスト（$output）が integration_test/ の下にあります。ビルド時の検出は integration_test/ の下では動きません。';
  @override
  String get doctorManifestIntegrationTestHint =>
      'scenario_patrol.yaml の paths.output と pubspec.yaml の test_directory を patrol_test の下にしてください（https://patrol.leancode.co/documentation/ci/build-time-test-discovery）。';
  @override
  String get doctorTestDirInvalid => 'patrol: の test_directory は文字列で書いてください。';
  @override
  String doctorTestDirOk(String testDir, String output) =>
      '生成されたテスト（$output）は Patrol の test_directory（$testDir）の中にあります';
  @override
  String doctorTestDirMismatch(String testDir, String output) =>
      '生成されたテスト（$output）が Patrol の test_directory（$testDir）の外にあります。patrol test はこれらのテストを見つけません。';
  @override
  String doctorTestDirHint(String dir) =>
      'pubspec.yaml の patrol: に test_directory: $dir と書くか、scenario_patrol.yaml の paths.output を test_directory の中にしてください。';
  @override
  String doctorPlatformSkipped(String dir) => '$dir/ がないため、確かめませんでした。';
  @override
  String doctorPlatformNotListed(String platform, String config) =>
      '$config の doctor.platforms に $platform がないため、確かめませんでした。';
  @override
  String doctorPlatformListedNoDir(String platform, String config) =>
      '$config の doctor.platforms に $platform がありますが、$platform/ がありません。';
  @override
  String doctorPlatformListedNoDirHint(String platform) =>
      'doctor.platforms から $platform を外すか、$platform/ を作ってください（flutter create --platforms $platform .）。';
  @override
  String doctorPlatformNoScenarios(String platform) =>
      '$platform で動くシナリオがないため、確かめませんでした（どのシナリオの platforms にも $platform がありません）。';
  @override
  String doctorPlatformNoScenariosHint(String platform, String config) =>
      'それでも $platform を確かめるには、$config の doctor.platforms に書いてください:\ndoctor:\n  platforms: [android, ios]';
  @override
  String doctorPlatformOptOut(String platform) =>
      'このプロジェクトで Patrol のテストを $platform で動かさないなら、ここの確認は省けます。';
  @override
  String doctorPlatformOptOutHint(String other, String config) =>
      '$config に次を書いてください:\ndoctor:\n  platforms: [$other]';
  @override
  String get doctorGradleMissing =>
      'android/app/build.gradle.kts（または build.gradle）がありません。';
  @override
  String get doctorRunnerOk => 'testInstrumentationRunner は PatrolJUnitRunner';
  @override
  String get doctorRunnerMissing =>
      'testInstrumentationRunner が設定されていません。Android でテストを動かせません。';
  @override
  String doctorRunnerWrong(String runner) =>
      'testInstrumentationRunner が $runner です。Patrol のテストには pl.leancode.patrol.PatrolJUnitRunner が必要です。';
  @override
  String doctorFlavorRunnerOk(String flavor) =>
      'flavor $flavor の testInstrumentationRunner は PatrolJUnitRunner';
  @override
  String doctorFlavorRunnerWrong(String flavor, String runner) =>
      'patrol: で選んだ flavor $flavor の testInstrumentationRunner が $runner です。Patrol のテストには pl.leancode.patrol.PatrolJUnitRunner が必要です。';
  @override
  String doctorFlavorRunnerHint(String file, String flavor) =>
      '$file の productFlavors で、flavor $flavor の testInstrumentationRunner を pl.leancode.patrol.PatrolJUnitRunner にするか、消して defaultConfig の値を使ってください。';
  @override
  String doctorRunnerElsewhere(String runner) =>
      'defaultConfig の testInstrumentationRunner は $runner で、PatrolJUnitRunner は別の場所（flavor など）にだけあります。その flavor を選ばない実行では Android でテストを動かせません。';
  @override
  String doctorRunnerHint(String file) =>
      '$file の defaultConfig に次を書いてください（https://patrol.leancode.co/documentation）:\n${_groovy(file) ? 'testInstrumentationRunner "pl.leancode.patrol.PatrolJUnitRunner"' : 'testInstrumentationRunner = "pl.leancode.patrol.PatrolJUnitRunner"'}';
  @override
  String get doctorClearPackageDataOk => 'clearPackageData でテストごとにアプリのデータを消す';
  @override
  String get doctorClearPackageDataMissing =>
      'clearPackageData が設定されていません。前のテストのデータ（ログイン状態など）が残り、プリセット（given）の前提が崩れます。';
  @override
  String doctorClearPackageDataHint(String file) =>
      '$file の defaultConfig に次を書いてください:\n${_groovy(file) ? 'testInstrumentationRunnerArguments clearPackageData: "true"' : 'testInstrumentationRunnerArguments["clearPackageData"] = "true"'}';
  @override
  String get doctorOrchestratorOk => 'Android Test Orchestrator を使う';
  @override
  String get doctorOrchestratorMissing =>
      'Android Test Orchestrator が設定されていません。clearPackageData は Orchestrator がないと効きません。';
  @override
  String get doctorOrchestratorDependencyMissing =>
      'testOptions の execution は ANDROIDX_TEST_ORCHESTRATOR ですが、依存に androidx.test:orchestrator がありません。';
  @override
  String doctorOrchestratorHint(String file) =>
      '$file に次を書いてください:\n${_groovy(file) ? 'android { testOptions { execution "ANDROIDX_TEST_ORCHESTRATOR" } }\ndependencies { androidTestUtil "androidx.test:orchestrator:1.5.1" }' : 'android { testOptions { execution = "ANDROIDX_TEST_ORCHESTRATOR" } }\ndependencies { androidTestUtil("androidx.test:orchestrator:1.5.1") }'}';
  @override
  String doctorMainActivityTestOk(String path) => path;
  @override
  String get doctorMainActivityTestMissing =>
      'MainActivityTest.java がありません。Android で Dart のテストを動かす入口です。';
  @override
  String doctorMainActivityTestNotPatrol(String path) =>
      '$path が PatrolJUnitRunner に Dart のテストを渡していません（listDartTests と runDartTest）。';
  @override
  String get doctorMainActivityTestHint =>
      'Patrol のセットアップ手順の MainActivityTest.java を、android/app/src/androidTest/java/<パッケージのパス>/ に置いてください: https://patrol.leancode.co/documentation';
  @override
  String get doctorXcodeProjectMissing =>
      'ios/Runner.xcodeproj/project.pbxproj がありません。';
  @override
  String get doctorUiTestTargetOk => 'Xcode に RunnerUITests ターゲットがある';
  @override
  String get doctorUiTestTargetMissing =>
      'Xcode プロジェクトに RunnerUITests ターゲットがありません。iOS でテストを動かせません。';
  @override
  String get doctorUiTestTargetHint =>
      'Xcode で ios/Runner.xcworkspace を開き、File > New > Target > UI Testing Bundle で RunnerUITests（Objective-C、テスト対象は Runner）を作ってください: https://patrol.leancode.co/documentation';
  @override
  String doctorUiTestRunnerOk(String path) => '$path で Patrol のテストランナーを使う';
  @override
  String doctorUiTestRunnerMissing(String path) =>
      '$path が PATROL_INTEGRATION_TEST_IOS_RUNNER を使っていません（またはファイルがありません）。';
  @override
  String doctorUiTestRunnerStaticMissing(String path) =>
      'pubspec.yaml で emit_test_manifest: true（ビルド時のテスト検出）にしていますが、$path に PATROL_INTEGRATION_TEST_IOS_RUNNER_STATIC_BASE(RunnerUITests) と #include "PatrolGeneratedTests.inc" の両方がありません。patrol test はビルドの前に止まります。';
  @override
  String doctorUiTestRunnerStaticIncomplete(String path) =>
      '$path は PATROL_INTEGRATION_TEST_IOS_RUNNER_STATIC_BASE(RunnerUITests) を使っていますが、#include "PatrolGeneratedTests.inc" がありません。このままでは --emit-test-manifest を付けても生成されたテストが iOS のランナーに入りません。';
  @override
  String get doctorUiTestRunnerStaticHint =>
      'RunnerUITests.m の中身を次にしてください（https://patrol.leancode.co/documentation/ci/build-time-test-discovery）:\n@import XCTest;\n@import patrol;\n@import ObjectiveC.runtime;\n\nPATROL_INTEGRATION_TEST_IOS_RUNNER_STATIC_BASE(RunnerUITests)\n#include "PatrolGeneratedTests.inc"';
  @override
  String doctorUiTestRunnerStaticWithoutManifest(String path) =>
      '$path はビルド時のテスト検出用のランナー（STATIC_BASE）ですが、pubspec.yaml の patrol: に emit_test_manifest: true がありません。毎回 --emit-test-manifest を付けて実行しない限り、iOS のビルドは失敗します。';
  @override
  String get doctorUiTestRunnerStaticWithoutManifestHint =>
      'pubspec.yaml の patrol: に emit_test_manifest: true を書いてください。いつも --emit-test-manifest を付けて実行しているなら、この指摘は気にしなくてかまいません。';
  @override
  String get doctorUiTestRunnerHint =>
      'RunnerUITests.m の中身を次にしてください:\n@import XCTest;\n@import patrol;\n@import ObjectiveC.runtime;\n\nPATROL_INTEGRATION_TEST_IOS_RUNNER(RunnerUITests)';
  @override
  String get doctorPodfileOk => 'Podfile に RunnerUITests ターゲットがある';
  @override
  String get doctorPodfileMissing =>
      'Podfile に RunnerUITests ターゲットがありません。CocoaPods を使うなら、RunnerUITests から patrol を読み込めません。';
  @override
  String get doctorPodfileHint =>
      'ios/Podfile の target \'Runner\' do の中に次を書き、pod install を実行してください:\n  target \'RunnerUITests\' do\n    inherit! :complete\n  end';
  @override
  String doctorLaunchOk(String function, String location) =>
      '起動関数 $function（$location）';
  @override
  String doctorLaunchNotUsed(String mode) =>
      'app.launch が $mode なので、起動関数は使いません。';
  @override
  String doctorLaunchNoWrap(String function, String presets) =>
      'プリセット（$presets）がありますが、起動関数 $function が ctx.wrap(...) を呼んでいません。プリセットが登録した差し替えがアプリに届きません。';
  @override
  String get doctorLaunchNoWrapHint =>
      'アプリのウィジェットを ctx.wrap で包んでください。例: await \$.pumpWidgetAndSettle(ctx.wrap(const MyApp()));\n別の関数の中で呼んでいるなら、この警告は気にしなくてかまいません（実行時に確かめます）。';
  @override
  String doctorVscodeOk(String path) => '$path に JSON Schema の設定がある';
  @override
  String get doctorVscodeMissing =>
      'VS Code の設定（.vscode/settings.json）がありません。VS Code でシナリオを書くときの入力補完が効きません。VS Code を使わないなら気にしなくてかまいません。';
  @override
  String doctorVscodeNotMapped(String dirs) =>
      '.vscode/settings.json の yaml.schemas が、$dirs の YAML を .scenario_patrol/schema.json に割り当てていません。そこでは入力補完が効きません。';
  @override
  String get doctorVscodeInvalid => '.vscode/settings.json を JSON として読めません。';
  @override
  String get doctorVscodeNoSchema =>
      '.vscode/settings.json にシナリオ用の JSON Schema の設定がありません。入力補完が効きません。';
  @override
  String doctorVscodeHint(String snippet) =>
      '.vscode/settings.json に次を追加し、拡張機能 YAML（redhat.vscode-yaml）を入れてください:\n$snippet';
  @override
  String doctorSchemaMissing(String path) => '$path がまだありません。';
  @override
  String get doctorSchemaMissingHint =>
      'dart run scenario_patrol generate（または schema）を実行してください。';
  @override
  String doctorIgnoredOk(String path) => '$path は .gitignore で無視される';
  @override
  String doctorNotIgnoredOk(String path) => '$path はコミットされる';
  @override
  String doctorNotIgnored(String path) =>
      '$path が .gitignore に入っていません。生成されたファイルがコミットされます。';
  @override
  String doctorNotIgnoredHint(String entry) =>
      '.gitignore に $entry を追加してください（コミットするなら scenario_patrol.yaml の commit: を true にします）。';
  @override
  String doctorIgnoredButCommitted(String path) =>
      'scenario_patrol.yaml の commit: ではコミットする設定ですが、$path は .gitignore で無視されています。generate --check が CI で失敗します。';
  @override
  String get doctorIgnoredButCommittedHint =>
      '.gitignore から外すか、commit: の値を false にしてください。';
  @override
  String doctorSchemaNotIgnored(String path) =>
      '$path が .gitignore に入っていません。JSON Schema は手元の patrol の版やカスタムステップから作られるので、ふつうはコミットしません。';
  @override
  String doctorSchemaNotIgnoredHint(String entry) =>
      '.gitignore に $entry を追加してください。';
  @override
  String deviceSettingNotRestored(String method, String setting) =>
      '$method は端末の設定を変え、その変更は同じ端末で後に動くテストにも残ります（失敗したときも）。teardown で enable$setting か disable$setting を呼び、ほかのテストが前提にする状態に戻してください。';
  @override
  String dartFileUnreadable(String path, String reason) =>
      '$path を読めませんでした（$reason）。このファイルのカスタムステップや起動関数は使えません。';

  static bool _groovy(String file) => file.endsWith('.gradle');
}

/// The changed files `generate --watch` names: the first three.
String _changedList(List<String> paths) => paths.length <= 3
    ? paths.join('、')
    : '${paths.take(3).join('、')} ほか ${paths.length - 3} 件';
