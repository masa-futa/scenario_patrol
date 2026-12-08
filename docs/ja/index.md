---
layout: home

hero:
  name: scenario_patrol
  text: E2E テストのシナリオを YAML で書き、Patrol のテストを生成する
  tagline: シナリオはエンジニアでなくても書けます。書き間違いは、コードを生成する前に、ファイル・行・直し方つきで知らせます。
  actions:
    - theme: brand
      text: はじめに
      link: /ja/getting-started
    - theme: alt
      text: シナリオの書き方
      link: /ja/writing-scenarios
    - theme: alt
      text: ステップ一覧
      link: /ja/reference/steps

features:
  - title: だれでも読めるシナリオ
    details: シナリオは tap・enterText・see のようなステップを並べたものです。要素は、カタログの識別子か、画面に出ている文字で指します。
  - title: 生成の前に間違いを見つける
    details: すべての書き間違いを、ファイル・行・直し方の案とともに一度に知らせてから、テストを生成します。YAML が原因で、生成したコードがコンパイルできなくなることはありません。
  - title: ふつうの Patrol のテスト
    details: 生成されるのはふつうの Patrol のコードです。同じ YAML からは同じコードができ、Android と iOS で patrol test で動きます。
  - title: エディタで補完
    details: プロジェクトから作る JSON Schema で、VS Code でステップ・識別子・カスタムステップが補完され、間違いにはその場で印が付きます。
---

```yaml
# e2e/scenarios/login.yaml
feature: ログイン
platforms: [android, ios]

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

## 日本語のページについて

英語のページが原文です。日本語に訳してあるのは次のページです。ほかのページは英語のままで、メニューに「（英語）」と付けています。

- [はじめに](./getting-started.md)
- [シナリオの書き方](./writing-scenarios.md)
- [バージョンを上げる（移行ガイド）](./migration.md)
- [ステップ一覧](https://masa-futa.github.io/scenario_patrol/ja/reference/steps)（ステップの説明はジェネレーターの日本語メッセージから生成しています）

訳は英語のページより遅れることがあります。食い違うときは英語のページが正しい内容です。
