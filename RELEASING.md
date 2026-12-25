# Release process

CleanKeys uses **trunk-based development**: `main` is the only permanent branch, feature/fix branches are short-lived, and a Git tag identifies each immutable release. A permanent release branch is unnecessary for this small utility. Introduce a maintenance branch only if supporting multiple major versions becomes necessary.

## Release checklist

1. Merge changes into `main` and confirm CI passes.
2. Complete the applicable manual acceptance checks in [CONTRIBUTING.md](CONTRIBUTING.md).
3. Choose a Semantic Versioning version (`MAJOR.MINOR.PATCH`, e.g. `0.1.0`). Update `CFBundleShortVersionString` in `Info.plist` and increment `CFBundleVersion` for each published build. Update [CHANGELOG.md](CHANGELOG.md).
4. Merge those changes, wait for CI, then tag the tested commit from `main`:
   ```sh
   git switch main
   git pull --ff-only origin main
   git tag -a v0.1.0 -m "CleanKeys v0.1.0"
   git push origin v0.1.0
   ```
   Substitute the intended version for the example. The tag must exactly match the app version.
5. Watch [GitHub Actions](https://github.com/tokgocode/cleankeys-macos/actions) and verify the resulting [GitHub Release](https://github.com/tokgocode/cleankeys-macos/releases).

## What the workflow does

- Accepts version tags only, including when manually dispatched on a tag.
- Rejects tags whose commit is not reachable from `main` or whose version differs from `Info.plist`.
- Runs countdown tests, cross-compiles for arm64 and x86_64, combines them into a Universal executable, ad-hoc signs and verifies the app, creates a ZIP, and generates a SHA-256 checksum.
- Passes verified artifacts to a separate publishing job. Only that job has `contents: write`; CI and the build job are read-only.
- Publishes a GitHub Release with generated notes and the ZIP/checksum. No personal token, Developer ID secrets or third-party publishing service is required.

## Failed releases and hotfixes

Inspect the failed step and rerun a failed job only if its tag and commit remain correct. The workflow deliberately refuses to overwrite an existing release or asset. If a previous attempt left a draft release, inspect it manually before retrying or publishing. Never move an already published version tag; fix the issue on `main`, bump the patch version, and create a new tag.

## Signing

Public artifacts are ad-hoc signed, not notarized. A future Developer ID/notarization pipeline can be added once maintainers have an Apple Developer account and an approved signing-credential management plan. Until then, releases must transparently describe their signing status.
