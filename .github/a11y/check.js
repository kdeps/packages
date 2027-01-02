// Opens the web interface of each package in light and dark mode, with a stand-in
// for its API, and checks each state against WCAG 2.1 A and AA with axe-core.
//
//   node check.js <repository> [part of a path]
'use strict';
const fs = require('fs');
const http = require('http');
const path = require('path');
const { chromium } = require('playwright');

const axe = fs.readFileSync(require.resolve('axe-core/axe.min.js'), 'utf8');
const root = path.resolve(process.argv[2] || '.');
const only = process.argv[3] || '';
const TYPES = { '.html': 'text/html', '.json': 'application/json', '.js': 'text/javascript', '.css': 'text/css' };
// One value of each kind that the page can show.
const ANSWER = {
  success: true,
  data: { status: 'ready', urgency: 'emergency', level: 'medium', channel: 'routine', count: 3, note: 'A longer text. '.repeat(8),
    reply: '# Title\n\nText with `code` and [a link](https://kdeps.com).\n\n| a | b |\n|---|---|\n| 1 | 2 |',
    items: Array.from({ length: 30 }, (_, i) => ({ id: i, name: 'Item ' + i, status: 'done' })) }
};

function pages(dir) {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap(e => {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) return e.name === 'node_modules' ? [] : pages(p);
    return e.name === 'index.html' && path.basename(dir) === 'public' ? [dir] : [];
  });
}

function serve(dir) {
  const server = http.createServer((req, res) => {
    const url = new URL(req.url, 'http://x').pathname;
    const file = path.join(dir, url === '/' ? 'index.html' : path.normalize(url));
    if (url === '/health' || url.startsWith('/api/')) {
      res.writeHead(200, { 'content-type': 'application/json' }).end(JSON.stringify(ANSWER));
    } else if (fs.existsSync(file)) {
      res.writeHead(200, { 'content-type': TYPES[path.extname(file)] || 'application/octet-stream' }).end(fs.readFileSync(file));
    } else res.writeHead(404).end();
  });
  return new Promise(done => server.listen(0, '127.0.0.1', () => done(server)));
}

(async () => {
  const dirs = ['workflows', 'agencies', 'components'].flatMap(d => pages(path.join(root, d))).filter(d => d.includes(only));
  if (!dirs.length) throw new Error('no public/index.html found in ' + root);
  const browser = await chromium.launch();
  let bad = 0, states = 0;
  const checkPage = async dir => {
    const server = await serve(dir), url = `http://127.0.0.1:${server.address().port}/`;
    const shared = fs.existsSync(path.join(dir, 'app.json')); // the page that most packages share
    for (const colorScheme of ['light', 'dark']) {
      const context = await browser.newContext({ colorScheme });
      const page = await context.newPage();
      const check = async state => {
        states++;
        await page.evaluate(axe);
        const { violations } = await page.evaluate(() => window.axe.run({ runOnly: ['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa'] }));
        for (const v of violations) {
          bad++;
          const where = v.nodes.slice(0, 3).map(n => '\n    ' + n.html.slice(0, 120) + '\n      ' + n.failureSummary.split('\n')[1].trim()).join('');
          console.log(`::error::${path.relative(root, dir)} (${colorScheme}, ${state}): ${v.id}: ${v.help}${where}`);
        }
      };
      await page.goto(url, { waitUntil: 'networkidle' });
      await check(shared ? 'token dialog' : 'start');
      if (shared) {
        await page.evaluate(() => localStorage.setItem('kdeps-api-token', 'x'));
        await page.reload({ waitUntil: 'networkidle' });
        await check('form');
        // The result of a run, and that it is said to a screen reader.
        await page.evaluate(() => document.querySelectorAll('#formCard [aria-required]').forEach(n => {
          if (!n.value && n.type !== 'file') n.value = n.classList.contains('code') ? '[]' : n.type === 'number' ? '1' : 'x';
        }));
        await page.click('#runBtn');
        await page.waitForFunction(() => /ready|required|failed/.test(document.getElementById('live').textContent), null, { timeout: 5000 });
        await check('result');
      }
      await context.close();
    }
    server.close();
  };
  const queue = [...dirs];
  await Promise.all(Array.from({ length: 4 }, async () => { while (queue.length) await checkPage(queue.shift()); }));
  await browser.close();
  console.log(`${dirs.length} pages, ${states} states, ${bad} problems`);
  process.exit(bad ? 1 : 0);
})().catch(err => { console.error(err); process.exit(1); });
