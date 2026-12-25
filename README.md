# CleanKeys for macOS

A tiny, native menu bar utility that temporarily blocks keyboard input while you clean your Mac.

Wiping a keyboard can trigger shortcuts, type unwanted text, or submit accidental password attempts. CleanKeys provides a dedicated, attended cleaning mode: the desktop is covered by a black screen, ordinary keyboard events are suppressed, and input is restored automatically after a short countdown.

## Features

- Cleaning sessions of 1, 3, or 5 minutes.
- Black, borderless overlays on connected displays.
- Two-click mouse confirmation to finish early; automatic timeout as a fallback.
- Native Swift and AppKit implementation with no third-party dependencies.
- No keystroke logging, analytics, networking, or background daemon.

## Install

1. Download the Universal ZIP from [GitHub Releases](https://github.com/tokgocode/cleankeys-macos/releases), when available, or [build from source](#build-from-source).
2. Extract it and move `CleanKeys.app` to Applications, or another stable location.
3. Open CleanKeys and look for the keyboard icon in the menu bar.
4. Open **Permissions & help…** and allow CleanKeys in **System Settings → Privacy & Security → Accessibility**. If the event tap is unavailable, check Input Monitoring as well. Quit and reopen the app after changing permissions.

**Requirements:** macOS 13 (Ventura) or later; Apple Silicon or Intel. Release builds are ad-hoc signed, not Developer ID signed or notarized. A downloaded app may be blocked by Gatekeeper or organizational policy; if so, build from source or use an IT-approved solution. Do not disable macOS security protections.

## Clean your Mac

1. Make sure the Mac is unlocked and close any password prompt or secure-input session.
2. Click the menu bar keyboard icon and select **Clean for 1 minute**, **3 minutes**, or **5 minutes**.
3. Wait for the black cleaning screen, then clean the keyboard and/or display.
4. Click **Finish cleaning…**, then **Confirm finish** within four seconds. Alternatively, let the countdown expire.

> [!IMPORTANT]
> CleanKeys is **not** the macOS Lock Screen and does not secure the session against other people. Keep your Mac attended. It cannot guarantee suppression on the macOS password screen, FileVault, Touch ID or the power button, firmware-level input, or other system-reserved events. It does not bypass or prevent organizational idle-lock or device-management policies. Do not rely on it when the Mac is actually locked.

The event tap is removed at timeout, on normal exit, sleep, session deactivation, display changes, detected Secure Event Input, or event-tap failure. A process crash also releases the OS-owned tap. Mouse and trackpad input remain available.

## Build from source

Install Apple's Command Line Tools or Xcode, then:

```sh
git clone https://github.com/tokgocode/cleankeys-macos.git
cd cleankeys-macos
./scripts/test.sh
./scripts/build.sh
open dist/CleanKeys.app
```

The default build targets the current machine. To build and package a Universal app for both architectures:

```sh
./scripts/package.sh
```

The app bundle and ZIP/checksum are written to `dist/`. To verify a downloaded package, place the ZIP and its matching `.sha256` file in the same directory, then run `shasum -a 256 -c CleanKeys-*.zip.sha256`.

## Development and releases

CleanKeys uses a single long-lived `main` branch, short-lived feature/fix branches, and Semantic Versioning tags. CI checks changes on both Apple Silicon and Intel macOS runners. Creating a version tag from `main` triggers the release workflow, which tests, builds, validates and packages a Universal app before publishing it with a SHA-256 checksum.

See [CONTRIBUTING.md](CONTRIBUTING.md) for development and manual acceptance tests and [RELEASING.md](RELEASING.md) for the release checklist, recovery and versioning. See [CHANGELOG.md](CHANGELOG.md) for notable changes.

## License

[MIT](LICENSE). Contributions and feedback are welcome.
