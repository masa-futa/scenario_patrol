# はじめに

> このページは [Getting started](../getting-started.md) の日本語訳です。内容が食い違うときは英語のページが正しい内容です。

シナリオがまだ1つもない Flutter アプリで、最初の Patrol のテストを生成し、端末で動かすまでを説明します。準備はふつうエンジニアが一度だけ行います。準備が済めば、シナリオを書く人が読むのは[シナリオの書き方](./writing-scenarios.md)だけで足ります。

- [必要なもの](#必要なもの)
- [パッケージを追加する](#パッケージを追加する)
- [最初のファイルを作る](#最初のファイルを作る)
- [起動関数を書く](#起動関数を書く)
- [シナリオを書く](#シナリオを書く)
- [確かめる・生成する・動かす](#確かめる生成する動かす)
- [エディタを準備する](#エディタを準備する)
- [準備ができているか確かめる](#準備ができているか確かめる)
- [CI で動かす](#ci-で動かす)
- [次に読むページ](#次に読むページ)

## 必要なもの

scenario_patrol は [Patrol](https://patrol.leancode.co/) のテストを生成します。そのため、先にアプリで Patrol が動くようにしておく必要があります。

- Flutter 3.32 / Dart 3.8 以降
- `patrol_cli` 4.8.0 以降。`dart pub global activate patrol_cli` で入れます
- Android と iOS の、Patrol のネイティブ側の設定。[Patrol のセットアップガイド](https://patrol.leancode.co/documentation)（英語）のとおりに行います

scenario_patrol が対応する patrol は `>=4.10.0 <6.0.0` です。端末で確かめた版は [Patrol compatibility](../../README.md#patrol-compatibility)（英語）の表にあります。

## パッケージを追加する

`dev_dependencies` に `patrol` と `scenario_patrol` を追加します。

```yaml
# pubspec.yaml
dev_dependencies:
  patrol: ">=4.10.0 <6.0.0"
  scenario_patrol: ^0.4.0-dev.1
```

追加したら `flutter pub get` を実行します。ジェネレーター（`scenario_patrol_generator`）は、`scenario_patrol` がちょうど対応する版を連れてくるので、自分では追加しないでください。

## 最初のファイルを作る

Flutter プロジェクトのルートで `init` を1回実行します。テンプレートとメッセージは日本語になります。英語にするときは `--locale en` を付けます。

```bash
dart run scenario_patrol init   # 英語にするときは --locale en を付ける
```

`init` は次のファイルを作ります。すでにあるファイルには手を付けません。

| ファイル | 中身 |
| --- | --- |
| `scenario_patrol.yaml` | 設定（[Configuration](../configuration.md)、英語） |
| `e2e/scenarios/sample.yaml` | シナリオの見本 |
| `e2e/test_ids.yaml` | 識別子のカタログ。アプリの要素に付ける名前と、それぞれの説明 |
| `patrol_test/launch.dart` | 起動関数のテンプレート |
| `patrol_test/steps/` | Dart で書くカスタムステップを置く場所 |
| `.vscode/settings.json`、`.vscode/extensions.json` | VS Code でシナリオファイルの補完を出すための設定 |
| `.gitignore` | 生成されるテストとスキーマの行 |

## 起動関数を書く

生成されたテストは、`patrol_test/launch.dart` の起動関数を呼んでアプリを起動します。`main()` と同じ初期化（Firebase、依存性の注入など）を行ってから、アプリを表示してください。`app.locale` の言語（`ctx.locale`）はアプリに渡します。渡し方はアプリしだいで、この例では `MaterialApp.locale` につながる `locale` 引数で渡しています。アプリを `ctx.wrap` で包むと、プリセットがテスト用の部品を差し込めます。`main()` を初期化と `runApp` に分けておくと、どちらからも同じコードを呼べます。テンプレートの `throw UnimplementedError(...)` を、次のように書き換えます。

```dart
// patrol_test/launch.dart
import 'package:flutter/widgets.dart';               // Locale
import 'package:patrol/patrol.dart';
import 'package:scenario_patrol/annotations.dart';
import 'package:scenario_patrol/runtime.dart';
import 'package:my_app/main.dart';                   // bootstrap と MyApp。my_app はアプリのパッケージ名にする

@ScenarioLaunch()
Future<void> launchApp(PatrolIntegrationTester $, LaunchContext ctx) async {
  await bootstrap();                                    // main() と共通の初期化
  final locale = appLocale(ctx.locale);                 // app.locale（ja、en_US、zh-Hant-TW など）
  await $.pumpWidgetAndSettle(ctx.wrap(MyApp(locale: locale)));   // ctx.wrap がプリセットを当てる
}

/// `app.locale`（`ja`、`en_US`、`zh-Hant-TW` など）を [Locale] にする。設定していなければ null。
Locale? appLocale(String? tag) {
  if (tag == null) return null;
  final parts = tag.split(RegExp('[-_]'));
  final subtags = parts.skip(1);
  return Locale.fromSubtags(
    languageCode: parts.first,
    scriptCode: subtags.where((s) => s.length == 4).firstOrNull,  // Hant
    countryCode: subtags.where((s) => s.length != 4).firstOrNull, // TW, US, 419
  );
}

// lib/main.dart
Future<void> main() async {
  await bootstrap();
  runApp(const MyApp());
}
```

初期化のないアプリなら、起動関数を書かずに、ジェネレーターにウィジェットを表示させたり `main()` を呼ばせたりもできます。[Configuration](../configuration.md#app)（英語）の `app.launch` を見てください。

## シナリオを書く

シナリオで使う要素に、`e2e/test_ids.yaml` で識別子を付けます。

```yaml
# e2e/test_ids.yaml
auth:
  login_email: ログイン画面のメールアドレス欄
  login_password: ログイン画面のパスワード欄
  login_submit: ログインボタン
```

`generate` を実行すると、カタログから `lib/test_ids.g.dart` に定数が作られます。これをウィジェットの key に使います。

```dart
import 'package:my_app/test_ids.g.dart';

TextField(key: TestIds.loginEmail, ...)
```

それからシナリオを書きます。

```yaml
# e2e/scenarios/login.yaml
feature: ログイン
platforms: [android, ios]
tags: [smoke]

background:
  - launch

scenarios:
  - name: 正しいメールアドレスとパスワードでログインできる
    steps:
      - enterText: { target: login_email, text: "${env.EMAIL}" }
      - enterText: { target: login_password, text: "${env.PASSWORD}" }
      - tap: login_submit
      - see: ようこそ
```

`login_submit` はカタログの識別子で、`ようこそ` は画面に表示される文字です。`${env.EMAIL}` と `${env.PASSWORD}` には、テストを動かすときに値を渡します。`tags` を付けておくと、CI で一部のシナリオだけを動かせます。それぞれの部分の意味は[シナリオの書き方](./writing-scenarios.md)で、すべてのステップは[ステップ一覧](https://masa-futa.github.io/scenario_patrol/ja/reference/steps)で説明しています。

## 確かめる・生成する・動かす

```bash
dart run scenario_patrol validate   # YAML を確かめる。何も書き出さない
dart run scenario_patrol generate   # Patrol のテスト、lib/test_ids.g.dart、JSON Schema を書き出す
dart run scenario_patrol test --dart-define=EMAIL=user@example.com --dart-define=PASSWORD=secret
```

書き間違いは、コードを生成する前に、ファイル・行・直し方とともに表示されます。上のシナリオで `tap: login_sumbit` と書いた場合は次のようになります。

```text
e2e/scenarios/login.yaml:14:14 error
  識別子 "login_sumbit" は e2e/test_ids.yaml にありません。
  もしかして: login_submit
  小文字・数字・_ だけの文字列は識別子として扱われます。表示テキスト "login_sumbit" を指定する場合は { text: login_sumbit } と書いてください。

  13 |       - enterText: { target: login_password, text: "${env.PASSWORD}" }
  14 |       - tap: login_sumbit
     |              ^^^^^^^^^^^^
```

`test` は検証と生成を行ってから、生成したテストで `patrol test` を実行します。シナリオのファイルかフォルダを指定すると、それだけを動かします。`patrol test` に渡す引数（`--flavor`、`--dart-define`、`--tags`、`-d` など）はそのあとに書き、そのまま渡されます。次の例は `login.yaml` だけを、端末 `emulator-5554` で動かします（使える端末は `flutter devices` で分かります）。

```bash
dart run scenario_patrol test e2e/scenarios/login.yaml -d emulator-5554 \
  --dart-define=EMAIL=user@example.com --dart-define=PASSWORD=secret
```

編集している間は、`dart run scenario_patrol generate --watch` を動かしておくと保存のたびに生成し直します。build_runner を使っているプロジェクトなら、build_runner で生成することもできます。[Generating on save, or with build_runner](../../README.md#generating-on-save-or-with-build_runner)（英語）を見てください。

## エディタを準備する

VS Code に [Red Hat の YAML 拡張機能](https://marketplace.visualstudio.com/items?itemName=redhat.vscode-yaml)を入れます（`init` がおすすめの拡張機能として登録します）。すると、シナリオファイルとフローファイルで、ステップ・識別子・カスタムステップ・フローの補完と説明が出て、間違いにはその場で印が付きます。もとになるのは `.scenario_patrol/schema.json` で、`generate` が書き出します。スキーマだけを書き出すには `dart run scenario_patrol schema` を使います。

## 準備ができているか確かめる

```bash
dart run scenario_patrol doctor
```

`doctor` は、`validate` では確かめないことを確かめます。パッケージの版、`patrol_cli`、Android と iOS の Patrol の設定、起動関数、VS Code の設定、`.gitignore` です。項目ごとに ✓ か、何がどのファイルでおかしいか、どう直すかを表示します。終了コードが 1 になるのはエラーのときだけなので、CI で `patrol test` の前に動かせます。

## CI で動かす

```bash
dart run scenario_patrol validate                # プルリクエストごとに。端末不要、数秒で終わる
dart run scenario_patrol generate --check        # lib/test_ids.g.dart が e2e/test_ids.yaml と合っているか
dart run scenario_patrol test --tags smoke \
  --dart-define=EMAIL="$E2E_EMAIL" --dart-define=PASSWORD="$E2E_PASSWORD"   # 生成してから、端末で patrol test
```

`--tags smoke` は、上の `login.yaml` のように `smoke` のタグを付けたシナリオだけを動かします。`E2E_EMAIL` と `E2E_PASSWORD` は、CI のシークレットに置いた値です。

`validate`・`generate`・`schema`・`steps`・`doctor` に `--format json` を付けると、問題ごとのファイル・行・メッセージ・ヒントを1つの JSON で出力します。問題を GitHub Actions の注釈にする例が [JSON output](../design.md#json-output)（英語）にあります。生成したテストをコミットするかどうかは設定で決めます。[Configuration](../configuration.md#commit)（英語）の `commit` を見てください。

## 次に読むページ

- [シナリオの書き方](./writing-scenarios.md): シナリオを書く人のためのガイド
- [ステップ一覧](https://masa-futa.github.io/scenario_patrol/ja/reference/steps)と [CLI commands](https://masa-futa.github.io/scenario_patrol/reference/cli)（英語）
- [AI agents and patrol_mcp](../patrol-mcp.md)（英語）: コーディングエージェントにシナリオを書かせ、テストを動かす
- [example/](../../example/): シナリオと生成したテストのそろった小さなアプリ
