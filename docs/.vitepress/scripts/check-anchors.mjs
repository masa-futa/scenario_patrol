// Checks the links to headings in the built site (`design.md#json-output`).
// VitePress fails the build on a link to a missing page, but not on a link
// to a missing heading of a page that exists, so this script does that part.
// External links are not checked.

import { readdirSync, readFileSync } from 'node:fs';
import { join, posix, relative, resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const dist = resolve(dirname(fileURLToPath(import.meta.url)), '../dist');
const base = '/scenario_patrol/';

function htmlFiles(dir) {
  return readdirSync(dir, { withFileTypes: true }).flatMap((e) => {
    const path = join(dir, e.name);
    if (e.isDirectory()) return e.name === 'assets' ? [] : htmlFiles(path);
    return e.name.endsWith('.html') ? [path] : [];
  });
}

const pages = new Map();
for (const file of htmlFiles(dist)) {
  const html = readFileSync(file, 'utf8');
  const ids = new Set([...html.matchAll(/\sid="([^"]+)"/g)].map((m) => decodeEntities(m[1])));
  const page = relative(dist, file).split('\\').join('/');
  pages.set(page, { html, ids });
}

function decodeEntities(s) {
  return s
    .replaceAll('&amp;', '&')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>');
}

/** The built file a link leads to, or null for links this script skips. */
function target(from, path) {
  let p;
  if (path === '') p = from;
  else if (path.startsWith(base)) p = path.slice(base.length);
  else if (path.startsWith('/')) return null;
  else p = posix.normalize(posix.join(posix.dirname(from), path));
  if (p === '' || p.endsWith('/')) p += 'index.html';
  else if (!p.endsWith('.html')) p += '.html';
  return p;
}

const broken = [];
for (const [page, { html }] of pages) {
  // Only the page's own content, not the navigation that every page shares.
  const main = html.match(/<main[\s\S]*<\/main>/)?.[0] ?? '';
  for (const m of main.matchAll(/<a\s[^>]*href="([^"]+)"/g)) {
    const href = decodeEntities(m[1]);
    if (/^[a-z]+:/i.test(href) || !href.includes('#')) continue;
    const [path, hash] = href.split('#');
    if (hash === '') continue;
    const file = target(page, path);
    if (file === null) continue;
    const linked = pages.get(file);
    if (!linked) broken.push(`${page}: ${href} (no page ${file})`);
    else if (!linked.ids.has(decodeURIComponent(hash))) broken.push(`${page}: ${href} (no heading #${hash})`);
  }
}

if (broken.length > 0) {
  console.error(`${broken.length} broken link(s) to headings:`);
  for (const b of broken) console.error(`  ${b}`);
  process.exit(1);
}
console.log(`Checked links to headings in ${pages.size} pages.`);
