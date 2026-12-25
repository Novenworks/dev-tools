# Releasing DevTools

A release is published by GitHub Actions when a new number in `VERSION` reaches `main`.

## Before the pull request

- [ ] Change `VERSION`.
- [ ] Rename `## Unreleased` in `CHANGELOG.md` to `## v<version>`, and put the date in italics below it, such as `*24 December 2026*`. This text becomes the release notes.
- [ ] Update the version in `README.md`, `PROJECT_CONTEXT.md`, and `softwareVersion` in `website/index.html`.
- [ ] Record new screenshots when a screen changed. See [screenshots](screenshots/README.md).
- [ ] Run `node tools/render-docs.mjs`, which writes the website pages for the docs, changelog, and roadmap.
- [ ] Update [completion-checklist.md](completion-checklist.md).
- [ ] Read [SECURITY.md](../SECURITY.md) again when DevTools connects to something new, runs something new, or stores something new.

## Before you merge

- [ ] Every CI job passes. It covers the test suite, a clean install from the zip, and 300 repositories.
- [ ] Go through the [manual smoke test](testing/smoke-test.md) on your own computer for the parts that changed. CI cannot see new terminal windows, editors opening, or a real GitHub or Vercel account.

## After you merge

The **Release** workflow tests again, builds the zip, installs it on Windows, and only then publishes it with a tag, the notes, and a SHA-256 file.

- [ ] The [release page](https://github.com/Novenworks/dev-tools/releases/latest) shows the new version with a zip and a `.sha256` file.
- [ ] Download the zip and install it once.

Nothing is published when a step fails. Fix the cause, then run the workflow again from the Actions tab.

## Take a release back

Publish a fixed version with a higher number. Do not replace the files of a published release: people may have checked the old SHA-256.
