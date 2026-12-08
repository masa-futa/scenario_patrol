// Writes the generated reference pages of the documentation site:
//
// - reference/steps.md and ja/reference/steps.md, from the generator's own
//   step catalog (`steps --format json`) and JSON Schema (`schema`), so the
//   step reference cannot drift from the code.
// - reference/cli.md, from the `--help` output of every command.
//
// The generator runs from this repository's source, in a small project made
// under .vitepress/.reference/ (one per message locale). That project is inside
// the pub workspace, so the generator finds the resolved patrol package and
// lists the `platform:` methods of that version. Run `flutter pub get` at the
// repository root first.
//
// The pages are not committed (see docs/.gitignore): `npm run build` and
// `npm run dev` write them again every time.

import { execFileSync } from 'node:child_process';
import { mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const docs = resolve(dirname(fileURLToPath(import.meta.url)), '../..');
const repo = resolve(docs, '..');
const cli = join(repo, 'packages/scenario_patrol_generator/bin/scenario_patrol.dart');
const work = join(docs, '.vitepress/.reference');

function run(cwd, args) {
  return execFileSync('dart', ['run', cli, ...args], {
    cwd,
    encoding: 'utf8',
    stdio: ['ignore', 'pipe', 'inherit'],
  });
}

/** Runs a command with `--format json` and fails on any diagnostic. */
function runJson(cwd, args) {
  const out = JSON.parse(run(cwd, [...args, '--format', 'json']));
  if (out.diagnostics.length > 0) {
    for (const d of out.diagnostics) console.error(`${d.file ?? ''}: ${d.message}`);
    throw new Error(`scenario_patrol ${args.join(' ')} reported problems`);
  }
  return out.result;
}

/** Reads the step catalog and the schema with messages in [locale]. */
function catalog(locale) {
  const dir = join(work, locale);
  rmSync(dir, { recursive: true, force: true });
  mkdirSync(join(dir, 'e2e/scenarios'), { recursive: true });
  // `main` needs no launch function, so the project needs no Dart files.
  writeFileSync(
    join(dir, 'scenario_patrol.yaml'),
    `app:\n  launch: main\n  import: package:app/main.dart\nmessages:\n  locale: ${locale}\n`,
  );
  writeFileSync(join(dir, 'e2e/test_ids.yaml'), '');
  const steps = runJson(dir, ['steps']);
  runJson(dir, ['schema']);
  const schema = JSON.parse(readFileSync(join(dir, '.scenario_patrol/schema.json'), 'utf8'));
  return { steps, schema };
}

const text = {
  en: {
    title: 'Step reference',
    intro: (v) =>
      `Every step a scenario can use, with its forms and keys. This page is generated from the step catalog and the JSON Schema of scenario_patrol_generator ${v}, so it lists exactly what validation accepts. \`dart run scenario_patrol steps\` prints the same list for your project, with its custom steps, presets and flows.`,
    guide: 'For when to use which step, see [Writing scenarios](../writing-scenarios.md#steps-by-what-you-want-to-do).',
    groups: {
      flutter: 'Flutter actions',
      assert: 'Assertions and waits',
      native: 'Native (OS UI)',
      record: 'Recording',
      control: 'Control flow',
      reuse: 'Reuse and custom steps',
      other: 'Other steps',
    },
    noArgs: 'Takes no value: write the name alone, as `- NAME`.',
    alsoNoArgs: 'Can also be written alone, as `- NAME`.',
    shortForm: 'Short form',
    longForm: 'Keys',
    key: 'Key',
    type: 'Value',
    required: 'Required',
    description: 'Description',
    yes: 'yes',
    values: {
      target: '[selector](#selectors)',
      nativeTarget: '[native selector](#native-selectors)',
      webTarget: 'web selector (Patrol `WebSelector` keys)',
      identifier: 'identifier',
      duration: '[duration](#durations)',
      nestedSteps: 'list of steps',
      string: 'text',
      number: 'number',
      integer: 'whole number',
      boolean: '`true` / `false`',
      object: 'mapping',
      any: 'any value',
    },
    selectors: 'Selectors',
    selectorsIntro:
      'Steps that act on an element take a selector: an identifier from `e2e/test_ids.yaml`, visible text, or a mapping with the keys below. [Pointing at an element](../writing-scenarios.md#pointing-at-an-element) explains how the short form is read.',
    nativeSelectors: 'Native selectors',
    nativeSelectorsIntro:
      'Native steps act on OS UI. Their short form is visible text, not an identifier.',
    durations: 'Durations',
    platformTitle: (v) => `\`platform:\` methods (patrol ${v})`,
    platformIntro: (v) =>
      `\`platform:\` calls a method of Patrol's \`$.platform\`. The list comes from the patrol package your project resolves; this site was built with patrol ${v}, so run \`dart run scenario_patrol steps\` for the methods of your version.`,
    method: 'Method',
    platforms: 'Platforms',
    arguments: 'Arguments',
    or: '; or ',
    all: 'all',
    platformShort: 'method name, for a method without required arguments',
    platformLong: '`{ method: arguments }`, with the arguments in the [table below](#platform-methods)',
    keys: {
      target: 'The element to act on',
      text: 'The text to type, or to compare',
      visibleTimeout: 'How long to wait for the element to be visible',
      settleTimeout: 'How long to wait for the screen to settle',
      timeout: 'How long to wait',
      hideKeyboard: 'Whether to close the keyboard afterwards',
      view: 'The scrollable to scroll, if there are several',
      scrollDirection: 'The direction to scroll in',
      maxScrolls: 'How many times to scroll before giving up',
      step: 'How far to scroll each time, in logical pixels',
      dragDuration: 'How long each scroll gesture takes',
      settleBetweenScrollsTimeout: 'How long to wait for the screen to settle between scrolls',
      direction: 'The way the finger moves',
      distance: 'How far the finger moves, in logical pixels (300 by default)',
      count: 'The number of elements expected',
      location: 'Precise (`fine`) or approximate (`coarse`) location',
      times: 'How many times to run the steps',
      steps: 'The steps to run',
      then: 'The steps to run if the element is visible',
      else: 'The steps to run if it is not',
      flow: 'The flow file name, without `.yaml`',
      'onPlatform.android': 'The steps to run on Android',
      'onPlatform.ios': 'The steps to run on iOS',
      'onPlatform.web': 'The steps to run on the web',
      'onPlatform.macos': 'The steps to run on macOS',
      id: 'An identifier from the catalog',
      key: 'An identifier, matched as a Flutter `Key`',
      within: 'Only look inside this element',
      containing: 'Only match elements that contain this element',
      index: 'Which match to use when several elements match, from 0',
      'native.id': 'Android resource ID / iOS identifier',
      'native.android': 'Selector keys used only on Android',
      'native.ios': 'Selector keys used only on iOS',
    },
    generated: 'Generated by `docs/.vitepress/scripts/reference.mjs`. Do not edit.',
  },
  ja: {
    title: 'ステップ一覧',
    intro: (v) =>
      `シナリオで使えるすべてのステップと、その書き方・キーの一覧です。scenario_patrol_generator ${v} のステップカタログと JSON Schema から生成しているので、検証が受け付ける内容とずれません。\`dart run scenario_patrol steps\` を実行すると、プロジェクトのカスタムステップ・プリセット・フローも含めた同じ一覧が表示されます。`,
    guide: 'どのステップをいつ使うかは、[シナリオの書き方](../writing-scenarios.md#やりたいことごとのステップ)を見てください。',
    groups: {
      flutter: 'Flutter の操作',
      assert: '確認と待機',
      native: 'ネイティブ（OS の画面）',
      record: '記録',
      control: '繰り返しと分岐',
      reuse: '再利用とカスタムステップ',
      other: 'その他のステップ',
    },
    noArgs: '値は取りません。`- NAME` のように名前だけを書きます。',
    alsoNoArgs: '`- NAME` のように名前だけでも書けます。',
    shortForm: '短い書き方',
    longForm: 'キー',
    key: 'キー',
    type: '値',
    required: '必須',
    description: '説明',
    yes: '必須',
    values: {
      target: '[セレクター](#セレクター)',
      nativeTarget: '[ネイティブのセレクター](#ネイティブのセレクター)',
      webTarget: 'Web のセレクター（Patrol の `WebSelector` のキー）',
      identifier: '識別子',
      duration: '[時間](#時間)',
      nestedSteps: 'ステップのリスト',
      string: '文字',
      number: '数値',
      integer: '整数',
      boolean: '`true` / `false`',
      object: 'マッピング',
      any: '任意の値',
    },
    selectors: 'セレクター',
    selectorsIntro:
      '要素を操作するステップには、セレクターを書きます。`e2e/test_ids.yaml` の識別子、画面に表示される文字、または下のキーを持つマッピングです。短い書き方がどう読まれるかは[要素の指し方](../writing-scenarios.md#要素の指し方)を見てください。',
    nativeSelectors: 'ネイティブのセレクター',
    nativeSelectorsIntro: 'ネイティブのステップは OS の画面を操作します。短い書き方は識別子ではなく、表示される文字です。',
    durations: '時間',
    platformTitle: (v) => `\`platform:\` のメソッド（patrol ${v}）`,
    platformIntro: (v) =>
      `\`platform:\` は Patrol の \`$.platform\` のメソッドを呼びます。一覧はプロジェクトで解決された patrol パッケージから作られます。このサイトは patrol ${v} で生成しています。お使いの版のメソッドは \`dart run scenario_patrol steps\` で確かめてください（説明は Patrol のソースのままの英語です）。`,
    method: 'メソッド',
    platforms: 'プラットフォーム',
    arguments: '引数',
    or: '／または ',
    all: 'すべて',
    platformShort: 'メソッド名（必須の引数がないメソッド）',
    platformLong: '`{ メソッド: 引数 }`。引数は[下の表](#platform-methods)のとおり',
    keys: {
      target: '操作する要素',
      text: '入力する文字、または比べる文字',
      visibleTimeout: '要素が表示されるまで待つ時間',
      settleTimeout: '画面の動きが落ち着くまで待つ時間',
      timeout: '待つ時間',
      hideKeyboard: '入力のあとにキーボードを閉じるか',
      view: 'スクロールする領域（複数あるとき）',
      scrollDirection: 'スクロールする向き',
      maxScrolls: 'あきらめるまでにスクロールする回数',
      step: '1回にスクロールする量（論理ピクセル）',
      dragDuration: '1回のスクロール操作にかける時間',
      settleBetweenScrollsTimeout: 'スクロールの合間に画面が落ち着くまで待つ時間',
      direction: '指を動かす向き',
      distance: '指を動かす距離（論理ピクセル。既定は 300）',
      count: 'あるはずの要素の数',
      location: '正確な位置（`fine`）かおおよその位置（`coarse`）か',
      times: 'ステップを繰り返す回数',
      steps: '実行するステップ',
      then: '要素が表示されているときに実行するステップ',
      else: '表示されていないときに実行するステップ',
      flow: 'フローのファイル名（`.yaml` なし）',
      'onPlatform.android': 'Android で実行するステップ',
      'onPlatform.ios': 'iOS で実行するステップ',
      'onPlatform.web': 'Web で実行するステップ',
      'onPlatform.macos': 'macOS で実行するステップ',
      id: 'カタログの識別子',
      key: 'Flutter の `Key` として探す識別子',
      within: 'この要素の中だけを探す',
      containing: 'この要素を含む要素だけに絞る',
      index: '複数見つかったときに何番目を使うか（0 から）',
      'native.id': 'Android のリソース ID / iOS の identifier',
      'native.android': 'Android だけで使うセレクターのキー',
      'native.ios': 'iOS だけで使うセレクターのキー',
    },
    generated: '`docs/.vitepress/scripts/reference.mjs` が生成したページです。直接編集しないでください。',
  },
};

// Grouping for the page only. A step that is in no group still appears, under
// "Other steps", so a new step never goes missing from the reference.
const groups = {
  flutter: ['launch', 'tap', 'longPress', 'enterText', 'clear', 'scrollTo', 'swipe', 'pullToRefresh', 'goBack'],
  assert: [
    'see', 'notSee', 'seeCount', 'seeText', 'seeEnabled', 'seeDisabled',
    'waitUntilVisible', 'waitUntilExists', 'waitUntilGone', 'pumpAndSettle', 'pump',
  ],
  native: ['permission', 'nativeTap', 'nativeEnterText', 'openUrl', 'pressHome', 'pressBack', 'platform'],
  record: ['screenshot', 'log'],
  control: ['repeat', 'ifVisible', 'onPlatform', 'optional'],
  reuse: ['include', 'step'],
};

// Text from the schema and from Patrol's sources goes into Markdown table
// cells, where `|` ends a cell and `<` or `{{` would be read as HTML or Vue.
const cell = (s) =>
  String(s ?? '')
    .replaceAll('|', '\\|')
    .replaceAll('\n', ' ')
    .replaceAll('<', '&lt;')
    .replaceAll('{{', '&#123;&#123;');

function describeValue(schema, t) {
  if (!schema) return t.values.any;
  // A definition this script does not know yet is shown by its name, so a
  // new kind of value never fails the build.
  if (schema.$ref) {
    const name = schema.$ref.split('/').pop();
    return t.values[name] ?? `\`${name}\``;
  }
  if (schema.allOf?.length === 1) return describeValue(schema.allOf[0], t);
  if (schema.const !== undefined) return `\`${schema.const}\``;
  if (schema.enum) return schema.enum.map((v) => `\`${v}\``).join(' / ');
  if (schema.anyOf) return [...new Set(schema.anyOf.map((s) => describeValue(s, t)))].join(', ');
  const types = Array.isArray(schema.type) ? schema.type : [schema.type ?? 'any'];
  return types.map((x) => t.values[x] ?? x).join(', ');
}

// Keys without a description in the schema get one from `t.keys`, looked up
// first as `<context>.<key>` and then as `<key>`.
function keyTable(object, t, context) {
  const required = new Set(object.required ?? []);
  const rows = Object.entries(object.properties ?? {}).map(([key, s]) => {
    const description = s.description ?? t.keys[`${context}.${key}`] ?? t.keys[key];
    return `| \`${key}\` | ${cell(describeValue(s, t))} | ${required.has(key) ? t.yes : ''} | ${cell(description)} |`;
  });
  return [`| ${t.key} | ${t.type} | ${t.required} | ${t.description} |`, '| --- | --- | --- | --- |', ...rows].join('\n');
}

/**
 * The forms a value can take, with nested `anyOf` (one per platform for some
 * `platform:` methods) read through. Each form keeps its own `required`.
 */
function formsOf(schema) {
  if (schema.anyOf && Object.keys(schema).every((k) => k === 'anyOf' || k === 'description')) {
    return schema.anyOf.flatMap(formsOf);
  }
  return [schema];
}

const isObjectForm = (f) => f.type === 'object' && f.properties;

/** Distinct values, in order, by their text. */
const distinct = (list) => [...new Set(list)];

/**
 * The arguments of a `platform:` method: its short forms, then the keys of
 * each mapping form, required ones marked with `*`. Forms that differ by
 * platform are separated with "; or".
 */
function methodArguments(schema, t) {
  if (!schema) return '';
  const forms = formsOf(schema);
  const shorts = distinct(forms.filter((f) => !isObjectForm(f)).map((f) => describeValue(f, t)));
  const objects = distinct(
    forms.filter(isObjectForm).map((o) => {
      const required = new Set(o.required ?? []);
      return Object.keys(o.properties).map((k) => `\`${k}\`${required.has(k) ? '*' : ''}`).join(', ');
    }),
  ).filter((keys) => keys !== '');
  const parts = [];
  if (shorts.length) parts.push(`${t.shortForm}: ${shorts.join(', ')}`);
  if (objects.length) parts.push(objects.join(t.or));
  return parts.join('; ');
}

/** The Markdown body for one step. */
function stepSection(name, description, schema, bare, t) {
  const out = [`### \`${name}\``, '', description, ''];
  if (!schema) {
    out.push(t.noArgs.replace('NAME', name));
    return out.join('\n');
  }
  if (bare) out.push(t.alsoNoArgs.replace('NAME', name), '');
  const forms = formsOf(schema);
  const objects = forms.filter(isObjectForm);
  const shorts = distinct(forms.filter((f) => !isObjectForm(f)).map((f) => describeValue(f, t)));
  if (shorts.length > 0) out.push(`- ${t.shortForm}: ${shorts.join(', ')}`, '');
  for (const o of objects) out.push(`${t.longForm}:`, '', keyTable(o, t, name), '');
  return out.join('\n');
}

function stepsPage(locale, { steps, schema }, version) {
  const t = text[locale];
  const step = schema.definitions.step;
  const bare = new Map(step.then.anyOf.map((s) => [s.const, s.description]));
  const withValue = step.else.properties;
  const described = new Map(steps.builtIn.map((s) => [s.name, s.description]));
  const names = [...new Set([...described.keys(), ...Object.keys(withValue), ...bare.keys()])];

  const grouped = Object.fromEntries(Object.keys(t.groups).map((g) => [g, []]));
  for (const name of names) {
    const g = Object.keys(groups).find((k) => groups[k].includes(name)) ?? 'other';
    grouped[g].push(name);
  }
  for (const g of Object.keys(groups)) {
    grouped[g].sort((a, b) => groups[g].indexOf(a) - groups[g].indexOf(b));
  }

  const out = [
    `<!-- ${t.generated} -->`,
    '',
    `# ${t.title}`,
    '',
    t.intro(version),
    '',
    t.guide,
    '',
  ];
  for (const [g, list] of Object.entries(grouped)) {
    if (list.length === 0) continue;
    out.push(`## ${t.groups[g]}`, '');
    for (const name of list) {
      const description =
        described.get(name) ?? withValue[name]?.description ?? bare.get(name) ?? '';
      if (name === 'platform') {
        // Its methods and their arguments are listed in their own section.
        out.push(`### \`${name}\``, '', description, '', `- ${t.shortForm}: ${t.platformShort}`, `- ${t.platformLong}`, '');
        continue;
      }
      out.push(stepSection(name, description, withValue[name], bare.has(name) && !!withValue[name], t), '');
    }
  }

  const defs = schema.definitions;
  const detailed = defs.target.anyOf.find((s) => s.type === 'object');
  out.push(`## ${t.selectors}`, '', t.selectorsIntro, '', keyTable(detailed, t, 'selector'), '');
  const nativeDetailed = (defs.nativeTarget.anyOf ?? []).find((s) => s.type === 'object');
  out.push(`## ${t.nativeSelectors}`, '', t.nativeSelectorsIntro, '');
  if (nativeDetailed) out.push(keyTable(nativeDetailed, t, 'native'), '');
  out.push(`## ${t.durations}`, '', defs.duration.description, '');

  const platform = steps.platform;
  if (platform?.methods?.length) {
    const withArgs = withValue.platform.anyOf.find((s) => s.type === 'object')?.properties ?? {};
    out.push(`## ${t.platformTitle(platform.patrolVersion)} {#platform-methods}`, '', t.platformIntro(platform.patrolVersion), '');
    out.push(`| ${t.method} | ${t.platforms} | ${t.arguments} | ${t.description} |`, '| --- | --- | --- | --- |');
    for (const m of platform.methods) {
      out.push(
        `| \`${m.name}\` | ${m.platforms ? m.platforms.join(', ') : t.all} | ${cell(methodArguments(withArgs[m.name], t))} | ${cell(m.description)} |`,
      );
    }
    out.push('');
  }
  return out.join('\n');
}

function cliPage(version) {
  const help = run(work, ['help']);
  const commands = [...help.matchAll(/^ {2}([a-z]+) {2,}/gm)].map((m) => m[1]);
  const out = [
    `<!-- ${text.en.generated} -->`,
    '',
    '# CLI commands',
    '',
    `Every command of \`dart run scenario_patrol\`, with the help it prints (scenario_patrol_generator ${version}). Run them in the root of your Flutter project. [Getting started](../getting-started.md) shows them in order, and \`--format json\` is described in [JSON output](../design.md#json-output).`,
    '',
    '```text',
    help.trimEnd(),
    '```',
    '',
  ];
  for (const command of commands) {
    out.push(`## \`${command}\``, '', '```text', run(work, [command, '--help']).trimEnd(), '```', '');
  }
  return out.join('\n');
}

const pubspec = readFileSync(join(repo, 'packages/scenario_patrol_generator/pubspec.yaml'), 'utf8');
const version = pubspec.match(/^version: (.+)$/m)[1].trim();

mkdirSync(join(docs, 'reference'), { recursive: true });
mkdirSync(join(docs, 'ja/reference'), { recursive: true });
writeFileSync(join(docs, 'reference/steps.md'), stepsPage('en', catalog('en'), version));
writeFileSync(join(docs, 'ja/reference/steps.md'), stepsPage('ja', catalog('ja'), version));
writeFileSync(join(docs, 'reference/cli.md'), cliPage(version));
console.log('Wrote reference/steps.md, ja/reference/steps.md and reference/cli.md');
