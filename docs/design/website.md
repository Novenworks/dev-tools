# Website design

The site is static, in `website/`, without a framework or a build step: the landing page, the documentation, the changelog, and the roadmap. Vercel publishes it from `main`.

## The visitor

Someone with many Git projects in one folder. They want them up to date, and they are afraid a tool will damage work they have not finished. The page has to show, within seconds, that DevTools updates what is safe and leaves the rest alone. The action we want is a download.

## The idea: 300 threads and one command

Every thread is a project in one folder. All of them leave a single command, `dev sync`, and rise to a line that stands for what GitHub has. Some stop short of it. Run the command, and the ones that are behind reach the line. The yellow ones hold unfinished work, and they do not move.

The headline is the legend: white for caught up, yellow for left alone. Further down, four threads are shown up close, each with what `git pull` prints and what `dev sync` prints. That is the argument of the page: `git pull` says "Already up to date" about work that exists only on one computer.

The changelog and the roadmap continue the thread. A version is a dot on it, and ideas are dashed.

Other directions that were considered:

- **A filing drawer,** the first version of the site. The folders read as colored stripes before they read as projects, and nothing showed that a project was behind.
- **A departure board.** Quick to understand, but it could be about anything.
- **A full-screen terminal to type in.** Honest, but every command line tool has one, and it is hard to use on a phone.

## Rules

- **Only real results.** The 300 threads have the results that `tests/Test-LargeWorkspace.ps1` checks: 90 updated, 180 current, 30 left alone. Only their lengths are illustrative, and the page says so. If that test changes, change `website/threads.js`. The screens come from `tools/Capture-Screens.ps1`. Never write one by hand. A quote from a screen carries `data-screen`, and `tools/render-screens.js` checks that the screen still says it.
- **No invented proof.** No user counts, quotes, or logos.
- **Colors come from the classic Windows PowerShell window:** its blue `#012456`, its light gray `#eeedf0`, and a yellow. Yellow means "yours, left alone" on blue. It is also the download button and the section with the commands that sync never runs. Cyan is GitHub. Meaning never depends on color alone: work that was left alone also has a dot, a gap, or words.
- **Type.** DevTools Sans is a subset of Mona Sans, by GitHub. DevTools Mono is a subset of Cascadia Code, by Microsoft, which Windows Terminal uses. Both are open fonts, served from the site.
- **Motion** only shows what sync does. It runs once, takes about four seconds, and can be run again. With reduced motion, or without JavaScript, the final state is there from the start.
- **Words.** Plain and specific. Say what it does and what it does not do.

## Layout

| Width | First screen |
| --- | --- |
| 1024 and up | One composition: headline, threads, and the text and download in the corners beside them |
| 640 to 1023 | The two headline lines are as wide as the threads. Text and download come before the threads |
| Below 640 | A headline of four lines. Text and download come before the threads |

## Files

| File | What it is |
| --- | --- |
| `threads.js` | The 300 projects and the shape of their threads |
| `site.js` | The sync demo and the copy buttons |
| `docs.css` | Documentation, changelog, and roadmap |
| `docs/`, `changelog.html`, `roadmap.html`, `sitemap.xml` | Written by `node tools/render-docs.mjs` from the Markdown files. Never edit them by hand. CI fails when they are out of date |
| `threads.svg` | The threads without JavaScript. Run `node tools/render-threads.mjs` after a change to `threads.js` |

## Where it runs

https://devtools-by-novenworks.vercel.app, from the Vercel project `devtools-by-novenworks`. A merge to `main` publishes it when something in `website/` changed. The security headers are in `website/vercel.json`. They block inline styles and scripts, so keep both in their own files.

Vercel challenges bursts of automated visits. Run browser checks on local files, and visit the live page once, slowly.

## Before you publish a change

1. Look at 320, 390, 768, 1024, 1440, and 2560 pixels wide.
2. Use the page with only a keyboard: the sync demo, the screens, and the copy buttons.
3. On a phone, check that a table shows more than its first column and that a screenshot can be read.
4. Turn on reduced motion, and then turn off JavaScript.
5. After a screen of DevTools changed, record new ones. See [screenshots](../screenshots/README.md).
