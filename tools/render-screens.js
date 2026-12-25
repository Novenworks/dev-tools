// Turns the recording from Capture-Screens.ps1 into images for the docs.
// It also updates the screens in website/index.html, and checks the sentences there that quote a screen.
// Usage: node tools/render-screens.js screens.json docs/screenshots   (needs Playwright)
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const [input, output] = process.argv.slice(2);
const recording = JSON.parse(fs.readFileSync(input, 'utf8').replace(/^\uFEFF/, ''));

// The colors of the website, which come from the classic Windows PowerShell window.
const colors = { DarkGray: '#b9c6dd', Cyan: '#7de8f0', Yellow: '#ffee3d', DarkYellow: '#ffee3d', Green: '#8fe39a', Red: '#ffb3ad', White: '#ffffff' };
const plain = '#eeedf0';
// Windows PowerShell 5.1 wraps arrays as { value, Count }.
const list = (value) => (value && value.value ? value.value : Array.isArray(value) ? value : [value]);
const escape = (text) => text.replace(/&/g, '&amp;').replace(/</g, '&lt;');

// Each picture shows the part that matters: from one line until another. "before" leaves the last line out.
const pictures = [
  { name: 'pull', screen: 'loop', command: 'Get-ChildItem -Directory | ForEach-Object { git -C $_.FullName pull }' },
  { name: 'sync', command: 'dev sync', from: /^ +Checking \d/, until: /^Sync Summary/, before: true },
  { name: 'status', command: 'dev status', from: /^ +Repositories +\d/, until: /^View$/, before: true },
  { name: 'backup', command: 'dev backup', from: /^Repositories$/, last: true, until: /^Create backup/ },
  { name: 'repair', command: 'dev repos', from: /^Broken Upstream/, until: /is still on disk/, website: { from: /^ +Safety checks/, until: /^ +main now tracks/ } },
  { name: 'start', command: 'dev start storefront', until: /^Run it/ },
  { name: 'publish', command: 'dev publish client-portal', from: /^Publish:/, until: /^Commit / },
  { name: 'summary', command: 'dev summary docs-site', from: /^Summary:/ },
  { name: 'open', command: 'dev open', from: /^Open Project/, until: /^Project number/ },
  { name: 'home', command: 'dev', from: /^System Status/, until: /^Type a number/ },
  { name: 'doctor', command: 'dev doctor', from: /^Required$/, until: /^Optional$/, before: true },
  { name: 'configure', command: 'dev configure', from: /^Setup Wizard/, until: /^GitHub Owners: ?$/ },
  { name: 'settings', command: 'dev settings', from: /^Settings$/, until: /^Choose an option/ },
];
function rowsOf(name) {
  return list(recording.screens[name]).map(list).map((parts) => {
    // A progress line is redrawn in place with a carriage return. Show what remains.
    const row = [];
    for (const part of parts) {
      const pieces = part.t.split('\r');
      if (pieces.length > 1) row.length = 0;
      row.push({ t: pieces[pieces.length - 1], c: part.c });
    }
    return row;
  });
}

const textOf = (row) => row.map((part) => part.t).join('');

function cut(picture) {
  let rows = rowsOf(picture.screen || picture.name);
  const starts = rows.map((row, at) => (!picture.from || picture.from.test(textOf(row)) ? at : -1)).filter((at) => at >= 0);
  const start = picture.last ? starts[starts.length - 1] : starts[0];
  const end = picture.until ? rows.findIndex((row, at) => at > start && picture.until.test(textOf(row))) : rows.length;
  if (start === undefined || end < 0) throw new Error(`The recording of "${picture.name}" changed. Update "pictures".`);
  rows = rows.slice(start, picture.before ? end : end + 1);
  while (!textOf(rows[0]).trim()) rows.shift();
  while (!textOf(rows[rows.length - 1]).trim()) rows.pop();
  return rows;
}

// The website shows some of the same screens as text.
const classes = { Cyan: 'c', Yellow: 'y', Green: 'n', White: 'w', DarkGray: 'g' };

function updateWebsite() {
  const file = path.join(__dirname, '..', 'website', 'index.html');
  let html = fs.readFileSync(file, 'utf8');
  html = html.replace(/(<!-- screen:([a-z]+) --><pre[^>]*>)[^]*?(<\/pre>)/g, (all, open, name, close) => {
    const picture = pictures.find((one) => one.name === name);
    const rows = cut({ ...picture, ...picture.website });
    return open + rows.map((row) => row.map((part) => (part.t.trim() && classes[part.c] ? `<span class="${classes[part.c]}">${escape(part.t)}</span>` : escape(part.t))).join('').trimEnd()).join('\n') + close;
  });
  // Sentences that quote a screen carry data-screen. They must still be true.
  for (const [, name, quote] of html.matchAll(/data-screen="([a-z]+)">([^<]+)</g)) {
    const words = rowsOf(name).map(textOf).join(' ').replace(/\s+/g, ' ');
    if (!words.includes(quote.replace(/&nbsp;/g, ' '))) throw new Error(`The website quotes "${quote}", which "${name}" does not print.`);
  }
  fs.writeFileSync(file, html);
}

(async () => {
  updateWebsite();
  fs.mkdirSync(output, { recursive: true });
  const font = fs.readFileSync(path.join(__dirname, '..', 'website', 'fonts', 'mono.woff2')).toString('base64');
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1200, height: 900 }, deviceScaleFactor: 2 });
  for (const picture of pictures) {
    const text = cut(picture).map((row) => row.map((part) => `<span style="color:${colors[part.c] || plain}">${escape(part.t)}</span>`).join('').trimEnd() || ' ').join('\n');
    await page.setContent(`<style>
      @font-face { font-family: Cascadia; src: url(data:font/woff2;base64,${font}); font-weight: 400 600; }
      body { margin: 0; background: none; }
      .window { display: inline-block; box-sizing: border-box; width: 860px; overflow: hidden; border: 1px solid #3a5684; border-radius: 8px; background: #012456; }
      .bar { display: flex; align-items: center; height: 38px; padding-left: 16px; background: #001a40; color: #b9c6dd; font: 13px Cascadia, monospace; }
      .bar i { width: 11px; height: 11px; box-sizing: border-box; margin-right: 24px; }
      .bar .min { margin-left: auto; border-bottom: 1px solid; transform: translateY(-5px); } .bar .max { border: 1px solid; }
      .bar .close { background: linear-gradient(45deg, transparent 46%, currentColor 46% 54%, transparent 54%), linear-gradient(-45deg, transparent 46%, currentColor 46% 54%, transparent 54%); }
      pre { margin: 0; padding: 20px 24px 24px; color: ${plain}; font: 15px/1.5 Cascadia, 'DejaVu Sans Mono', monospace; font-feature-settings: 'calt' 0; }
      pre b { font-weight: 400; color: #fff; }
    </style><div class="window"><div class="bar">Windows PowerShell<i class="min"></i><i class="max"></i><i class="close"></i></div><pre><b>PS C:\\Projects&gt; ${escape(picture.command)}</b>\n\n${text}</pre></div>`);
    await page.evaluate(() => document.fonts.load('15px Cascadia'));
    await page.locator('.window').screenshot({ path: path.join(output, `${picture.name}.png`), omitBackground: true });
  }
  await browser.close();
})();
