import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../config/config.dart';
import '../validator/messages.dart';

/// `init`: creates the config file, directories, a sample scenario, the
/// identifier catalog and the launch function template. Never overwrites.
class InitCommand extends Command<int> {
  InitCommand(this.root, this.out);

  final String root;
  final IOSink out;

  @override
  String get name => 'init';
  @override
  String get description =>
      'Create the config file, directories, a sample scenario and the launch function template.';

  @override
  Future<int> run() async {
    const msg = JaMessages();
    final defaults = ScenarioPatrolConfig(root: root);
    final appPackage = _packageName() ?? 'my_app';

    final files = <String, String>{
      configFileName: _config,
      '${defaults.scenarios}/sample.yaml': _sampleScenario,
      defaults.ids: _testIds,
      '${p.posix.dirname(defaults.output)}/launch.dart': _launch(appPackage),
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

    // Test code is not committed by default (ADR 0005).
    final gitignore = File(p.join(root, '.gitignore'));
    final entry = '/${defaults.output}/';
    final current = gitignore.existsSync() ? gitignore.readAsStringSync() : '';
    if (!current.split('\n').map((l) => l.trim()).contains(entry)) {
      final prefix = current.isEmpty || current.endsWith('\n') ? '' : '\n';
      gitignore.writeAsStringSync(
        '$current$prefix# scenario_patrol: generated tests\n$entry\n',
      );
      out.writeln(msg.initGitignore(entry));
    }
    out.writeln();
    out.writeln(msg.initNext);
    return 0;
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
