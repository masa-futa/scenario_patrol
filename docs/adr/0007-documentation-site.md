# 0007. The documentation site is built with VitePress from docs/

- Status: Accepted
- Date: 2026-12-08

## Context

1.0 needs a documentation site with the guide, a step reference and the design, and Japanese guides ([#56](https://github.com/masa-futa/scenario_patrol/issues/56), "Publishing to pub.dev" in the [design document](../design.md#publishing-to-pubdev)). Many of the people who write scenarios are not engineers, and many of them read Japanese first.

What the site needs:

- Built from the Markdown already in `docs/`, which is also read on GitHub and linked from pub.dev, without a second copy to keep in step
- Pages in English and Japanese, with English as the source and untranslated pages still reachable from the Japanese side
- Search that works for Japanese, which has no spaces between words
- A step reference that cannot drift from the generator
- A build that fails on broken links, and little tooling in a repository that is otherwise Dart

Facts as of 2026-12-08:

- Material for MkDocs is in maintenance mode: its team moved to Zensical in November 2025 and promised only critical fixes for a limited time. Its i18n needs a third-party plugin (mkdocs-static-i18n), and Zensical does not run MkDocs plugins yet
- VitePress 1.6.4 is the stable release (2.0 is in alpha). It has locales, a local search (MiniSearch) and a dead-link check built in, and needs only Node.js
- Docusaurus also has i18n and works, but it reads MDX, where `{`, `<` and similar characters in the existing Markdown would need escaping, and it brings React and a larger configuration

## Decision

- Build the site with VitePress 1.6, pinned, from `docs/` as its source folder. `docs/package.json` and `docs/.vitepress/` hold the tooling; nothing else in the repository depends on Node.js
- The English pages are the source. Japanese translations live under `docs/ja/` with the same file names. The Japanese menu links pages without a translation as they are, marked （英語）; `docs/ja/index.md` lists which pages are translated
- Headings get GitHub's anchors, and links that leave `docs/` (`../README.md#secret-values`) point to the file on GitHub, so the same Markdown works on GitHub and on the site
- Search splits text into words with `Intl.Segmenter`, so a Japanese word inside a sentence is found
- The step reference (`reference/steps.md`, in English and Japanese) and the CLI reference (`reference/cli.md`) are generated on every build from the generator in this repository: `steps --format json` and the JSON Schema it writes, with messages in each language, and every command's `--help`. They are not committed
- The build fails on a link to a missing page (VitePress) or a missing heading (`scripts/check-anchors.mjs`). External links are not checked, so that the build does not depend on other sites
- A GitHub Actions workflow builds the site on pull requests that touch it and deploys it to GitHub Pages from `main`, at https://masa-futa.github.io/scenario_patrol/

## Consequences

- The site needs Flutter in CI as well as Node.js: the reference is generated from the workspace, where the generator finds the resolved patrol package and lists its `platform:` methods. The `platform:` table shows the patrol version the site was built with
- Key descriptions that the JSON Schema does not have yet (`visibleTimeout`, `distance`, ...) come from a small table in `scripts/reference.mjs`. Adding descriptions to the schema itself would help the editor too, and would make that table unnecessary
- Translations can fall behind the English pages. Each translated page says that the English page wins
- A heading renamed in English breaks links to it from other pages, which the build now reports instead of shipping

## Alternatives considered

- **Material for MkDocs**: the most common choice for this kind of site, and good Japanese search through its own tokenizer. Rejected because it is in maintenance mode and its i18n relies on a plugin that its successor does not run
- **Zensical**: the successor of Material for MkDocs, but still young, and without the plugins that i18n needs
- **Docusaurus**: works, but MDX would make us change the Markdown in `docs/` for the site, and it is more tooling than the site needs
- **Committing the generated reference**: readable on GitHub, but it needs a check that it is up to date, and the `platform:` table changes with every patrol release. Generating it at build time keeps it in step with no extra check
- **Writing the reference by hand from the design document**: it drifts, which is what the step catalog already prevents for the editor and `steps`
