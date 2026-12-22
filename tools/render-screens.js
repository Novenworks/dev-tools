// Turns the recording from Capture-Screens.ps1 into images for the docs.
// It also updates the screens in website/index.html.
// Usage: node tools/render-screens.js screens.json docs/screenshots   (needs Playwright)
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const [input, output] = process.argv.slice(2);
const recording = JSON.parse(fs.readFileSync(input, 'utf8').replace(/^\uFEFF/, ''));

// Windows Terminal's default colors ("Campbell").
const colors = {
  Black: '#0C0C0C', DarkBlue: '#0037DA', DarkGreen: '#13A10E', DarkCyan: '#3A96DD', DarkRed: '#C50F1F',
  DarkMagenta: '#881798', DarkYellow: '#C19C00', Gray: '#CCCCCC', DarkGray: '#767676', Blue: '#3B78FF',
  Green: '#16C60C', Cyan: '#61D6D6', Red: '#E74856', Magenta: '#B4009E', Yellow: '#F9F1A5', White: '#F2F2F2',
};
// Windows PowerShell 5.1 wraps arrays as { value, Count }.
const list = (value) => (value && value.value ? value.value : Array.isArray(value) ? value : [value]);
const escape = (text) => text.replace(/&/g, '&amp;').replace(/</g, '&lt;');

// Screens stop at the first question, which is what a person sees while they decide.
const pictures = [
  { name: 'home', until: /^Choose an option/ },
  { name: 'doctor', rows: 46 },
  { name: 'configure', until: /^GitHub Owners: / },
  { name: 'sync', until: /^Choose an option/ },
  { name: 'status', until: /^Choose an option/ },
  { name: 'open', until: /^Search: /, extra: 11 },
  { name: 'settings', until: /^Choose an option/ },
  { name: 'publish', rows: 23 },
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

// The website shows the same screens as text, without the header that every screen repeats.
const onWebsite = [
  { name: 'status', from: /^ +Repositories +\d/, until: /^Choose an option/ },
  { name: 'start', until: /^Run it/ },
  { name: 'publish', from: /^Publish:/, until: /^Commit / },
  { name: 'open', from: /^Open Project/, until: /^Project number/ },
  { name: 'doctor', from: /^Development Environment/, until: /^Optional$/, before: true },
];
const classes = { Cyan: 'c', Yellow: 'y', Green: 'n', White: 'w', DarkGray: 'g' };

function updateWebsite() {
  const file = path.join(__dirname, '..', 'website', 'index.html');
  const screens = onWebsite.map((screen, index) => {
    let rows = rowsOf(screen.name);
    const textOf = (row) => row.map((part) => part.t).join('');
    const start = screen.from ? rows.findIndex((row) => screen.from.test(textOf(row))) : 0;
    const end = rows.findIndex((row, at) => at > start && screen.until.test(textOf(row)));
    if (start < 0 || end < 0) throw new Error(`The recording of "${screen.name}" changed. Update onWebsite.`);
    rows = rows.slice(start, screen.before ? end - 1 : end + 1);
    while (!textOf(rows[0]).trim()) rows.shift();
    const text = rows.map((row) => row.map((part) => (part.t.trim() && classes[part.c] ? `<span class="${classes[part.c]}">${escape(part.t)}</span>` : escape(part.t))).join('').trimEnd()).join('\n');
    return `<pre role="tabpanel" id="s-${screen.name}" aria-labelledby="t-${screen.name}" tabindex="0"${index ? ' hidden' : ''}>${text}</pre>`;
  });
  const html = fs.readFileSync(file, 'utf8');
  fs.writeFileSync(file, html.replace(/<!-- screens:start -->[^]*<!-- screens:end -->/, () => `<!-- screens:start -->\n${screens.join('\n')}\n<!-- screens:end -->`));
}

(async () => {
  updateWebsite();
  fs.mkdirSync(output, { recursive: true });
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1000, height: 800 }, deviceScaleFactor: 2 });
  for (const picture of pictures) {
    let rows = rowsOf(picture.name);
    if (picture.until) {
      const end = rows.findIndex((row) => picture.until.test(row.map((part) => part.t).join('')));
      if (end >= 0) rows = rows.slice(0, end + 1 + (picture.extra || 0));
    }
    if (picture.rows) rows = rows.slice(0, picture.rows);
    const html = rows.map((row) => row.map((part) => `<span style="color:${colors[part.c] || colors.Gray}">${escape(part.t)}</span>`).join('') || ' ').join('\n');
    await page.setContent(`<body style="margin:0;background:#0C0C0C"><pre style="display:inline-block;box-sizing:border-box;min-width:760px;margin:0;padding:24px 28px;background:#0C0C0C;font:15px/1.35 'Cascadia Mono',Consolas,'DejaVu Sans Mono',monospace">${html}</pre>`);
    await page.locator('pre').screenshot({ path: path.join(output, `${picture.name}.png`) });
  }
  await browser.close();
})();
