import { posix } from 'node:path';
import { defineConfig, type DefaultTheme } from 'vitepress';

// The site is built from the Markdown in docs/ as it is: the same files are
// read on GitHub, so links stay relative (`design.md#json-output`) and anchors
// follow GitHub's rules. See docs/adr/0007-documentation-site.md.

const repo = 'https://github.com/masa-futa/scenario_patrol';
const site = 'https://masa-futa.github.io/scenario_patrol/';

/** Heading anchors as GitHub makes them, so links work on GitHub and here. */
function githubSlug(text: string): string {
  return text
    .trim()
    .toLowerCase()
    .replace(/[^\p{L}\p{M}\p{N}\p{Pc}\- ]/gu, '')
    .replace(/ /g, '-');
}

/**
 * Links that leave docs/ (`../README.md#secret-values`, `../example/`) point
 * to the file on GitHub, as they do when the Markdown is read there.
 */
function repositoryLinks(md: any) {
  md.core.ruler.push('repository_links', (state: any) => {
    const page: string = state.env.relativePath ?? '';
    for (const block of state.tokens) {
      for (const token of block.children ?? []) {
        if (token.type !== 'link_open') continue;
        const href: string = token.attrGet('href') ?? '';
        // Links to the generated reference pages, which are not in the
        // repository, are written as links to the site so that they work on
        // GitHub too. On the site they become links between pages again, so
        // the build checks them like any other.
        if (href.startsWith(site)) {
          const [path, hash] = href.slice(site.length).split('#');
          // The site's root (`…/scenario_patrol/`) and folders are index pages.
          const target = `${path === '' || path.endsWith('/') ? `${path}index` : path}.md`;
          const rel = posix.relative(posix.dirname(page), target);
          token.attrSet('href', `${rel}${hash ? `#${hash}` : ''}`);
          continue;
        }
        if (/^([a-z]+:|#|\/)/i.test(href)) continue;
        const [path, hash] = href.split('#');
        const target = posix.normalize(posix.join('docs', posix.dirname(page), path));
        if (target.startsWith('docs/')) continue;
        const kind = path.endsWith('/') || !posix.extname(path) ? 'tree' : 'blob';
        token.attrSet('href', `${repo}/${kind}/main/${target.replace(/\/$/, '')}${hash ? `#${hash}` : ''}`);
      }
    }
  });
}

// Pages without a Japanese translation are linked from the Japanese sidebar
// as they are, marked as English.
const englishOnly = '（英語）';

function sidebarEn(): DefaultTheme.SidebarItem[] {
  return [
    {
      text: 'Guide',
      items: [
        { text: 'Getting started', link: '/getting-started' },
        { text: 'Writing scenarios', link: '/writing-scenarios' },
        { text: 'Configuration', link: '/configuration' },
        { text: 'Upgrading', link: '/migration' },
        { text: 'AI agents and patrol_mcp', link: '/patrol-mcp' },
      ],
    },
    {
      text: 'Reference',
      items: [
        { text: 'Steps', link: '/reference/steps' },
        { text: 'CLI commands', link: '/reference/cli' },
      ],
    },
    {
      text: 'Design',
      items: [
        { text: 'Design document', link: '/design' },
        { text: 'Architecture decisions', link: '/adr/' },
      ],
    },
  ];
}

function sidebarJa(): DefaultTheme.SidebarItem[] {
  return [
    {
      text: 'ガイド',
      items: [
        { text: 'はじめに', link: '/ja/getting-started' },
        { text: 'シナリオの書き方', link: '/ja/writing-scenarios' },
        { text: `設定${englishOnly}`, link: '/configuration' },
        { text: 'バージョンを上げる（移行ガイド）', link: '/ja/migration' },
        { text: `AI エージェントと patrol_mcp${englishOnly}`, link: '/patrol-mcp' },
      ],
    },
    {
      text: 'リファレンス',
      items: [
        { text: 'ステップ一覧', link: '/ja/reference/steps' },
        { text: `CLI コマンド${englishOnly}`, link: '/reference/cli' },
      ],
    },
    {
      text: '設計',
      items: [
        { text: `設計書${englishOnly}`, link: '/design' },
        { text: `設計判断の記録（ADR）${englishOnly}`, link: '/adr/' },
      ],
    },
  ];
}

export default defineConfig({
  title: 'scenario_patrol',
  description: 'Write E2E test scenarios in YAML and generate Patrol tests from them.',
  base: '/scenario_patrol/',
  lastUpdated: true,
  // A broken link to another page fails the build; links to headings are
  // checked after the build by scripts/check-anchors.mjs.
  ignoreDeadLinks: false,
  rewrites: {
    'adr/README.md': 'adr/index.md',
  },
  markdown: {
    anchor: { slugify: githubSlug },
    config: (md) => {
      md.use(repositoryLinks);
    },
  },
  themeConfig: {
    logo: undefined,
    socialLinks: [{ icon: 'github', link: repo }],
    search: {
      provider: 'local',
      options: {
        // Japanese has no spaces between words, so the default tokenizer
        // makes a whole phrase one term and a word inside it is not found.
        // Intl.Segmenter splits Japanese into words and leaves English and
        // identifiers (`login_submit`, `scrollTo`) whole. The function runs
        // both when the index is built and in the browser, so it must not
        // use anything from this file.
        miniSearch: {
          options: {
            tokenize: (text: string) => {
              const words: string[] = [];
              const segmenter = new Intl.Segmenter('ja', { granularity: 'word' });
              for (const { segment, isWordLike } of segmenter.segment(text)) {
                if (isWordLike) words.push(segment);
              }
              return words;
            },
          },
        },
        locales: {
          ja: {
            translations: {
              button: { buttonText: '検索', buttonAriaLabel: '検索' },
              modal: {
                displayDetails: '詳しく表示',
                resetButtonTitle: '検索をクリア',
                backButtonTitle: '検索を閉じる',
                noResultsText: '見つかりませんでした',
                footer: { selectText: '選ぶ', navigateText: '移動', closeText: '閉じる' },
              },
            },
          },
        },
      },
    },
    // The pattern runs in the browser, so it cannot use `repo` from here.
    editLink: {
      pattern: ({ filePath }) =>
        filePath.startsWith('reference/') || filePath.startsWith('ja/reference/')
          ? 'https://github.com/masa-futa/scenario_patrol/blob/main/docs/.vitepress/scripts/reference.mjs'
          : `https://github.com/masa-futa/scenario_patrol/edit/main/docs/${filePath}`,
      text: 'Edit this page on GitHub',
    },
  },
  locales: {
    root: {
      label: 'English',
      lang: 'en',
      themeConfig: {
        nav: [
          { text: 'Guide', link: '/getting-started' },
          { text: 'Steps', link: '/reference/steps' },
          { text: 'Design', link: '/design' },
          { text: 'pub.dev', link: 'https://pub.dev/packages/scenario_patrol' },
        ],
        sidebar: sidebarEn(),
      },
    },
    ja: {
      label: '日本語',
      lang: 'ja',
      description: 'YAML で E2E テストのシナリオを書き、Patrol のテストを生成します。',
      themeConfig: {
        nav: [
          { text: 'ガイド', link: '/ja/getting-started' },
          { text: 'ステップ一覧', link: '/ja/reference/steps' },
          { text: `設計書${englishOnly}`, link: '/design' },
          { text: 'pub.dev', link: 'https://pub.dev/packages/scenario_patrol' },
        ],
        sidebar: sidebarJa(),
        outline: { label: 'このページの内容' },
        docFooter: { prev: '前のページ', next: '次のページ' },
        lastUpdated: { text: '最終更新' },
        editLink: {
          pattern: ({ filePath }) =>
            filePath.startsWith('ja/reference/')
              ? 'https://github.com/masa-futa/scenario_patrol/blob/main/docs/.vitepress/scripts/reference.mjs'
              : `https://github.com/masa-futa/scenario_patrol/edit/main/docs/${filePath}`,
          text: 'GitHub でこのページを直す',
        },
        returnToTopLabel: 'ページの先頭へ',
        sidebarMenuLabel: 'メニュー',
        darkModeSwitchLabel: '表示の明るさ',
        langMenuLabel: '言語',
      },
    },
  },
});
