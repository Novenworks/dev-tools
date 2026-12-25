// Draws website/threads.svg, the picture for visitors without JavaScript.
// Usage: node tools/render-threads.mjs
import { readFileSync, writeFileSync } from 'node:fs';

const site = new URL('../website/', import.meta.url);
// Read as text: Node treats a .js file outside a package as CommonJS.
const { threads, ends, BEND } = await import(`data:text/javascript,${encodeURIComponent(readFileSync(new URL('threads.js', site), 'utf8'))}`);

// The first share of a curve (de Casteljau).
function split(curve, share) {
  const first = [];
  for (let row = curve; row.length; row = row.slice(1).map(([x, y], at) => [row[at][0] + (x - row[at][0]) * share, row[at][1] + (y - row[at][1]) * share])) first.push(row[0]);
  return first;
}

const [width, height, root] = [1310, 380, 276];
const kinds = { current: ['#b9c6dd', 0.5], updated: ['#fff', 1], kept: ['#ffee3d', 1] };
const drawn = { current: '', updated: '', kept: '' };
let dots = '';
for (const thread of threads) {
  const kind = thread.kept ? 'kept' : thread.behind ? 'updated' : 'current';
  const [from, to] = ends(thread, width, root);
  const curve = [[from, height], [from, height * BEND[0]], [to, height * BEND[1]], [to, 0]];
  const part = split(curve, kind === 'kept' ? 1 - thread.short : 1);
  const text = part.map(([x, y]) => `${x.toFixed(1)} ${y.toFixed(1)}`);
  drawn[kind] += `M${text[0]}C${text.slice(1).join(' ')}`;
  if (kind === 'kept') dots += `<circle cx="${part[3][0].toFixed(1)}" cy="${Math.max(part[3][1], 3.5).toFixed(1)}" r="3.5"/>`;
}
const lines = Object.entries(kinds).map(([kind, [color, opacity]]) => `<path d="${drawn[kind]}" stroke="${color}" stroke-opacity="${opacity}"/>`).join('');
writeFileSync(new URL('threads.svg', site), `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${width} ${height}" preserveAspectRatio="none"><g fill="none" stroke-width="1.5">${lines}</g><g fill="#ffee3d">${dots}</g></svg>\n`);
