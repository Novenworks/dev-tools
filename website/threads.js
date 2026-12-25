// The 300 threads on the first screen. The results are those of tests/Test-LargeWorkspace.ps1:
// every third project has an update waiting, every tenth has unsaved work. The lengths are illustrative.
export const COUNT = 300;

// The same picture on every visit.
let seed = 7;
const random = () => { seed = (seed * 16807) % 2147483647; return seed / 2147483647; };

export const threads = Array.from({ length: COUNT }, (_, at) => {
  const number = at + 1;
  const kept = number % 10 === 0;
  const behind = number % 3 === 0;
  return { number, kept, behind, slot: random(), short: behind ? 0.1 + 0.55 * random() ** 1.7 : 0 };
});
// Spread them out, so the test's regular pattern does not show.
[...threads].sort((a, b) => a.slot - b.slot).forEach((thread, at) => { thread.at = (at + 0.5) / COUNT; });

export const STEPS = 44;
export const BEND = [0.5, 0.42];
export const ends = (thread, width, root) => [width / 2 + (thread.at - 0.5) * root, thread.at * width];

// Every thread leaves the command straight up, crosses to its place, and arrives straight up.
export function points(thread, width, height, root) {
  const [from, to] = ends(thread, width, root);
  return Array.from({ length: STEPS + 1 }, (_, step) => {
    const t = step / STEPS;
    const u = 1 - t;
    return [
      from * (u ** 3 + 3 * u * u * t) + to * (3 * u * t * t + t ** 3),
      height * (u ** 3 + 3 * u * u * t * BEND[0] + 3 * u * t * t * BEND[1]),
    ];
  });
}
