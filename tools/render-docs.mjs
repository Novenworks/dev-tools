// Writes the documentation, changelog, and roadmap pages of the website from the Markdown files.
// Usage: node tools/render-docs.mjs            writes website/docs, changelog.html, roadmap.html, and the sitemap
//        node tools/render-docs.mjs --check    fails when a page is out of date
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..');
const site = 'https://devtools-by-novenworks.vercel.app';
const source = 'https://github.com/Novenworks/dev-tools/blob/main/';
const read = (file) => fs.readFileSync(path.join(root, file), 'utf8').replace(/\r\n/g, '\n');

const pages = [
  { file: 'docs/getting-started.md', url: '/docs', name: 'Get started', about: 'Install DevTools on Windows, set it up, and run your first sync.' },
  { file: 'docs/everyday.md', url: '/docs/everyday', name: 'Everyday use', about: 'Catch up, switch computers, clean up after a merged pull request, return to an old project, and publish.' },
  { file: 'docs/installation.md', url: '/docs/installation', name: 'Installation', about: 'Install DevTools on Windows, macOS, or Linux, update it, and remove it.' },
  { file: 'docs/commands.md', url: '/docs/commands', name: 'Commands', about: 'Every DevTools command, what it changes, and what it never does.' },
  { file: 'docs/configuration.md', url: '/docs/configuration', name: 'Configuration', about: 'Settings, project profiles, workspaces, and where DevTools stores them.' },
  { file: 'docs/plugins.md', url: '/docs/plugins', name: 'Plugins', about: 'Add your own commands to DevTools.' },
  { file: 'docs/deployments.md', url: '/docs/deployments', name: 'Deployments', about: 'Check which repositories are on Vercel, and add the ones that are missing.' },
  { file: 'docs/troubleshooting.md', url: '/docs/troubleshooting', name: 'Troubleshooting', about: 'Fixes for the common problems with DevTools.' },
  { file: 'docs/faq.md', url: '/docs/faq', name: 'Questions', about: 'Who DevTools is for, what it costs, and whether it is safe.' },
  { file: 'SECURITY.md', url: '/docs/security', name: 'Security', about: 'What DevTools can reach, what it protects, and how to report a problem.' },
  { file: 'CHANGELOG.md', url: '/changelog', name: 'Changelog', about: 'What changed in each version of DevTools.', kind: 'changelog' },
  { file: 'docs/roadmap.md', url: '/roadmap', name: 'Roadmap', about: 'What DevTools works on now, what may come next, and what is not planned.', kind: 'roadmap' },
];
const guides = pages.filter((page) => !page.kind);
const target = (page) => (page.url === '/docs' ? 'docs/index.html' : `${page.url.slice(1)}.html`);

const outputs = new Map();
const escape = (text) => text.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
// The same addresses that GitHub gives to headings.
const slug = (text) => text.toLowerCase().replace(/<[^>]+>|&[a-z]+;/g, '').replace(/[^\p{L}\p{N}\s_-]/gu, '').trim().replace(/\s/g, '-');

function linkTo(href, file) {
  if (/^(https?:|mailto:)/.test(href)) return href;
  const [name, anchor] = href.split('#');
  const found = name ? path.posix.normalize(path.posix.join(path.posix.dirname(file), name)) : file;
  const page = pages.find((one) => one.file === found);
  if (page) return (name ? page.url : '') + (anchor ? `#${anchor}` : '');
  if (!fs.existsSync(path.join(root, found))) throw new Error(`${file} links to ${href}, which does not exist.`);
  return source + found + (anchor ? `#${anchor}` : '');
}

function picture(alt, href, file) {
  const from = path.posix.normalize(path.posix.join(path.posix.dirname(file), href));
  const data = fs.readFileSync(path.join(root, from));
  const to = `docs/screens/${path.basename(from)}`;
  outputs.set(to, data);
  // Images are drawn at twice their size.
  return `<span class="shot" tabindex="0" role="group" aria-label="Screenshot"><img src="/${to}" alt="${escape(alt)}" width="${data.readUInt32BE(16) / 2}" height="${data.readUInt32BE(20) / 2}" loading="lazy" decoding="async"></span>`;
}

function inline(text, file) {
  const kept = [];
  const keep = (html) => `\u0000${kept.push(html) - 1}\u0000`;
  text = text.replace(/(`+)(.+?)\1/g, (all, ticks, code) => keep(`<code>${escape(code.trim())}</code>`));
  text = text.replace(/<(https?:[^>]+)>/g, (all, url) => keep(`<a href="${escape(url)}">${escape(url)}</a>`));
  text = escape(text);
  text = text.replace(/!\[([^\]]*)\]\(([^)]+)\)/g, (all, alt, href) => keep(picture(alt.replace(/&quot;/g, '"').replace(/&amp;/g, '&'), href, file)));
  text = text.replace(/\[([^\]]+)\]\(([^)]+)\)/g, (all, label, href) => `<a href="${linkTo(href, file)}">${label}</a>`);
  text = text.replace(/\*\*(.+?)\*\*/g, '<strong>$1</strong>').replace(/(^|[^*\w])\*([^*]+)\*(?!\w)/g, '$1<em>$2</em>');
  text = text.replace(/ {2,}\n/g, '<br>\n');
  while (/\u0000/.test(text)) text = text.replace(/\u0000(\d+)\u0000/g, (all, at) => kept[at]);
  return text;
}

const listItem = /^(\s*)([-*]|\d+\.) +(.*)$/;

function blocks(lines, file, headings) {
  const html = [];
  let at = 0;
  const paragraph = [];
  const flush = () => { if (paragraph.length) html.push(`<p>${inline(paragraph.splice(0).join('\n'), file)}</p>`); };

  while (at < lines.length) {
    const line = lines[at];
    const fence = line.match(/^```(\w*)/);
    const heading = line.match(/^(#{1,6}) +(.*)$/);

    if (fence) {
      flush();
      const code = [];
      while (++at < lines.length && !/^```/.test(lines[at])) code.push(lines[at]);
      at++;
      // An option such as -File never breaks after its hyphen.
      const text = escape(code.join('\n')).replace(/(^|\s)(--?[A-Za-z][\w-]*)/g, '$1<span>$2</span>');
      html.push(`<pre tabindex="0"><code>${text}</code></pre>`);
    } else if (heading) {
      flush();
      const level = heading[1].length;
      const label = inline(heading[2], file);
      let id = slug(label);
      const same = headings.filter((one) => one.base === id).length;
      headings.push({ level, label, base: id, id: same ? `${id}-${same}` : id });
      id = same ? `${id}-${same}` : id;
      html.push(level === 1 ? `<h1>${label}</h1>` : `<h${level} id="${id}">${label}</h${level}>`);
      at++;
    } else if (/^(-{3,}|\*{3,})$/.test(line.trim())) {
      flush(); at++; // The headings already divide the page.
    } else if (/^\|/.test(line) && /^\|[\s:|-]+\|?$/.test(lines[at + 1] || '')) {
      flush();
      const cells = (row) => row.trim().replace(/^\||\|$/g, '').split(/(?<!\\)\|/).map((cell) => inline(cell.trim().replace(/\\\|/g, '|'), file));
      const head = cells(line);
      const body = [];
      at += 2;
      while (at < lines.length && /^\|/.test(lines[at])) body.push(cells(lines[at++]));
      // Phones show each row as a block. From the third column on, a cell needs its heading there.
      const label = (tag, name, column) => (tag === 'td' && head.length > 2 && column > 0 ? ` data-label="${name.replace(/<[^>]+>/g, '')}"` : '');
      const row = (values, tag) => `<tr>${head.map((name, column) => `<${tag}${label(tag, name, column)}>${values[column] || ''}</${tag}>`).join('')}</tr>`;
      html.push(`<div class="table" tabindex="0" role="group" aria-label="Table: ${head.map((name) => name.replace(/<[^>]+>/g, '')).join(', ')}"><table><thead>${row(head, 'th')}</thead><tbody>${body.map((values) => row(values, 'td')).join('')}</tbody></table></div>`);
    } else if (/^> ?/.test(line)) {
      flush();
      const quote = [];
      while (at < lines.length && /^> ?/.test(lines[at])) quote.push(lines[at++].replace(/^> ?/, ''));
      html.push(`<blockquote>${blocks(quote, file, headings)}</blockquote>`);
    } else if (listItem.test(line)) {
      flush();
      const [, , mark] = line.match(listItem);
      const ordered = /\d/.test(mark);
      const items = [];
      let loose = false;
      while (at < lines.length) {
        const item = lines[at].match(listItem);
        if (!item || item[1].length > 0 || /\d/.test(item[2]) !== ordered) break;
        const inner = [item[3]];
        const indent = item[2].length + 1;
        at++;
        while (at < lines.length) {
          if (!lines[at].trim()) {
            // An empty line belongs to the item only when something indented follows.
            const next = lines.slice(at).findIndex((one) => one.trim());
            if (next < 0 || !/^\s{2,}/.test(lines[at + next])) break;
            inner.push(''); at++;
          } else if (/^\s{2,}/.test(lines[at])) { inner.push(lines[at].replace(new RegExp(`^\\s{1,${indent}}`), '')); at++; }
          else if (listItem.test(lines[at]) || /^(#|```|\||>)/.test(lines[at])) break;
          else { inner.push(lines[at]); at++; }
        }
        items.push(inner);
        const next = lines.slice(at).findIndex((one) => one.trim());
        if (next > 0 && listItem.test(lines[at + next]) && !/^\s/.test(lines[at + next])) { loose = true; at += next; }
      }
      const start = ordered && parseInt(mark, 10) !== 1 ? ` start="${parseInt(mark, 10)}"` : '';
      const content = items.map((inner) => {
        const body = blocks(inner, file, headings);
        return `<li>${loose ? body : body.replace(/^<p>([^]*?)<\/p>/, '$1')}</li>`;
      });
      html.push(ordered ? `<ol${start}>${content.join('')}</ol>` : `<ul>${content.join('')}</ul>`);
    } else if (!line.trim()) { flush(); at++; }
    else { paragraph.push(line); at++; }
  }
  flush();
  return html.join('\n');
}

function shell(page, main, body = '') {
  const title = page.url === '/docs' ? 'Get started with DevTools' : `${page.name}: DevTools`;
  const here = (url) => (page.url === url ? ' aria-current="page"' : '');
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>${title}</title>
<meta name="description" content="${escape(page.about)}">
<link rel="canonical" href="${site}${page.url}">
<meta name="theme-color" content="#012456">
<meta property="og:type" content="article">
<meta property="og:title" content="${title}">
<meta property="og:description" content="${escape(page.about)}">
<meta property="og:url" content="${site}${page.url}">
<meta property="og:image" content="${site}/share.png">
<meta name="twitter:card" content="summary_large_image">
<link rel="icon" href="/icon.svg" type="image/svg+xml">
<link rel="preload" href="/fonts/sans.woff2" as="font" type="font/woff2" crossorigin>
<link rel="stylesheet" href="/site.css">
<link rel="stylesheet" href="/docs.css">
<script src="/site.js" type="module"></script>
</head>
<body class="read ${body}">
<!-- Written by tools/render-docs.mjs from ${page.file}. Change that file instead. -->
<a class="skip" href="#main">Skip to content</a>

<header class="top wrap">
  <a class="name" href="/">DevTools</a>
  <nav aria-label="Main">
    <a href="/docs"${here('/docs')}>Docs</a>
    <a class="roomy" href="/changelog"${here('/changelog')}>Changelog</a>
    <a class="roomy" href="/roadmap"${here('/roadmap')}>Roadmap</a>
    <a href="/#install">Install</a>
    <a href="https://github.com/Novenworks/dev-tools">GitHub</a>
  </nav>
</header>

${main}

<footer>
  <div class="wrap">
    <p class="actions"><a class="get" href="https://github.com/Novenworks/dev-tools/releases/latest/download/dev-tools.zip">Download for Windows</a> <span>Free, under the MIT license.</span></p>
    <nav aria-label="Footer">
      <a href="/docs">Docs</a>
      <a href="/changelog">Changelog</a>
      <a href="/roadmap">Roadmap</a>
      <a href="https://github.com/Novenworks/dev-tools">Source code</a>
      <a href="https://github.com/Novenworks/dev-tools/issues">Report a problem</a>
      <a href="https://novenworks.com">Made by Novenworks</a>
    </nav>
  </div>
</footer>
</body>
</html>
`;
}

const edit = (page) => `<p class="edit"><a href="https://github.com/Novenworks/dev-tools/edit/main/${page.file}">Suggest a change to this page</a></p>`;

function guide(page) {
  const headings = [];
  const html = blocks(read(page.file).split('\n'), page.file, headings);
  const sections = headings.filter((one) => one.level === 2);
  const at = guides.indexOf(page);
  const near = (other, label) => (other ? `<a href="${other.url}"><span>${label}</span> ${other.name}</a>` : '<span></span>');
  const list = guides.map((one) => (one === page
    ? `<li><a href="${one.url}" aria-current="page">${one.name}</a>${sections.length > 1 ? `<ol>${sections.map((section) => `<li><a href="#${section.id}">${section.label.replace(/<\/?a[^>]*>/g, '')}</a></li>`).join('')}</ol>` : ''}</li>`
    : `<li><a href="${one.url}">${one.name}</a></li>`)).join('\n');
  return shell(page, `<div class="guide wrap">
<main id="main">
<p class="jump"><a href="#pages">All pages</a></p>
<article>
${html}
</article>
<nav class="near" aria-label="Previous and next page">${near(guides[at - 1], 'Previous')}${near(guides[at + 1], 'Next')}</nav>
${edit(page)}
</main>
<nav class="pages" id="pages" aria-label="Documentation"><ol>
${list}
</ol></nav>
</div>`);
}

const date = (text) => new Date(`${text} UTC`).toISOString().slice(0, 10);

function versions() {
  const [, ...parts] = read('CHANGELOG.md').split(/^## /m);
  return parts.map((part) => {
    const [name, ...rest] = part.split('\n');
    const day = (rest.join('\n').match(/^\*(\d{1,2} \w+ \d{4})\*$/m) || [])[1];
    return { name: name.trim(), id: slug(name), day, text: rest.join('\n').replace(/^\*\d{1,2} \w+ \d{4}\*$/m, '').replace(/^---$/gm, '') };
  });
}

function changelog(page) {
  const items = versions().map((version) => {
    const headings = [];
    const body = blocks(version.text.split('\n'), page.file, headings).replace(/ id="[^"]*"/g, '');
    return `<section id="${version.id}" aria-labelledby="${version.id}-title">
<header><h2 id="${version.id}-title"><a href="#${version.id}">${version.name.replace(/^v/, '')}</a></h2>${version.day ? `<time datetime="${date(version.day)}">${version.day}</time>` : ''}</header>
<div class="text">
${body}
</div>
</section>`;
  });
  return shell(page, `<main id="main" class="log wrap">
<h1>Changelog</h1>
<p class="offer">Every version since the first public one. <a href="https://github.com/Novenworks/dev-tools/releases">Downloads are on GitHub</a>.</p>
${items.join('\n')}
${edit(page)}
</main>`, 'dark');
}

function roadmap(page) {
  const [intro, ...parts] = read(page.file).split(/^## /m);
  const sections = parts.map((part) => {
    const [name, ...rest] = part.split('\n');
    const id = slug(name);
    return `<section id="${id}" class="part-${id}" aria-labelledby="${id}-title">
<h2 id="${id}-title">${name.trim()}</h2>
<div class="text">
${blocks(rest, page.file, [])}
</div>
</section>`;
  });
  return shell(page, `<main id="main" class="road wrap">
<div class="intro">
${blocks(intro.split('\n'), page.file, [])}
</div>
${sections.join('\n')}
${edit(page)}
</main>`, 'dark');
}

for (const page of pages) outputs.set(target(page), page.kind === 'changelog' ? changelog(page) : page.kind === 'roadmap' ? roadmap(page) : guide(page));

outputs.set('sitemap.xml', `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
${['/', ...pages.map((page) => page.url)].map((url) => `  <url><loc>${site}${url}</loc></url>`).join('\n')}
</urlset>
`);

// The first page shows the latest version. Only the text between the marks is replaced.
const latest = versions()[0];
const first = read('website/index.html').replace(/(<!-- latest -->)[^]*?(<!-- \/latest -->)/, (all, open, close) => `${open}The current version is <a href="/changelog#${latest.id}">${latest.name.replace(/^v/, '')}</a>, from <time datetime="${date(latest.day)}">${latest.day}</time>.${close}`);
outputs.set('index.html', first);

// Every link inside the website has to lead somewhere.
const ids = new Map([...outputs].filter(([name]) => name.endsWith('.html')).map(([name, html]) => [name, new Set([...String(html).matchAll(/ id="([^"]+)"/g)].map((match) => match[1]))]));
const broken = [];
for (const [name, html] of outputs) {
  if (!name.endsWith('.html')) continue;
  for (const [, href] of String(html).matchAll(/href="([/#][^"]*)"/g)) {
    const [url, anchor] = href.split('#');
    const page = pages.find((one) => one.url === url);
    const file = url === '' ? name : url === '/' ? 'index.html' : page ? target(page) : null;
    if (!file) { if (!fs.existsSync(path.join(root, 'website', url))) broken.push(`${name}: ${href}`); }
    else if (anchor && !ids.get(file).has(anchor)) broken.push(`${name}: ${href}`);
  }
}
if (broken.length) { console.error(`Links that lead nowhere:\n  ${broken.join('\n  ')}`); process.exit(1); }

const checking = process.argv.includes('--check');
const stale = [];
for (const [name, content] of outputs) {
  const file = path.join(root, 'website', name);
  const data = Buffer.isBuffer(content) ? content : Buffer.from(content);
  const current = fs.existsSync(file) ? fs.readFileSync(file) : null;
  const same = current && (Buffer.isBuffer(content) ? current.equals(data) : current.toString().replace(/\r\n/g, '\n') === content);
  if (same) continue;
  stale.push(name);
  if (!checking) { fs.mkdirSync(path.dirname(file), { recursive: true }); fs.writeFileSync(file, data); }
}
if (checking && stale.length) { console.error(`Out of date: ${stale.join(', ')}\nRun: node tools/render-docs.mjs`); process.exit(1); }
console.log(checking ? `${outputs.size} website files are up to date.` : `Wrote ${stale.length} of ${outputs.size} website files.`);
