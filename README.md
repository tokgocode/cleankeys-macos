<p align="center">
  <img src="Resources/AppIcon.png" width="128" height="128" alt="CleanKeys Aurora app icon">
</p>

<h1 align="center">CleanKeys for macOS</h1>

<p align="center">A tiny, native menu bar utility that temporarily blocks keyboard input while you clean your Mac.</p>

Wiping a keyboard can trigger shortcuts, type unwanted text, or submit accidental password attempts. CleanKeys provides a dedicated, attended cleaning mode: the desktop is covered by a full-display cleaning interface, ordinary keyboard events are suppressed, and input is restored automatically after a short countdown.

## Preview

### Keyboard Cleaning

**Aurora** pairs the countdown ring with slow-moving teal ribbons. **Zen** blends warm sunlight with sage shadows. **Cosmos** has drifting blue and violet clouds behind a still star field.

![CleanKeys keyboard cleaning in Aurora theme](docs/previews/keyboard-aurora.png)

| Zen | Cosmos |
| --- | --- |
| ![Zen theme](docs/previews/keyboard-zen.png) | ![Cosmos theme](docs/previews/keyboard-cosmos.png) |

| Pure Black | Pure White |
| --- | --- |
| ![Pure Black keyboard theme](docs/previews/keyboard-pureBlack.png) | ![Pure White keyboard theme](docs/previews/keyboard-pureWhite.png) |

### Screen Cleaning

Switch between pure black and pure white to make dust and smudges easier to see. The compact control bar keeps the timer and finish button available while leaving most of the display unobstructed.

| Black surface | White surface |
| --- | --- |
| ![Black screen-cleaning surface](docs/previews/screen-pureBlack.png) | ![White screen-cleaning surface](docs/previews/screen-pureWhite.png) |

All previews are rendered directly from the native AppKit interface using `./scripts/preview.sh`.

## Features

- Cleaning sessions of 1, 3, or 5 minutes.
- Two cleaning modes: a themed keyboard-cleaning interface and a black/white screen-cleaning surface with a compact control bar.
- Five keyboard-cleaning appearances: Aurora, Zen, Cosmos, Pure Black and Pure White. The selected theme is remembered.
- Live ring countdown and a brief completion confirmation. Reduce Motion freezes the background. Pure Black, Pure White and Screen Cleaning always use static backgrounds.
- Synchronized, borderless overlays on all connected displays.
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
2. Click the menu bar keyboard icon. Choose **Keyboard Cleaning** or **Screen Cleaning**, then **1**, **3**, or **5 minutes**.
3. Wait for the cleaning overlay. Keyboard Cleaning shows the selected appearance and a live ring countdown. Screen Cleaning starts with a pure black surface; use **Switch to white** to inspect different kinds of dust and smudges. Its compact controls stay at the bottom.
4. Click **Finish cleaning…**, then **Confirm finish** within four seconds. Alternatively, let the countdown expire. Input is immediately restored and a brief “All clean!” confirmation appears.

Use **Appearance** in the menu bar to change the keyboard-cleaning theme. Screen Cleaning always starts in black; changing its tone does not change your saved appearance.

> [!IMPORTANT]
> CleanKeys is **not** the macOS Lock Screen and does not secure the session against other people. Keep your Mac attended. Touch ID, the power button, FileVault, and other system-reserved controls are not blocked. Avoid pressing the Touch ID/power button while cleaning; macOS can still lock, sleep, or authenticate normally. It does not bypass or prevent organizational idle-lock or device-management policies. Do not rely on it when the Mac is actually locked.

The event tap is removed at timeout, on normal exit, sleep, session deactivation, display changes, detected Secure Event Input, or event-tap failure. When macOS interrupts a cleaning session, CleanKeys ends protection safely and stays in the menu bar; hover over its menu bar icon to see the interruption reason. Cleaning never resumes automatically after unlocking. A process crash also releases the OS-owned tap. Mouse and trackpad input remain available.

## Build from source

Install Apple's Command Line Tools or Xcode, then:

```sh
git clone https://github.com/tokgocode/cleankeys-macos.git
cd cleankeys-macos
./scripts/test.sh
./scripts/build.sh
open dist/CleanKeys.app
```

To compare the three animated backgrounds in a window without blocking keyboard input, run `./scripts/preview.sh --live`. Close the window to exit.

To generate offscreen visual previews and check the overlay layout without capturing any keyboard events or requiring Accessibility permission:

```sh
./scripts/preview.sh
```

Preview PNGs are saved in `dist/previews/`. The default build targets the current machine. To build and package a Universal app for both architectures:

```sh
./scripts/package.sh
```

The app bundle and ZIP/checksum are written to `dist/`. To verify a downloaded package, place the ZIP and its matching `.sha256` file in the same directory, then run `shasum -a 256 -c CleanKeys-*.zip.sha256`.

## Troubleshooting

If the cleaning screen disappears unexpectedly, hover over the CleanKeys menu bar icon to check the last interruption reason. If the menu bar icon itself disappears, the local macOS unified log can help distinguish a normal session ending from process termination:

```sh
log show --last 30m --predicate 'subsystem == "com.tokgocode.cleankeys"' --style compact
```

CleanKeys logs only coarse session and process lifecycle events on device; it never logs keystrokes, fingerprint data, or passwords, and does not transmit logs.

## Development and releases

CleanKeys uses a single long-lived `main` branch, short-lived feature/fix branches, and Semantic Versioning tags. CI checks changes on both Apple Silicon and Intel macOS runners. Creating a version tag from `main` triggers the release workflow, which tests, builds, validates and packages a Universal app before publishing it with a SHA-256 checksum.

See [CONTRIBUTING.md](CONTRIBUTING.md) for development and manual acceptance tests and [RELEASING.md](RELEASING.md) for the release checklist, recovery and versioning. See [CHANGELOG.md](CHANGELOG.md) for notable changes.

## License

[MIT](LICENSE). Contributions and feedback are welcome.
