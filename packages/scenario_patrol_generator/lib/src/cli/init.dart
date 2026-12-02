import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../config/config.dart';
import '../schema/schema.dart';
import '../validator/diagnostic.dart';
import '../validator/messages.dart';

/// `init`: creates the config file, directories, a sample scenario, the
/// identifier catalog and the launch function template. Never overwrites.
class InitCommand extends Command<int> {
  InitCommand(this.root, this.out) {
    argParser.addOption(
      'locale',
      allowed: Messages.locales,
      defaultsTo: 'ja',
      help:
          'Language of the templates and of validation messages '
          '(written as messages.locale).',
    );
  }

  final String root;
  final IOSink out;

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
    for (final MapEntry(:key, :value) in files.entries) {
      final file = File(p.join(root, key));
      if (file.existsSync()) {
        out.writeln(msg.initSkipped(key));
        continue;
      }
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(value);
      out.writeln(msg.initCreated(key));
    }

    // An existing config may keep scenarios elsewhere; associate those.
    final existing = File(p.join(root, configFileName)).existsSync()
        ? ScenarioPatrolConfig.load(root, Diagnostics())
        : null;
    _vscode(existing != null && existing.usable ? existing : defaults, msg);

    // Test code is not committed by default (ADR 0005), and the schema is
    // derived from the project's own files.
    _ignore('/${defaults.output}/', 'generated tests', msg);
    _ignore('/${p.posix.dirname(schemaPath)}/', 'JSON Schema', msg);
    out.writeln();
    out.writeln(msg.initNext);
    return 0;
  }

  /// Associates the schema with the scenario files and recommends the YAML
  /// extension. Existing files are left alone: they are the user's, and
  /// settings.json may hold comments that a JSON rewrite would drop.
  void _vscode(ScenarioPatrolConfig config, Messages msg) {
    const encoder = JsonEncoder.withIndent('  ');
    final files = {
      '.vscode/settings.json': vscodeSettings(config),
      '.vscode/extensions.json': {
        'recommendations': ['redhat.vscode-yaml'],
      },
    };
    for (final MapEntry(:key, :value) in files.entries) {
      final text = '${encoder.convert(value)}\n';
      final file = File(p.join(root, key));
      if (file.existsSync()) {
        out.writeln(msg.initVscodeExists(key, text.trimRight()));
        continue;
      }
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(text);
      out.writeln(msg.initCreated(key));
    }
  }

  void _ignore(String entry, String what, Messages msg) {
    final gitignore = File(p.join(root, '.gitignore'));
    final current = gitignore.existsSync() ? gitignore.readAsStringSync() : '';
    if (current.split('\n').map((l) => l.trim()).contains(entry)) return;
    final prefix = current.isEmpty || current.endsWith('\n') ? '' : '\n';
    gitignore.writeAsStringSync(
      '$current$prefix# scenario_patrol: $what\n$entry\n',
    );
    out.writeln(msg.initGitignore(entry));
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
  ids: e2e/test_ids.yaml            # 識別子カタログ
  steps: patrol_test/steps          # カスタムステップ（Dart）の置き場所
  output: patrol_test/generated     # 生成されるテストコード
  ids_dart: lib/test_ids.g.dart     # 識別子の定数（アプリから使う）

commit:
  tests: false                      # テストコードはコミットしない（実行直前に生成）
  ids: true                         # 識別子の定数はコミットする（アプリのビルドに必要）

app:
  launch: function                  # patrol_test/launch.dart の起動関数を呼ぶ
  # locale: ja                      # テスト中のアプリの言語（ctx.locale で渡る）

# Patrol の待ち時間（PatrolTesterConfig と同じ名前）。省略すると Patrol の既定値
# config:
#   visibleTimeout: 10s
#   settlePolicy: trySettle

messages:
  locale: ja                        # エラーメッセージの言語
''';

const _sampleScenario = r'''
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
import 'package:scenario_patrol/annotations.dart';
import 'package:scenario_patrol/runtime.dart';

// import 'package:$appPackage/main.dart';

/// 各シナリオの最初の `launch` で呼ばれる起動関数。
///
/// main() と同じ初期化（Firebase、DI など）を呼んでから、アプリを表示する。
/// main() を「初期化」と「runApp」に分けておくと、ここから初期化だけ呼べる。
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
  ids: e2e/test_ids.yaml            # identifier catalog
  steps: patrol_test/steps          # custom steps (Dart)
  output: patrol_test/generated     # generated test code
  ids_dart: lib/test_ids.g.dart     # identifier constants (used by the app)

commit:
  tests: false                      # test code is not committed (generated right before running)
  ids: true                         # identifier constants are committed (the app build needs them)

app:
  launch: function                  # calls the launch function in patrol_test/launch.dart
  # locale: en                      # app language during tests (passed as ctx.locale)

# Patrol timeouts (the same names as PatrolTesterConfig). Patrol's defaults when omitted
# config:
#   visibleTimeout: 10s
#   settlePolicy: trySettle

messages:
  locale: en                        # language of validation messages (ja / en)
''';

const _sampleScenarioEn = r'''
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
import 'package:scenario_patrol/annotations.dart';
import 'package:scenario_patrol/runtime.dart';

// import 'package:$appPackage/main.dart';

/// The launch function, called by the first `launch` of each scenario.
///
/// Run the same initialization as main() (Firebase, DI, ...), then show the
/// app. Splitting main() into initialization and runApp lets this function
/// call the initialization alone.
@ScenarioLaunch()
Future<void> launchApp(PatrolIntegrationTester \$, LaunchContext ctx) async {
  // await bootstrap();                                    // initialization shared with main()
  // await \$.pumpWidgetAndSettle(ctx.wrap(const MyApp())); // show the app
  throw UnimplementedError(
    'Write the app launch in patrol_test/launch.dart',
  );
}
''';
