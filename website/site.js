// The page is complete without this file. It adds the sync demo, the folders, the command tabs, and copy buttons.
const calm = matchMedia('(prefers-reduced-motion: reduce)');
const wait = (ms) => new Promise((done) => setTimeout(done, ms));

// Sync demo: each folder waits, is checked, and shows its recorded result.
const run = document.getElementById('run');
if (run) {
  const folders = [...document.querySelectorAll('.f')];
  const result = document.getElementById('result');
  const summary = result.textContent;

  const sync = async () => {
    run.disabled = true;
    folders.forEach((folder) => folder.classList.add('waiting'));
    result.textContent = `Checking ${folders.length} projects`;
    await wait(calm.matches ? 0 : 500);
    for (const folder of folders) {
      if (!calm.matches) {
        folder.classList.add('checking');
        await wait(170);
      }
      folder.classList.remove('waiting', 'checking');
      if (!calm.matches) await wait(folder.classList.contains('updated') ? 420 : 90);
    }
    result.textContent = summary;
    run.disabled = false;
  };
  run.addEventListener('click', () => {
    // Announce results only to people who asked for them.
    result.setAttribute('role', 'status');
    sync();
  });
  if (!calm.matches && scrollY < 200) sync();
}

// Folders open one at a time.
const lids = [...document.querySelectorAll('.f button')];
lids.forEach((lid) => lid.addEventListener('click', () => {
  const open = lid.getAttribute('aria-expanded') !== 'true';
  lids.forEach((other) => other.setAttribute('aria-expanded', String(other === lid && open)));
}));

// Command tabs, with the arrow keys that screen reader and keyboard users expect.
const tabs = [...document.querySelectorAll('[role=tab]')];
const select = (tab) => tabs.forEach((other) => {
  const on = other === tab;
  other.setAttribute('aria-selected', String(on));
  other.tabIndex = on ? 0 : -1;
  document.getElementById(other.getAttribute('aria-controls')).hidden = !on;
});
tabs.forEach((tab, at) => {
  tab.addEventListener('click', () => select(tab));
  tab.addEventListener('keydown', (event) => {
    const to = { ArrowDown: at + 1, ArrowRight: at + 1, ArrowUp: at - 1, ArrowLeft: at - 1, Home: 0, End: tabs.length - 1 }[event.key];
    if (to === undefined) return;
    event.preventDefault();
    const next = tabs[(to + tabs.length) % tabs.length];
    select(next);
    next.focus();
  });
});

document.querySelectorAll('[data-copy]').forEach((button) => button.addEventListener('click', async () => {
  const code = document.getElementById(button.dataset.copy);
  try {
    await navigator.clipboard.writeText(code.textContent);
    button.textContent = 'Copied';
  } catch {
    getSelection().selectAllChildren(code);
    button.textContent = 'Selected';
  }
  setTimeout(() => { button.textContent = 'Copy'; }, 2000);
}));
