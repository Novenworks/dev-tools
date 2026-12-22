# Screenshots

These show what DevTools printed on Windows with a small demo workspace. Text and colors are recorded, then drawn as images.

To make new ones:

1. Run the **Screenshots** workflow in GitHub Actions, or run `./tools/Capture-Screens.ps1 -OutputFile screens.json` in Windows PowerShell. The script uses a temporary copy of DevTools and does not touch your settings.
2. Download `screens.json` from the run.
3. Run `node tools/render-screens.js screens.json docs/screenshots`. This needs [Playwright](https://playwright.dev). It also updates the screens on the website.
