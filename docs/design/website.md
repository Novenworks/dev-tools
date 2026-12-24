# Website design

The site is one static page in `website/`, without a framework or a build step. Vercel publishes it from `main`.

## The visitor

Someone with many Git projects in one folder. They want them up to date, and they are afraid a tool will damage work they have not finished. The page has to show, within seconds, that DevTools updates what is safe and leaves the rest alone. The action we want is a download.

## The idea: a filing drawer

DevTools looks after a folder of projects, so the page is that folder. Each file folder is a project, its tab carries the name, and its label carries what `dev sync` really reported. Loose papers are work that is not finished yet. When sync runs, one new paper drops into the folder that was behind. The papers in the others do not move.

Two other directions were considered:

- **A morning, hour by hour.** A good story, but the visitor has to read before they understand.
- **A full-screen terminal to type in.** Honest, but every command line tool has one, and it is hard to use on a phone.

## Rules

- **Only real results.** Folder results and screens come from `tools/Capture-Screens.ps1`. Never write one by hand.
- **No invented proof.** No user counts, quotes, or logos.
- **Color belongs to the folders.** Paper `#f9f7ef`, ink `#172923`, steel `#1d3a31`, and amber `#ffbd33` do everything else. A black square marks "left alone", so the meaning never depends on color.
- **Type.** Instrument Sans, slightly condensed for headings. Commit Mono for anything you can type and for project names. Both are open fonts, served from the site.
- **Motion** only shows what sync does. It runs once, takes about three seconds, and can be run again. With reduced motion, or without JavaScript, the final state is there from the start.
- **Words.** Plain and specific. Say what it does and what it does not do.

## Layout

| Width | Folder tabs |
| --- | --- |
| 1024 and up | Four positions across the page |
| 768 to 1023 | Two positions, with the result under the tab |
| Below 768 | Two positions, with the result at the left edge |

## Where it runs

https://devtools-by-novenworks.vercel.app, from the Vercel project `devtools-by-novenworks`. A merge to `main` publishes it when something in `website/` changed. The security headers are in `website/vercel.json`. They block inline styles and scripts, so keep both in their own files.

Vercel challenges bursts of automated visits. Run browser checks on local files, and visit the live page once, slowly.

## Before you publish a change

1. Look at 320, 390, 768, 1024, 1440, and 2560 pixels wide.
2. Use the page with only a keyboard: folders, command tabs, and copy buttons.
3. Turn on reduced motion, and then turn off JavaScript.
4. After a screen of DevTools changed, record new ones. See [screenshots](../screenshots/README.md).
