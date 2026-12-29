// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
import { createServer } from 'node:http';
import { readdir, readFile, stat } from 'node:fs/promises';
import { extname, join, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright-core';
import { AxeBuilder } from '@axe-core/playwright';

const dist = resolve(fileURLToPath(new URL('../dist', import.meta.url)));
const base = '/talkover/';
// WCAG 2.2 A and AA; axe-core has no wcag22a tag, as no rule tests a new 2.2 A criterion.
const tags = ['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa', 'wcag22aa'];
// Each setting is a browser context of its own; Playwright's default window is 1280 by 720.
const settings = [
  ['light', {}],
  // Starlight's theme follows the system until someone picks one.
  ['dark', { colorScheme: 'dark' }],
  ['375 px', { viewport: { width: 375, height: 812 } }],
  // A 1280 by 720 window at 200 % zoom lays a page out as 640 by 360.
  ['200 % zoom', { viewport: { width: 640, height: 360 }, deviceScaleFactor: 2 }],
  ['reduced motion', { reducedMotion: 'reduce' }],
];
const types = {
  '.html': 'text/html; charset=utf-8',
  '.css': 'text/css',
  '.js': 'text/javascript',
  '.mjs': 'text/javascript',
  '.json': 'application/json',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.webp': 'image/webp',
  '.m4a': 'audio/mp4',
  '.woff2': 'font/woff2',
  '.wasm': 'application/wasm',
  '.xml': 'application/xml',
};

// Runs in the page: what axe does not look at, by the id under which it is reported.
function ownChecks() {
  const tables = [...document.querySelectorAll('.sl-markdown-content table')];
  const headings = [...document.querySelectorAll('h1, h2, h3, h4, h5, h6')];
  const level = (heading) => Number(heading.tagName[1]);
  // What a link's ::before and ::after draw without text: a line, or a filled shape in another colour than the page.
  const sign = (link) =>
    ['::before', '::after'].some((part) => {
      const style = getComputedStyle(link, part);
      if (['none', 'normal'].includes(style.content)) return false;
      const line = style.borderInlineStartStyle !== 'none' && parseFloat(style.borderInlineStartWidth) > 0;
      const page = getComputedStyle(document.body).backgroundColor;
      return line || !['rgba(0, 0, 0, 0)', page].includes(style.backgroundColor);
    });
  return {
    // The first cell of a row names it, and an empty one names nothing.
    'table-row-name': tables.flatMap((table) => [
      ...[...table.tBodies].flatMap((body) => [...body.rows]).filter((row) => !row.cells[0]?.matches('th[scope="row"]')),
      ...[...table.rows].filter((row) => !row.cells[0]?.textContent.trim()),
    ]).map((row) => [...row.cells].map((cell) => cell.textContent.trim() || '(empty)').join(' | ').slice(0, 80)),
    // A heading one level under the one above the cards, and not in the wrapper that gives a heading a link button.
    'card-title': [...document.querySelectorAll('.card > :first-child')]
      .filter((title) => {
        const above = headings.findLast((h) => !h.closest('.card') && h.compareDocumentPosition(title) & Node.DOCUMENT_POSITION_FOLLOWING);
        return !headings.includes(title) || !above || level(title) !== level(above) + 1;
      })
      .map((title) => title.textContent.trim()),
    // Exactly one link of the table of contents that this window shows has the sign, and it is the current one.
    'toc-colour-alone': [...document.querySelectorAll('starlight-toc, mobile-starlight-toc')]
      .filter((toc) => toc.querySelector('nav').getClientRects().length)
      .filter((toc) => {
        const signed = [...toc.querySelectorAll('a')].filter(sign);
        return signed.length !== 1 || !signed[0].matches('[data-current="true"]');
      })
      .map((toc) => toc.localName),
  };
}
const ownHelp = {
  'table-row-name': 'The first cell of a row is no <th scope="row">, or is empty, so a screen reader cannot say the row',
  'card-title': 'The title of a card looks like a heading and is none, or not one level under the heading above it',
  'toc-colour-alone': 'Only the colour shows the current part in the table of contents',
};

let server;
let browser;

async function stop() {
  await browser?.close().catch(() => {});
  server?.closeAllConnections();
  server?.close();
}

async function send(response, file, status = 200) {
  const body = await readFile(file);
  response.writeHead(status, { 'content-type': types[extname(file)] ?? 'application/octet-stream' });
  response.end(body);
}

async function handle(request, response) {
  const path = decodeURIComponent(new URL(request.url, 'http://localhost').pathname);
  let file = path.startsWith(base) ? join(dist, path.slice(base.length)) : null;
  if (file && file !== dist && !file.startsWith(dist + sep)) file = null;
  if (file && (await stat(file).catch(() => null))?.isDirectory()) file = join(file, 'index.html');
  try {
    await send(response, file ?? join(dist, '404.html'), file ? 200 : 404);
  } catch {
    await send(response, join(dist, '404.html'), 404).catch(() => response.writeHead(404).end());
  }
}

async function main() {
  if (!(await stat(join(dist, 'index.html')).catch(() => null))) {
    console.error('No built site in dist/. Run `npm run build` first.');
    return 1;
  }
  const pages = (await readdir(dist, { recursive: true }))
    .filter((file) => file.endsWith('.html'))
    .map((file) => file.split(sep).join('/').replace(/(^|\/)index\.html$/, '$1'))
    .sort();

  server = createServer((request, response) => {
    handle(request, response).catch(() => response.writeHead(500).end());
  });
  await new Promise((done) => server.listen(0, '127.0.0.1', done));
  const origin = `http://127.0.0.1:${server.address().port}`;
  browser = await chromium.launch({ channel: 'chrome' });

  let total = 0;
  let reviews = 0;
  for (const [setting, options] of settings) {
    const context = await browser.newContext(options);
    for (const page of pages) {
      const tab = await context.newPage();
      const failed = [];
      tab.on('response', (r) => r.status() >= 400 && failed.push(`HTTP ${r.status()} ${r.url()}`));
      tab.on('requestfailed', (r) => failed.push(`${r.failure()?.errorText} ${r.url()}`));
      // analyze() has no time limit of its own: a page that keeps the browser busy would hang the run.
      const timer = setTimeout(() => tab.close(), 30_000);
      let violations;
      let incomplete = [];
      let sideways = false;
      let tocAriaCurrent = 0;
      let own = {};
      try {
        await tab.goto(origin + base + page);
        // Lazy images far down a page are never fetched, so a missing one would not count as failed.
        await tab.evaluate(() => Promise.all([...document.images].map((img) => ((img.loading = 'eager'), img.decode().catch(() => {})))));
        // With preload="none" the browser never fetches an audio file, so a wrong path would pass too.
        // Of a srcset the browser fetches only the picture for its own screen, so a missing 2x would pass too.
        const files = await tab.evaluate(() => [
          ...[...document.querySelectorAll('audio[src], audio source[src]')].map((a) => a.src),
          ...[...document.querySelectorAll('img[srcset], source[srcset]')].flatMap((e) =>
            e.srcset.split(',').map((candidate) => new URL(candidate.trim().split(/\s+/)[0], location.href).href),
          ),
        ]);
        for (const src of new Set(files)) {
          const answer = await tab.request.get(src);
          if (!answer.ok()) failed.push(`HTTP ${answer.status()} ${src}`);
        }
        // axe does not look at reflow (WCAG 1.4.10): a code block or table may scroll on its own, the page may not.
        sideways = await tab.evaluate(() => document.documentElement.scrollWidth > document.documentElement.clientWidth);
        ({ violations, incomplete } = await new AxeBuilder({ page: tab }).withTags(tags).analyze());
        // A new Starlight could undo the rename in astro.config.mjs; the table of contents has set its current link by now.
        tocAriaCurrent = await tab.evaluate(() => document.querySelectorAll(':is(starlight-toc, mobile-starlight-toc) [aria-current]').length);
        own = await tab.evaluate(ownChecks);
        await tab.emulateMedia({ forcedColors: 'active' });
        const forced = await tab.evaluate(ownChecks);
        own['toc-colour-alone'].push(...forced['toc-colour-alone'].map((toc) => `${toc}, in forced colours`));
      } catch (error) {
        violations = [{ id: 'not-checked', impact: 'critical', help: error.message.split('\n')[0], nodes: [] }];
      }
      clearTimeout(timer);
      if (failed.length) {
        violations.push({ id: 'request-failed', impact: 'critical', help: 'A file of the page did not load', nodes: failed.map((url) => ({ target: [url] })) });
      }
      if (sideways) violations.push({ id: 'scrolls-sideways', impact: 'serious', help: 'The page is wider than the window', nodes: [] });
      if (tocAriaCurrent) {
        violations.push({ id: 'toc-aria-current', impact: 'serious', help: 'The table of contents moves aria-current, and VoiceOver says "Current item"', nodes: [] });
      }
      for (const [id, found] of Object.entries(own)) {
        if (found.length) violations.push({ id, impact: 'serious', help: ownHelp[id], nodes: found.map((what) => ({ target: [what] })) });
      }
      await tab.close();
      total += violations.length;
      reviews += incomplete.length;
      console.log(`${setting}  ${base}${page}  ${violations.length} violations, ${incomplete.length} for a person to review`);
      for (const violation of violations) {
        console.log(`  ${violation.id} (${violation.impact}): ${violation.help}`);
        for (const node of violation.nodes) console.log(`    ${node.target.join(' ')}`);
      }
      for (const review of incomplete) {
        console.log(`  to review, ${review.id}: ${review.help}`);
        for (const node of review.nodes) console.log(`    ${node.target.join(' ')}`);
      }
    }
    await context.close();
  }
  const names = settings.map(([setting]) => setting).join(', ');
  console.log(`${pages.length} pages in ${settings.length} settings (${names}), ${total} violations, ${reviews} for a person to review (axe tags: ${tags.join(', ')})`);
  return total ? 1 : 0;
}

let code = 1;
try {
  code = await main();
} catch (error) {
  console.error(error);
} finally {
  await stop();
}
process.exitCode = code;
