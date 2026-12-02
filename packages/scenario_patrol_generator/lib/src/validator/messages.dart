/// Every user-facing message, so a language can be added in one place.
///
/// v0.1 ships Japanese only; English arrives in v0.2 (see docs/design.md).
abstract class Messages {
  static Messages forLocale(String locale) => const JaMessages();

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
  String missingKey(String key, String where);
  String unknownKey(String key, String where);
  String notYetSupported(String what, String stage);
  String duplicateScenario(String name);
  String invalidPlatform(String value);
  String invalidChoice(String value, List<String> options);
  String get skipValue;

  // Steps
  String get stepShape;
  String get stepShapeHint;
  String unknownStep(String name);
  String plannedStep(String name, String stage);
  String stepNeedsValue(String step, String example);
  String stepTakesNoValue(String step);
  String exampleHint(String example);
  String get fileWhere;
  String get scenarioWhere;
  String missingTarget(String step);
  String permissionNotOnPlatform(String platforms);
  String screenshotNotOnPlatform(String platforms);

  // Native steps
  String nativeShortLooksLikeId(String raw);
  String get nativeSelectorMixed;
  String get nativeSelectorNeedsOne;
  String nativeSelectorMissingPlatform(String platform);
  String unknownSelectorField(String field, String platform);
  String get patrolNotFound;
  String unknownPlatformMethod(String name, String? version);
  String unknownPlatformArgument(String method, String arg);
  String missingPlatformArgument(String method, String arg);
  String nativeNotOnPlatform(String step, String platforms);
  String platformOnlyStep(String step, String platform);
  String platformMethodPerPlatform(String name);

  // Selectors and values
  String unknownIdentifier(String id, String catalog);
  String textLooksLikeIdentifier(String id);
  String get selectorNeedsOne;
  String selectorConflict(List<String> keys);
  String get selectorTypeNotYet;
  String undefinedVariable(String name);
  String get unclosedVariable;
  String invalidVariable(String expression);
  String invalidDuration(String value);
  String get varValue;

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
  String scenariosDirMissing(String dir);

  // Config
  String configMissing(String path);
  String get configMissingHint;
  String widgetLaunchNeeds(String key);
  String get messagesLocaleNotYet;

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

  // Commands
  String noScenarios(String dir);
  String leftoverTests(int count, String dir);
  String checkOutdated(String path);
  String checkMissing(String path);
  String checkStale(String path);
  String get checkHint;
  String summary(int errors, int warnings);
  String generated(int tests, String idsPath);
  String validated(int files);
  String get checkPassed;
  String initCreated(String path);
  String initSkipped(String path);
  String initGitignore(String entry);
  String get initNext;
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
  String missingKey(String key, String where) => '$where に必須のキー "$key" がありません。';
  @override
  String unknownKey(String key, String where) => '$where に "$key" というキーはありません。';
  @override
  String notYetSupported(String what, String stage) =>
      '$what は $stage で対応予定で、このバージョンではまだ使えません。';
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
  String nativeShortLooksLikeId(String raw) =>
      'OS の画面の要素は、短い書き方だと表示テキストとして探します。"$raw" が表示テキストなら { text: $raw }、Android の resource ID や iOS の identifier なら { id: $raw } と書いてください。';
  @override
  String get nativeSelectorMixed =>
      'text / textContains / id / index と android / ios は一緒に書けません。両方の OS で同じなら前者、OS ごとに違うなら android / ios に分けて書いてください。';
  @override
  String get nativeSelectorNeedsOne =>
      '要素の指定には text / textContains / id のどれか、または android / ios を書いてください。';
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
  String platformOnlyStep(String step, String platform) =>
      '"$step" は $platform でだけ使えます。シナリオ（またはファイル）の platforms を [$platform] にしてください。';
  @override
  String platformMethodPerPlatform(String name) =>
      '"$name" は android と ios で引数が違うため、どちらか一方のシナリオでだけ使えます。platforms を [android] か [ios] にしてください。';
  @override
  String unknownIdentifier(String id, String catalog) =>
      '識別子 "$id" は $catalog にありません。';
  @override
  String textLooksLikeIdentifier(String id) =>
      '小文字・数字・_ だけの文字列は識別子として扱われます。表示テキスト "$id" を指定する場合は { text: $id } と書いてください。';
  @override
  String get selectorNeedsOne =>
      '要素の指定には id / text / textContains のどれか 1 つを書いてください。';
  @override
  String selectorConflict(List<String> keys) =>
      '${keys.join(' と ')} は同時に書けません。どれか 1 つにしてください。';
  @override
  String get selectorTypeNotYet =>
      'type（ウィジェットの型）による指定は今後のバージョンで対応予定です。id か text を使ってください。';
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
  String widgetLaunchNeeds(String key) =>
      'app.launch が widget / main のときは app.$key が必要です。';
  @override
  String get messagesLocaleNotYet => '英語のメッセージは v0.2 で対応予定です。今は日本語で表示します。';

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
  String noScenarios(String dir) => '$dir にシナリオ（.yaml）がありません。';
  @override
  String leftoverTests(int count, String dir) =>
      'シナリオが無いため、$dir に残っている生成済みのテスト $count 件は削除しません。不要なら手で削除してください。';
  @override
  String checkOutdated(String path) => '$path が YAML から生成される内容と一致しません。';
  @override
  String checkMissing(String path) => '$path がまだ生成されていません。';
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
  String validated(int files) => '$files 個のシナリオファイルに問題はありません。';
  @override
  String get checkPassed => '生成済みファイルは YAML と一致しています。';
  @override
  String initCreated(String path) => '作成: $path';
  @override
  String initSkipped(String path) => 'スキップ（既にあります）: $path';
  @override
  String initGitignore(String entry) => '.gitignore に追加: $entry';
  @override
  String get initNext =>
      '次に patrol_test/launch.dart でアプリの起動処理を書き、dart run scenario_patrol generate を実行してください。';
}
