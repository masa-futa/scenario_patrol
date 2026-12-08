# バージョンを上げる（移行ガイド）

> このページは [Upgrading](../migration.md) の日本語訳です。内容が食い違うときは英語のページが正しい内容です。

0.1 以降の変更のうち、動いていたプロジェクトが動かなくなる、または動きが変わるものと、その直し方をまとめます。各節の最初に「関係する人」を書いているので、関係のない節は読み飛ばしてかまいません。

1.0 からは、セマンティック バージョニングに従います。何がその対象かは、設計書（英語）の [What 1.0 freezes](../design.md#what-10-freezes) にあります。

## バージョンを上げる手順

1. `pubspec.yaml` の `scenario_patrol` の版を変えて、`flutter pub get` を実行します。上げるのは `scenario_patrol` だけです。`scenario_patrol_generator` は、`scenario_patrol` と同じ版がいっしょに入ります。`pubspec.yaml` に `scenario_patrol_generator` も書いているときは、消すか、同じ版にしてください。
2. `dart run scenario_patrol doctor` を実行します。ジェネレーターの版のずれや、新しい版で要る設定を知らせます。
3. `dart run scenario_patrol validate` を実行し、出た問題を直します。下の各節に、検証が何と言うかを書いています。
4. `dart run scenario_patrol generate` を実行し、変わった生成ファイルをコミットします。識別子の定数（`lib/test_ids.g.dart`）は既定でコミットするファイル（`commit.ids: true`）で、先頭に版が書かれているので版を上げると変わります。生成したテストをコミットしている（`commit.tests: true`）なら、テストもコミットします。`generate --check` はディスク上のファイルと YAML を比べるので、作り直せば手元では通ります。しかし CI はコミットされた内容を取り出して確かめるので、作り直したファイルをコミットするまで CI では失敗します（[生成コードとコミットしたテスト](#生成コードとコミットしたテスト)）。
5. AI エージェント向けのスキルを使っているなら、使う版に合わせて入れ直します: `dart run skills@ get scenario_patrol --skill scenario-patrol-write-scenarios`

## 0.4 から 1.0

### `notSee` が、消えるまで待つようになった

**関係する人**: `notSee` を使うシナリオやフロー。直すところはありません。

`notSee` は、これまでその瞬間の画面を1回だけ確かめていました。1.0 からは、要素が消えるまで待ってから確かめます。`see` が現れるまで待つのと同じです。`timeout`（既定は `existsTimeout` の 10 秒）を過ぎても残っていれば失敗します。

```yaml
- tap: save_button
- notSee: 保存中…                      # 表示が消えるまで待つ
- notSee: { target: エラー, timeout: 2s }
```

これまで通っていた `notSee` は、そのまますぐに通ります。何も見つからなければ待たずに終わるからです。要素がまだあって失敗していた `notSee` は、消えるのを待つようになり、`timeout` までに消えれば通ります。たとえば 2 秒後に消える要素では、これまでの `notSee` はすぐに失敗していましたが、今は待ってから通ります。失敗するのは、`timeout` を過ぎても要素が残っているときだけです。同じ要素の `notSee` の直前に置いていた `waitGone`（今の `waitUntilGone`）は、もう要りません。消すときは、`waitGone` に `timeout` を書いていたら `notSee` に移してください。移さないと、`notSee` は `existsTimeout` までしか待ちません。

```yaml
# 前
- waitGone: { target: 読み込み中, timeout: 30s }
- notSee: 読み込み中
# 後
- notSee: { target: 読み込み中, timeout: 30s }
```

### `waitGone` が `waitUntilGone` になった

**関係する人**: `waitGone` を使うシナリオやフロー。

Patrol の `waitUntilVisible`・`waitUntilExists` に合わせて、名前を変えました。引数は同じです。古い名前は検証が知らせます（`messages.locale: ja` のとき）。

```
e2e/scenarios/checkout.yaml:15:9 error
  "waitGone" は 1.0 で "waitUntilGone" に名前が変わりました。"waitUntilGone" と書いてください。引数は同じです。
  もしかして: waitUntilGone
  ドキュメントの「Upgrading」（移行ガイド）を見てください: https://masa-futa.github.io/scenario_patrol/ja/migration
```

```yaml
# 前
- waitGone: 読み込み中
# 後
- waitUntilGone: 読み込み中
```

検証が `waitGone` を知らせるのは、シナリオと、シナリオから include されているフローです。どのシナリオからも include されていないフローは確かめられません（ステップを確かめていないという警告だけが出ます）。フローのフォルダーでも `waitGone` を探してください。

`waitUntilGone` は、`waitUntilVisible` と同じくエンジニア向けのステップです。何かが消えたことを確かめるときは、待つようになった `notSee` を使ってください。

### メッセージの既定の言語が英語になった

**関係する人**: `scenario_patrol.yaml` に `messages.locale` を書いていないプロジェクト。`--locale` を付けずに `init` を実行する人。

検証のメッセージ、`doctor`、`steps`、`--format json`、JSON Schema の説明（エディターの補完に出るもの）は、これまで `messages.locale` に `en` と書かない限り日本語でした。1.0 からは、`ja` と書かない限り英語です。`init` はどちらの言語でも `messages.locale` を書くので、`init` で作ったプロジェクトの言語は変わりません。日本語のままにするには、`scenario_patrol.yaml` に次の 1 行を足します。

```yaml
messages: { locale: ja }
```

`init` も、`--locale ja` を付けない限り英語のテンプレートを書きます。

```bash
dart run scenario_patrol init --locale ja
```

### `ctx.locale` が `Locale` になった

**関係する人**: 起動関数やプリセットで `ctx.locale` を読んでいるエンジニア。

`LaunchContext.locale` と `PresetContext.locale` は、これまで `app.locale` の文字列（`String?`）でした。1.0 からは、その文字列から作った Flutter の `Locale?` です。文字列を `Locale` に直していたコードを消し、`ctx.locale` をそのまま渡してください。直す場所はコンパイラが示します。

```dart
// 前
final locale = ctx.locale == null ? null : Locale(ctx.locale!);
await $.pumpWidgetAndSettle(ctx.wrap(MyApp(locale: locale)));

// 後
await $.pumpWidgetAndSettle(ctx.wrap(MyApp(locale: ctx.locale)));
```

文字列が要るときは、`ctx.locale?.toLanguageTag()` で取り出せます（`en-US`）。

`app.locale` は言語タグで書きます。言語、必要なら文字（4 文字）と地域（2 文字か 3 桁）を、`-` か `_` でつなぎます（`ja`、`en-US`、`en_US`、`zh-Hant-TW`、`es-419`）。それ以外は検証が `scenario_patrol.yaml` のエラーとして知らせます。

### Dart のコードは `package:scenario_patrol/scenario_patrol.dart` を import する

**関係する人**: カスタムステップ、プリセット、起動関数を書くエンジニア。ランタイムの関数を自分で呼んでいなければ、直すところはありません。

`package:scenario_patrol/scenario_patrol.dart` を足しました。注釈（`@ScenarioStep`・`@ScenarioPreset`・`@ScenarioLaunch`）と `LaunchContext`・`PresetContext` があり、ここがセマンティック バージョニングの対象です。`annotations.dart` と `runtime.dart` も今までどおり使えるので、今の import はそのまま動きます。新しく書くコードと `init` のテンプレートは、新しいライブラリを import します。

```dart
// 前
import 'package:scenario_patrol/annotations.dart';
import 'package:scenario_patrol/runtime.dart';
// 後
import 'package:scenario_patrol/scenario_patrol.dart';
```

`runtime.dart` は、生成したテストのためのものです。ジェネレーターといっしょに変わり、セマンティック バージョニングの対象ではないので、自分のコードから呼ばないでください。生成したテストが呼ばない関数（`sendBack`、`textOf`、`enabledStateOf`、`currentScenarioPlatform`、`hasPermissionDialogs`）は、もう公開していません。使っていた場合はコンパイラが知らせるので、Patrol や flutter_test の API に置き換えてください（プラットフォームなら Patrol の `patrolTargetPlatform`）。

## 0.3 から 0.4

破壊的な変更はありません。0.4 で足したコマンド（`test`、`doctor`、`generate --watch`）、build_runner の Builder、`--format json` は、今のプロジェクトを変えません。

## 0.2 から 0.3

### シナリオのフォルダーの中にあるフローのフォルダー

**関係する人**: `paths.scenarios` の中に `paths.flows` のフォルダー（既定は `e2e/flows`）があるプロジェクト。たとえば `paths.scenarios: e2e` のとき。既定のパスなら関係ありません。

0.3 で、`paths.flows` から読むフローのファイルを足しました。そのフォルダーが `paths.scenarios` の中にあると、そこにあるファイルはシナリオではなくフローとして読まれます。そこに置いていたシナリオはフローとして読まれ、`flow` キーがないと検証が知らせます。シナリオをフローのフォルダーの外に動かすか、`paths.flows` を別のフォルダーにしてください。

## 0.1 から 0.2

### 見える文字で、入力欄に入力した文字を探さなくなった（0.2.0-dev.4）

**関係する人**: 入力した文字を `see` で確かめていたシナリオ、入力欄を文字で指していたシナリオ。

文字のセレクター（`text`、`textContains`、見える文字としての短い書き方）は、画面に表示されている文字を探します。これまでは、利用者が編集できる入力欄の中身が同じ文字のときも見つけていました。そのため、検索欄に `Padding` と入力したあとの `tap: Padding` が、検索結果ではなく入力欄をタップしていました。`SelectableText` のような読み取り専用の文字は、今も見つかります。

- 入力欄の中身は、`see` に入力した文字を書くのではなく、入力欄の識別子に対する `seeText` で確かめます。

  ```yaml
  # 前
  - see: user@example.com
  # 後
  - seeText: { target: login_email, text: user@example.com }
  ```

- `enterText` と `clear` の対象は識別子で書きます。文字で書くと検証が知らせるので、入力欄に識別子を付けて（`e2e/test_ids.yaml` と、アプリの `Key`）、それを `target` に書きます。

入力した文字への `see` は、検証ではエラーになりません。テストを動かしたときに、入力欄の外にその文字がないので失敗します。

### ランタイムとジェネレーターが同じ版になった（0.2.0-dev.2）

**関係する人**: `pubspec.yaml` に `scenario_patrol_generator` を自分で書いているプロジェクト。

`scenario_patrol` は、自分とまったく同じ版の `scenario_patrol_generator` に依存します（これまでは新しい版も受け付けていました）。生成したテストが、ランタイムにある関数だけを呼ぶようにするためです。ジェネレーターを別の版に固定していると、依存関係が解決できません。`pubspec.yaml` から `scenario_patrol_generator` を消すか、同じ版にしてください。0.4 からは、版が違うと `doctor` が知らせます。

### パスはプロジェクトの中に置く（0.2.0-dev.3、0.2.0-dev.4）

**関係する人**: 珍しい `paths` の設定をしているプロジェクト。どの場合も、検証がパスを示して知らせます。

`generate`、`schema`、`init` は、書くファイルをすべて確かめてから書きます。

- `paths.ids` と `paths.ids_dart` を `.scenario_patrol/schema.json` にはできません。
- シンボリックリンクをたどったあとのパスが、プロジェクトの中にある必要があります。2 つの出力が同じファイルになってもいけません。リンクでプロジェクトの外に出る `paths.output` はエラーです。
- `generate` と `schema` が置き換えるのは、自分が書いたファイル（`// GENERATED by scenario_patrol` で始まるもの、`title` が scenario_patrol のスキーマ）だけです。

### `.inf` と `.nan` は数として読まない（0.2.0-dev.1）

**関係する人**: 動いていたプロジェクトにはいません。これらの値は、以前もコンパイルできない Dart になっていました。今は検証が知らせるので、数を書いてください。

## 生成コードとコミットしたテスト

**関係する人**: 生成したファイルをコミットしているプロジェクト（識別子の定数は既定でコミットする `commit.ids: true`、テストは `commit.tests: true` のとき）、生成したテストを手で直している人。

生成するテストと、それが呼ぶランタイムの関数は、どの版でもいっしょに変わることがあります。生成したファイルは YAML から作り直すものなので、これ自体は破壊的な変更ではありません。生成したファイルの先頭にはジェネレーターの版が書かれているので、カタログを変えていなくても、版を上げると `lib/test_ids.g.dart` も変わります。版を上げたら `generate` を実行し、変わったファイル（`lib/test_ids.g.dart` と、`commit.tests: true` ならテスト）をコミットしてください。`generate --check` はディスク上のファイルと YAML を比べるので、作り直せば手元では通りますが、CI はコミットされた内容を取り出すので、コミットするまで CI で失敗します。生成したテストは手で直さないでください。次の `generate` で置き換わります。
