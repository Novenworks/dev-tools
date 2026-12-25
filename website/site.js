// The pages are complete without this file. It adds the sync demo and the copy buttons.
import { threads, points, STEPS } from '/threads.js';

const calm = matchMedia('(prefers-reduced-motion: reduce)');
const run = document.getElementById('run');
if (run) loom();

function loom() {
  const box = document.getElementById('threads');
  const result = document.getElementById('result');
  const summary = result.innerHTML;
  const canvas = box.appendChild(document.createElement('canvas'));
  const pen = canvas.getContext('2d');
  const LENGTH = 3400;
  let width, height, paths, clock = calm.matches ? LENGTH : 0, started = 0, pointer = null;

  const measure = () => {
    const scale = Math.min(devicePixelRatio || 1, 3);
    ({ width, height } = box.getBoundingClientRect());
    canvas.width = Math.round(width * scale);
    canvas.height = Math.round(height * scale);
    pen.setTransform(canvas.width / width, 0, 0, canvas.height / height, 0, 0);
    const root = run.offsetWidth - 8;
    paths = threads.map((thread) => points(thread, width, height, root));
    draw();
  };

  const ease = (t) => 1 - (1 - t) ** 3;
  const part = (from, length) => Math.min(1, Math.max(0, (clock - from) / length));

  // Follow a path from one share of its length to another.
  const follow = (path, from, to) => {
    const at = (share) => {
      const spot = Math.min(share * STEPS, STEPS - 1e-6);
      const [a, b] = [path[Math.floor(spot)], path[Math.floor(spot) + 1]];
      return [a[0] + (b[0] - a[0]) * (spot % 1), a[1] + (b[1] - a[1]) * (spot % 1)];
    };
    pen.moveTo(...at(from));
    for (let step = Math.floor(from * STEPS) + 1; step < to * STEPS; step++) pen.lineTo(...path[step]);
    const end = at(to);
    pen.lineTo(...end);
    return end;
  };

  function draw() {
    pen.clearRect(0, 0, width, height);
    const thin = Math.max(0.55, Math.min(1.5, width / 900));
    // Current ones first, updated ones over them, and the ones left alone on top.
    for (const layer of ['current', 'updated', 'kept']) {
      threads.forEach((thread, index) => {
        const kind = thread.kept ? 'kept' : thread.behind ? 'updated' : 'current';
        if (kind !== layer) return;
        // The signal leaves the command from left to right, about eight projects at a time.
        const leave = 150 + thread.at * 1500;
        const signal = part(leave, 700);
        const arrive = kind === 'updated' ? ease(part(leave + 600, 800)) : 0;
        const top = 1 - thread.short * (1 - arrive);
        const path = paths[index];

        pen.beginPath();
        const tip = follow(path, 0, top);
        pen.lineWidth = kind === 'current' ? thin : thin * 1.35;
        pen.strokeStyle = kind === 'kept' ? '#ffee3d' : kind === 'current' ? 'rgba(185,198,221,.5)' : arrive > 0 ? '#fff' : 'rgba(255,255,255,.72)';
        pen.stroke();

        if (signal > 0 && signal < 1) {
          pen.beginPath();
          follow(path, Math.max(0, signal * top - 0.16), signal * top);
          pen.lineWidth = thin * 1.6;
          pen.strokeStyle = '#7de8f0';
          pen.stroke();
        }
        if (kind === 'kept' || (kind === 'updated' && arrive < 1)) {
          pen.beginPath();
          pen.arc(tip[0], Math.max(tip[1], thin * 2.2), thin * (kind === 'kept' ? 2.4 : 1.7), 0, 7);
          pen.fillStyle = kind === 'kept' ? '#ffee3d' : '#fff';
          pen.fill();
        }
      });
    }
    if (pointer !== null) label();
  }

  // Point at a thread to see which project it is.
  function label() {
    const thread = threads.reduce((best, other) => (Math.abs(other.at * width - pointer) < Math.abs(best.at * width - pointer) ? other : best));
    const state = thread.kept ? 'unsaved work, left alone' : thread.behind ? (clock < LENGTH ? '1 commit behind' : 'updated, 1 commit') : 'already current';
    const text = `project-${String(thread.number).padStart(3, '0')}: ${state}`;
    pen.beginPath();
    follow(paths[thread.number - 1], 0, 1 - (thread.kept || clock < LENGTH ? thread.short : 0));
    pen.lineWidth = 3;
    pen.strokeStyle = thread.kept ? '#ffee3d' : '#7de8f0';
    pen.stroke();
    pen.font = '14px "DevTools Mono", monospace';
    const wide = pen.measureText(text).width + 20;
    const left = Math.min(Math.max(thread.at * width - wide / 2, 0), width - wide);
    pen.fillStyle = thread.kept ? '#ffee3d' : '#fff';
    pen.fillRect(left, 16, wide, 30);
    pen.fillStyle = '#012456';
    pen.fillText(text, left + 10, 36);
  }

  const frame = (now) => {
    started ||= now;
    clock = Math.min(now - started, LENGTH);
    draw();
    if (clock < LENGTH) return requestAnimationFrame(frame);
    result.innerHTML = summary;
    run.disabled = false;
  };
  const sync = () => {
    if (calm.matches) { result.innerHTML = ''; setTimeout(() => { result.innerHTML = summary; }, 60); return; }
    run.disabled = true;
    result.textContent = 'Checking 300 projects';
    started = 0;
    requestAnimationFrame(frame);
  };
  run.addEventListener('click', () => {
    // Announce results only to people who asked for them.
    result.setAttribute('role', 'status');
    sync();
  });

  canvas.addEventListener('pointermove', (event) => {
    const area = canvas.getBoundingClientRect();
    pointer = event.clientX - area.left;
    if (event.clientY - area.top > height * 0.6) pointer = null;
    if (!run.disabled) draw();
  });
  canvas.addEventListener('pointerleave', () => { pointer = null; if (!run.disabled) draw(); });
  new ResizeObserver(measure).observe(box);
  measure();
  // Show the uneven start for a moment, then sync once.
  if (!calm.matches && scrollY < 200) { run.disabled = true; result.textContent = '100 projects have something new waiting.'; setTimeout(sync, 1100); }
  else { clock = LENGTH; draw(); }
}

// Commands in the documentation get a copy button.
document.querySelectorAll('article pre').forEach((block, index) => {
  const code = block.querySelector('code');
  if (!/^(dev|\.\\dev|powershell|pwsh|git|gh|cd|\$env:)/.test(code.textContent) || code.textContent.includes('#')) return;
  code.id = `code-${index}`;
  const button = Object.assign(document.createElement('button'), { type: 'button', className: 'copy', textContent: 'Copy' });
  button.dataset.copy = code.id;
  button.setAttribute('aria-label', `Copy ${code.textContent.split('\n')[0]}`);
  block.append(button);
});

document.querySelectorAll('[data-copy]').forEach((button) => button.addEventListener('click', async () => {
  const code = document.getElementById(button.dataset.copy);
  try {
    await navigator.clipboard.writeText(code.textContent.replace(/\u00a0/g, ' '));
    button.textContent = 'Copied';
  } catch {
    getSelection().selectAllChildren(code);
    button.textContent = 'Selected';
  }
  setTimeout(() => { button.textContent = 'Copy'; }, 2000);
}));
