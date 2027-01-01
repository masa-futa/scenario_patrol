import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../config/config.dart';
import '../generated_files.dart';
import '../schema/schema.dart';
import '../validator/diagnostic.dart';
import '../validator/messages.dart';
import 'output.dart';

/// `init`: creates the config file, directories, a sample scenario, the
/// identifier catalog and the launch function template. Never overwrites.
class InitCommand extends Command<int> {
  InitCommand(this.root, this.out, this.err) {
    argParser.addOption(
      'locale',
      allowed: Messages.locales,
      defaultsTo: 'en',
      help:
          'Language of the templates and of validation messages '
          '(written as messages.locale).',
    );
  }

  final String root;
  final IOSink out;
  final IOSink err;

  @override
  String get name => 'init';
  @override
  String get description =>
      'Create the config file, directories, a sample scenario and the launch function template.';

  @override
  Future<int> run() async {
    final locale = argResults!.option('locale')!;
    final en = locale == 'en';
    final msg = Messages.forLocale(locale);
    final defaults = ScenarioPatrolConfig(root: root);
    final appPackage = _packageName() ?? 'my_app';

    final files = <String, String>{
      configFileName: en ? _configEn : _config,
      '${defaults.scenarios}/sample.yaml': en
          ? _sampleScenarioEn
          : _sampleScenario,
      defaults.ids: en ? _testIdsEn : _testIds,
      '${p.posix.dirname(defaults.output)}/launch.dart': en
          ? _launchEn(appPackage)
          : _launch(appPackage),
      '${defaults.steps}/.gitkeep': '',
    };
    // Every change is planned first, so that nothing is written when one
    // of them would land outside the project.
    final plan = OutputPlan(root);
    final notes = <String>[];
    for (final MapEntry(:key, :value) in files.entries) {
      if (File(plan.abs(key)).existsSync()) {
        notes.add(msg.initSkipped(key));
      } else {
        plan.writes[key] = value;
        notes.add(msg.initCreated(key));
      }
    }

    // The VS Code settings name the scenario directory, so they need a
    // config that reads; a broken one would point them at the default.
    final config = plan.writes.containsKey(configFileName)
        ? defaults
        : _existingConfig(msg);
    _vscode(plan, notes, config, msg);

    _ignore(plan, notes, '/${defaults.output}/', 'generated tests', msg);
    _ignore(
      plan,
      notes,
      '/${p.posix.dirname(schemaPath)}/',
      'JSON Schema',
      msg,
    );

    final outside = plan.outside;
    if (outside.isNotEmpty) {
      for (final path in outside) {
        err.writeln(
          formatDiagnostic(
            Diagnostic(
              Severity.error,
              msg.outputOutsideProject(path),
              path: path,
            ),
            didYouMean: msg.didYouMean,
          ),
        );
      }
      err.writeln(msg.summary(outside.length, 0));
      return 1;
    }
    try {
      plan.apply();
    } on OutputFailure catch (e) {
      err.writeln(
        formatDiagnostic(
          Diagnostic(
            Severity.error,
            msg.outputFailed(e.path, e.reason),
            path: e.path,
            hint: e.notRestored.isEmpty
                ? msg.outputRestored
                : msg.outputNotRestored(e.notRestored.join(', ')),
          ),
          didYouMean: msg.didYouMean,
        ),
      );
      return 1;
    }
    notes.forEach(out.writeln);
    out.writeln();
    out.writeln(msg.initNext);
    return 0;
  }

  /// The existing `scenario_patrol.yaml`, or null after printing why it
  /// cannot be used.
  ScenarioPatrolConfig? _existingConfig(Messages msg) {
    final diags = Diagnostics();
    final config = ScenarioPatrolConfig.load(root, diags);
    if (config.usable && !diags.hasErrors) return config;
    final configMsg = config.messages;
    for (final d in diags.sorted) {
      err.writeln(formatDiagnostic(d, didYouMean: configMsg.didYouMean));
    }
    return null;
  }

  void _vscode(
    OutputPlan plan,
    List<String> notes,
    ScenarioPatrolConfig? config,
    Messages msg,
  ) {
    const encoder = JsonEncoder.withIndent('  ');
    final files = {
      if (config != null) '.vscode/settings.json': vscodeSettings(config),
      '.vscode/extensions.json': {
        'recommendations': ['redhat.vscode-yaml'],
      },
    };
    if (config == null) notes.add(msg.initVscodeSkipped(configFileName));
    for (final MapEntry(:key, :value) in files.entries) {
      final text = '${encoder.convert(value)}\n';
      if (File(plan.abs(key)).existsSync()) {
        notes.add(msg.initVscodeExists(key, text.trimRight()));
        continue;
      }
      plan.writes[key] = text;
      notes.add(msg.initCreated(key));
    }
  }

  void _ignore(
    OutputPlan plan,
    List<String> notes,
    String entry,
    String what,
    Messages msg,
  ) {
    final gitignore = File(plan.abs('.gitignore'));
    final current =
        plan.writes['.gitignore'] ??
        (gitignore.existsSync() ? gitignore.readAsStringSync() : '');
    if (current.split('\n').map((l) => l.trim()).contains(entry)) return;
    final prefix = current.isEmpty || current.endsWith('\n') ? '' : '\n';
    plan.writes['.gitignore'] =
        '$current$prefix# scenario_patrol: $what\n$entry\n';
    notes.add(msg.initGitignore(entry));
  }

  String? _packageName() {
    final pubspec = File(p.join(root, 'pubspec.yaml'));
    if (!pubspec.existsSync()) return null;
    try {
      final yaml = loadYaml(pubspec.readAsStringSync());
      return yaml is YamlMap ? yaml['name'] as String? : null;
    } on Object {
      return null;
    }
  }
}

const _config = '''
# scenario_patrol の設定
paths:
  scenarios: e2e/scenarios          # シナリオ（YAML）の置き場所
  flows: e2e/flows                  # include で使う共通のステップ（フロー）の置き場所
  ids: e2e/test_ids.yaml            # 識別子カタログ
  steps: patrol_test/steps          # カスタムステップ（Dart）の置き場所
  output: patrol_test/generated     # 生成されるテストコード
  ids_dart: lib/test_ids.g.dart     # 識別子の定数（アプリから使う）

commit:
  tests: false                      # テストコードはコミットしない（実行直前に生成）
  ids: true                         # 識別子の定数はコミットする（アプリのビルドに必要）

app:
  launch: function                  # patrol_test/launch.dart の起動関数を呼ぶ
  # locale: ja                      # テスト中のアプリの言語（ja、en-US など。ctx.locale に Locale で渡る）

# Patrol の待ち時間（PatrolTesterConfig と同じ名前）。省略すると Patrol の既定値
# config:
#   visibleTimeout: 10s
#   settlePolicy: trySettle

messages:
  locale: ja                        # エラーメッセージの言語
''';

const _sampleScenario = r'''
# 書き方（英語）: https://github.com/masa-futa/scenario_patrol/blob/main/docs/writing-scenarios.md
feature: サンプル

scenarios:
  - name: アプリが起動する
    steps:
      - launch
      # 例:
      # - tap: login_submit           # 識別子（test_ids.yaml にあるもの）をタップ
      # - tap: ログイン                # 表示テキストをタップ
      # - enterText:
      #     target: login_email
      #     text: "${env.EMAIL}"      # --dart-define=EMAIL=... で渡す
      # - see: ようこそ               # 表示されるまで待って確認
''';

const _testIds = '''
# 識別子カタログ。アプリの Key と、シナリオでの要素の指定に使う
# カテゴリ:
#   識別子: 説明
#
# auth:
#   login_email: ログイン画面のメールアドレス欄
#   login_submit: ログインボタン
''';

String _launch(String appPackage) =>
    '''
import 'package:patrol/patrol.dart';
import 'package:scenario_patrol/scenario_patrol.dart';

// import 'package:$appPackage/main.dart';

/// 各シナリオの最初の `launch` で呼ばれる起動関数。
///
/// main() と同じ初期化（Firebase、DI など）を呼んでから、アプリを表示する。
/// main() を「初期化」と「runApp」に分けておくと、ここから初期化だけ呼べる。
/// シナリオの app.args で渡した値は ctx.args で読める（例: ctx.args['flavor']）。
/// app.locale の言語は ctx.locale（Locale）で届く。MaterialApp.locale などに渡す。
@ScenarioLaunch()
Future<void> launchApp(PatrolIntegrationTester \$, LaunchContext ctx) async {
  // await bootstrap();                                    // main() と共通の初期化
  // await \$.pumpWidgetAndSettle(ctx.wrap(const MyApp())); // アプリを表示
  throw UnimplementedError(
    'patrol_test/launch.dart にアプリの起動処理を書いてください',
  );
}
''';

const _configEn = '''
# scenario_patrol configuration
paths:
  scenarios: e2e/scenarios          # scenarios (YAML)
  flows: e2e/flows                  # shared steps for include (flows)
  ids: e2e/test_ids.yaml            # identifier catalog
  steps: patrol_test/steps          # custom steps (Dart)
  output: patrol_test/generated     # generated test code
  ids_dart: lib/test_ids.g.dart     # identifier constants (used by the app)

commit:
  tests: false                      # test code is not committed (generated right before running)
  ids: true                         # identifier constants are committed (the app build needs them)

app:
  launch: function                  # calls the launch function in patrol_test/launch.dart
  # locale: en                      # app language during tests (en-US, ja, ...; passed as ctx.locale, a Locale)

# Patrol timeouts (the same names as PatrolTesterConfig). Patrol's defaults when omitted
# config:
#   visibleTimeout: 10s
#   settlePolicy: trySettle

messages:
  locale: en                        # language of validation messages (ja / en)
''';

const _sampleScenarioEn = r'''
# How to write scenarios: https://github.com/masa-futa/scenario_patrol/blob/main/docs/writing-scenarios.md
feature: Sample

scenarios:
  - name: the app starts
    steps:
      - launch
      # Examples:
      # - tap: login_submit           # tap an identifier from test_ids.yaml
      # - tap: Log in                 # tap visible text
      # - enterText:
      #     target: login_email
      #     text: "${env.EMAIL}"      # passed with --dart-define=EMAIL=...
      # - see: Welcome                # wait until visible, then check
''';

const _testIdsEn = '''
# Identifier catalog: the app's keys, and the names scenarios use for elements
# category:
#   identifier: description
#
# auth:
#   login_email: Email field on the login screen
#   login_submit: Log in button
''';

String _launchEn(String appPackage) =>
    '''
import 'package:patrol/patrol.dart';
import 'package:scenario_patrol/scenario_patrol.dart';

// import 'package:$appPackage/main.dart';

/// The launch function, called by the first `launch` of each scenario.
///
/// Run the same initialization as main() (Firebase, DI, ...), then show the
/// app. Splitting main() into initialization and runApp lets this function
/// call the initialization alone. Values a scenario passes with app.args are
/// in ctx.args (for example ctx.args['flavor']).
/// The language of app.locale arrives as ctx.locale (a Locale); pass it to
/// the app, for example to MaterialApp.locale.
@ScenarioLaunch()
Future<void> launchApp(PatrolIntegrationTester \$, LaunchContext ctx) async {
  // await bootstrap();                                    // initialization shared with main()
  // await \$.pumpWidgetAndSettle(ctx.wrap(const MyApp())); // show the app
  throw UnimplementedError(
    'Write the app launch in patrol_test/launch.dart',
  );
}
''';
