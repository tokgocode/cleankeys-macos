# Changelog

Notable changes to CleanKeys are documented here.

## Unreleased

- Anchor the status menu to the clicked CleanKeys icon, including after menu bar items move or the active display changes.
- Add gently drifting light to Aurora, Zen and Cosmos, with live support for Reduce Motion. Keep the black and white backgrounds still.
- Add a windowed lighting preview via `./scripts/preview.sh --live`.

## 0.2.1 — App icon and interruption handling

- Add an original Aurora-inspired app icon with native macOS Retina icon representations.
- Keep the menu bar app resident when macOS interrupts a cleaning session; show the last interruption reason in the menu bar icon tooltip. Never automatically resume protection after unlocking.
- Add local lifecycle diagnostics without logging input data or transmitting information.
- Clarify that Touch ID and the power button remain controlled by macOS.

## 0.2.0 — Visual refresh

- Refreshed keyboard-cleaning UI with Aurora, Zen, Cosmos, Pure Black and Pure White appearances.
- Added animated, Reduce Motion-aware gradients, a ring progress indicator and a short completion toast.
- Added a dedicated screen-cleaning mode with synchronized black/white surfaces and compact controls.
- Persisted the selected appearance; continued to support 1-, 3-, and 5-minute sessions in both modes.
- Retained two-click confirmation, automatic restoration, permission checks, and the existing fail-open paths.
- Added countdown-fraction tests and an offscreen visual-preview harness.

## 0.1.0 — Initial version

- Native macOS menu bar utility and full-display cleaning overlays.
- Temporary keyboard event filtering with 1-, 3-, and 5-minute sessions.
- Mouse-confirmed early exit, countdown, and fail-open cleanup paths.
- Countdown tests, native Apple Silicon/Intel CI, and Universal ZIP release workflow.

The initial version requires manual acceptance testing on an authorized Mac before tagging.
