import AppKit

// A design-only harness: no event tap, permission prompt, full-screen window,
// or real keyboard suppression. All windows remain offscreen.
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

func descendants(of view: NSView) -> [NSView] {
    [view] + view.subviews.flatMap(descendants(of:))
}

func render(mode: CleaningMode, theme: CleaningTheme, size: NSSize, name: String) throws {
    let frame = NSRect(origin: .zero, size: size)
    let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    var finishClicks = 0
    var toneClicks = 0
    let overlay = CleaningOverlayView(frame: frame, mode: mode, theme: theme,
        onFinish: { finishClicks += 1 }, onToggleScreenTone: { toneClicks += 1 })
    window.contentView = overlay
    overlay.update(remaining: 138, fraction: 138.0 / 180, confirming: false)
    overlay.layoutSubtreeIfNeeded()

    let views = descendants(of: overlay)
    let labels = views.compactMap { $0 as? NSTextField }
    let buttons = views.compactMap { $0 as? NSButton }
    assert(labels.contains { $0.stringValue == "02:18" })
    guard let finish = buttons.first(where: { $0.title == "Finish cleaning…" }) else {
        fatalError("Missing finish button in \(name)")
    }
    func checkVisibleControls() {
        overlay.layoutSubtreeIfNeeded()
        for view in (labels.map { $0 as NSView } + buttons.map { $0 as NSView }) {
            let frame = view.convert(view.bounds, to: overlay)
            assert(overlay.bounds.contains(frame), "Control clipped in \(name): \(view)")
            assert(frame.width > 0 && frame.height > 0, "Collapsed control in \(name)")
        }
    }
    checkVisibleControls()
    assert(finish.target != nil && finish.action != nil)

    guard let bitmap = overlay.bitmapImageRepForCachingDisplay(in: overlay.bounds) else {
        fatalError("Cannot allocate preview bitmap")
    }
    overlay.cacheDisplay(in: overlay.bounds, to: bitmap)
    guard let image = bitmap.representation(using: .png, properties: [:]) else {
        fatalError("Cannot encode preview")
    }
    try image.write(to: output.appendingPathComponent(name + ".png"))

    overlay.update(remaining: 137, fraction: 137.0 / 180, confirming: true)
    assert(finish.title == "Confirm finish")
    assert(labels.contains { $0.stringValue.contains("within 4 seconds") })
    checkVisibleControls()
    overlay.update(remaining: 133, fraction: 133.0 / 180, confirming: false)
    assert(finish.title == "Finish cleaning…")
    assert(finishClicks == 0 && toneClicks == 0)
    // Dispatch only to the offscreen view's test closures.
    assert(app.sendAction(finish.action!, to: finish.target, from: finish))
    assert(finishClicks == 1)
    if mode == .screen {
        let toggle = buttons.first { $0 !== finish }
        assert(toggle != nil)
        assert(app.sendAction(toggle!.action!, to: toggle!.target, from: toggle))
        assert(toneClicks == 1)
        overlay.setScreenTone(theme == .pureBlack ? .pureWhite : .pureBlack)
        assert(toggle?.title == (theme == .pureBlack ? "Switch to black" : "Switch to white"))
        checkVisibleControls()
    }
    window.close()
    print("Pass: \(name)")
}

for theme in CleaningTheme.allCases {
    try render(mode: .keyboard, theme: theme, size: NSSize(width: 1280, height: 800),
               name: "keyboard-\(theme.rawValue)")
}
for tone in [CleaningTheme.pureBlack, .pureWhite] {
    try render(mode: .screen, theme: tone, size: NSSize(width: 1280, height: 800),
               name: "screen-\(tone.rawValue)")
}
try render(mode: .keyboard, theme: .aurora, size: NSSize(width: 800, height: 480), name: "keyboard-compact")
try render(mode: .screen, theme: .pureWhite, size: NSSize(width: 800, height: 480), name: "screen-compact")
