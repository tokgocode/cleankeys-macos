# Contributing

Thanks for helping improve CleanKeys!

## Workflow

1. Fork the repository and create a short-lived branch from `main`, such as `fix/timer` or `feat/localization`.
2. Make a focused change, add or update tests where applicable, and run:
   ```sh
   ./scripts/test.sh
   ./scripts/build.sh
   ```
3. Open a pull request against `main` describing the problem, the change and validation performed. Include the macOS version and architecture for platform-specific issues.
4. Wait for CI and review; prefer small changes that preserve the lightweight, dependency-free design.

## Manual acceptance checks

Automated tests cover countdown logic and menu placement, and CI verifies native compilation/signing. They do not grant Accessibility or simulate keyboard suppression.

On an unlocked, attended Mac with authorized permissions:

- Start a 1-minute Keyboard Cleaning session. Check the ring countdown and overlays on every connected display.
- Select each Appearance theme and verify text contrast, layout, and the saved selection after relaunch. Check that changing Reduce Motion during a session stops and restarts ambient movement. Use `./scripts/preview.sh --live` to review the three animated backgrounds without blocking input.
- Start Screen Cleaning, toggle white/black on each display, and confirm all overlays synchronize without restarting the countdown or releasing protection.
- Run `./scripts/preview.sh` for offscreen theme and compact-layout checks; no keyboard events are blocked during previews.
- With an unsaved or non-sensitive test document underneath, press a few harmless ordinary keys; confirm the document stays unchanged.
- Click Finish cleaning and Confirm finish; verify typing resumes.
- Start again and let the session expire; verify typing resumes and the brief completion toast does not intercept mouse input or steal focus.
- Check that an accidental first Finish click expires without exiting.
- Deny or revoke permission and confirm that cleaning mode does not claim protection.
- Check that sleep, display changes, session deactivation, and app termination end cleaning mode cleanly. Confirm that on wake the menu bar app stays available and reports the interruption in its tooltip; it must not resume protection automatically.
- Left- and right-click CleanKeys repeatedly, including at the top edge of each display. Verify that the menu stays under the clicked icon after neighbouring items appear or disappear. Open both cleaning submenus and check the selected theme after reopening Appearance.

Do not test with passwords, FileVault, or the OS lock screen. Avoid submitting screenshots, recordings, or logs containing private information.

## Design boundaries

No network access, telemetry, keystroke collection, privileged helpers, persistent input hooks outside cleaning sessions, authentication bypasses, or changes to OS security policies. Fail open when protection cannot be confirmed.

For security vulnerabilities, use the reporting guidance in [SECURITY.md](SECURITY.md).
