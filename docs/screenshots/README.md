# Screenshots

These show what DevTools printed on Windows with a small demo workspace of seven projects. The text is recorded, then drawn as an image in the colors of the website. The command at the top and the window around it are drawn too. Long screens are cut to the part that matters.

`pull.png` is Git itself: `git pull` in each project of a copy of the same workspace.

To make new ones:

1. Run the **Screenshots** workflow in GitHub Actions, or run `./tools/Capture-Screens.ps1 -OutputFile screens.json` in Windows PowerShell. The script uses a temporary copy of DevTools and does not touch your settings.
2. Download `screens.json` from the run.
3. Run `node tools/render-screens.js screens.json docs/screenshots`. This needs [Playwright](https://playwright.dev). It also updates the screens on the website, and stops when a sentence there no longer matches a screen.
4. Run `node tools/render-docs.mjs`, which copies the images to the website.
